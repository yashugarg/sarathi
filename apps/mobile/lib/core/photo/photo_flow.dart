import 'dart:async';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/flavor.dart';
import '../../features/auth/auth_controller.dart' show currentFarmerIdProvider;
import '../live/live_session.dart';
import '../../platform/notifications/permissions.dart';
import 'photo_compress.dart';

/// Takes a crop photo with the camera; null when the farmer backs out.
abstract interface class PhotoCamera {
  Future<Uint8List?> capture();
}

class ImagePickerCamera implements PhotoCamera {
  @override
  Future<Uint8List?> capture() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera);
    return f?.readAsBytes();
  }
}

/// Uploads the JPEG to the media bucket (HLD 16: `uploads/{farmer_id}/{photo_id}.jpg`).
abstract interface class PhotoStore {
  Future<void> upload(String path, Uint8List jpeg);
}

class StoragePhotoStore implements PhotoStore {
  @override
  Future<void> upload(String path, Uint8List jpeg) => FirebaseStorage.instanceFor(bucket: mediaBucket)
      .ref(path)
      .putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
}

final photoCameraProvider = Provider<PhotoCamera>((ref) => ImagePickerCamera());
final photoStoreProvider = Provider<PhotoStore>((ref) => StoragePhotoStore());
/// Compression runs on a background isolate so the camera screen doesn't jank.
Future<Uint8List> compressInIsolate(Uint8List b) => compute(compressForUpload, b);

final photoCompressorProvider =
    Provider<Future<Uint8List> Function(Uint8List)>((ref) => compressInIsolate);

/// The last photo the farmer took, kept only in memory so the Crop doctor result can show it.
final lastPhotoProvider = NotifierProvider<LastPhoto, Uint8List?>(LastPhoto.new);

class LastPhoto extends Notifier<Uint8List?> {
  @override
  Uint8List? build() {
    // A new session starts without a photo: a voice-only diagnosis must never show an old one.
    ref.listen(liveSessionProvider.select((s) => s.status), (prev, next) {
      if (prev == LiveStatus.idle && next != LiveStatus.idle) state = null;
    });
    return null;
  }

  void set(Uint8List? jpeg) => state = jpeg;
}

/// [sending] runs from the moment the camera returns a photo until it is handed to the live
/// session; [checking] is the wait for Sarathi's diagnosis after that.
class _SendCancelled implements Exception {}

enum PhotoStatus { idle, sending, checking, failed }

/// The photo being sent, for the thumbnail on the sending overlay. Null outside [PhotoStatus.sending].
final sendingPhotoProvider = NotifierProvider<SendingPhoto, Uint8List?>(SendingPhoto.new);

class SendingPhoto extends Notifier<Uint8List?> {
  @override
  Uint8List? build() => null;

  void set(Uint8List? bytes) => state = bytes;
}

final photoFlowProvider = NotifierProvider<PhotoFlow, PhotoStatus>(PhotoFlow.new);

class PhotoFlow extends Notifier<PhotoStatus> {
  static const sessionWait = Duration(seconds: 15);
  /// Sarathi asks questions by voice before any diagnosis (HLD 12); don't spin forever.
  static const checkingTimeout = Duration(seconds: 90);

  /// Compress + upload + session hand-off; poor coverage must not trap the farmer on the overlay.
  static const sendTimeout = Duration(seconds: 25);

  Timer? _timeout;
  int _gen = 0;

  @override
  PhotoStatus build() {
    ref.onDispose(() => _timeout?.cancel());
    // Session ended after a photo was sent: no diagnosis is coming.
    ref.listen(liveSessionProvider.select((s) => s.status), (prev, next) {
      if (state == PhotoStatus.checking && next == LiveStatus.idle && prev != LiveStatus.idle) finish();
    });
    return PhotoStatus.idle;
  }

  /// Camera -> compress -> upload -> `image.attached`. Stays `checking` until [finish].
  Future<void> captureAndSend({String locale = 'hi'}) async {
    final farmer = ref.read(currentFarmerIdProvider);
    if (farmer == null || state == PhotoStatus.checking || state == PhotoStatus.sending) return;
    int? gen; // null until a photo is in flight
    try {
      // Android's camera intent crashes with SecurityException if CAMERA is declared but not granted.
      if (!await ref.read(permissionsProvider).request('camera')) {
        state = PhotoStatus.failed;
        return;
      }
      final raw = await ref.read(photoCameraProvider).capture();
      if (raw == null) return;
      final g = gen = ++_gen;
      ref.read(sendingPhotoProvider.notifier).set(raw);
      state = PhotoStatus.sending;
      try {
        await _send(raw, farmer, locale, g).timeout(sendTimeout);
      } on TimeoutException {
        if (g != _gen) return;
        _fail();
      }
    } on _SendCancelled {
      // The farmer backed out, or a timeout already failed this send; state is settled.
    } catch (_) {
      // A send that was cancelled (or superseded by a newer photo) must not fail the current state.
      if (gen == null || gen == _gen) _fail();
    }
  }

  /// Compress -> upload -> session -> `image.attached`. Every await re-checks [gen] so a late
  /// completion after a cancel or timeout can neither flip the state nor send the photo.
  Future<void> _send(Uint8List raw, String farmer, String locale, int gen) async {
    void alive() {
      if (gen != _gen) throw _SendCancelled();
    }

    final jpeg = await ref.read(photoCompressorProvider)(raw);
    alive();
    final photoId = 'ph-${DateTime.now().millisecondsSinceEpoch}';
    final path = 'uploads/$farmer/$photoId.jpg';
    await ref.read(photoStoreProvider).upload(path, jpeg);
    alive();
    final session = ref.read(liveSessionProvider.notifier);
    if (!await _ensureSession(session, locale)) throw StateError('no session');
    alive();
    // After the session is up: starting a session clears the previous photo.
    ref.read(lastPhotoProvider.notifier).set(jpeg);
    session.attachImage(photoId: photoId, storagePath: path);
    ref.read(sendingPhotoProvider.notifier).set(null);
    state = PhotoStatus.checking;
    _timeout?.cancel();
    _timeout = Timer(checkingTimeout, finish);
  }

  void _fail() {
    _gen++;
    ref.read(sendingPhotoProvider.notifier).set(null);
    state = PhotoStatus.failed;
  }

  /// Farmer pressed back while the photo was sending: drop it quietly.
  void cancelSending() {
    if (state != PhotoStatus.sending) return;
    _gen++;
    ref.read(sendingPhotoProvider.notifier).set(null);
    state = PhotoStatus.idle;
  }

  Future<bool> _ensureSession(LiveSession session, String locale) async {
    bool ready() {
      final s = ref.read(liveSessionProvider).status;
      return s == LiveStatus.listening || s == LiveStatus.speaking;
    }

    if (!ready()) {
      await session.start(locale: locale, screen: 'diagnosis');
      final end = DateTime.now().add(sessionWait);
      while (!ready() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    return ready();
  }

  void finish() {
    _timeout?.cancel();
    state = PhotoStatus.idle;
  }
}

/// One-tap photo check, shared by Home and the Crop check screen: camera -> upload ->
/// live session. True when a check is under way, so the caller opens the orb screen where
/// Sarathi asks its follow-up questions.
Future<bool> startCropPhoto(WidgetRef ref, {required String locale}) async {
  await ref.read(photoFlowProvider.notifier).captureAndSend(locale: locale);
  return ref.read(photoFlowProvider) == PhotoStatus.checking;
}
