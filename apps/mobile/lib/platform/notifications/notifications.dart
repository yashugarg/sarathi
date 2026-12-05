import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// FCM: topic `farmer_{id}` (HLD 13). A Briefing push carries `briefing_date` in its data.
abstract interface class Notifications {
  /// Asks for the notification permission (if not yet granted) and subscribes to the farmer topic.
  Future<void> subscribe(String farmerId);

  /// Briefing date of each notification the farmer taps while the app is in the background.
  Stream<String> get briefingTaps;

  /// Briefing date of the notification that launched the app from a terminated state, if any.
  Future<String?> launchBriefing();
}

class FcmNotifications implements Notifications {
  // Before Firebase.initializeApp (tests, early boot) every call is a no-op.
  bool get _ready => Firebase.apps.isNotEmpty;
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  @override
  Future<void> subscribe(String farmerId) async {
    if (!_ready) return;
    await _fcm.requestPermission();
    await _fcm.subscribeToTopic('farmer_$farmerId');
  }

  static String? _briefingDate(RemoteMessage m) => m.data['briefing_date'] as String?;

  @override
  Stream<String> get briefingTaps => !_ready
      ? const Stream.empty()
      : FirebaseMessaging.onMessageOpenedApp.map(_briefingDate).where((d) => d != null).cast();

  @override
  Future<String?> launchBriefing() async {
    if (!_ready) return null;
    final m = await _fcm.getInitialMessage();
    return m == null ? null : _briefingDate(m);
  }
}

class FakeNotifications implements Notifications {
  final List<String> subscribed = [];
  final taps = StreamController<String>.broadcast();
  String? launch;

  @override
  Future<void> subscribe(String farmerId) async => subscribed.add(farmerId);
  @override
  Stream<String> get briefingTaps => taps.stream;
  @override
  Future<String?> launchBriefing() async => launch;
}

/// Set by the widget bridge wiring (tickets 20/22): refresh the price widget from fresh data.
Future<void> Function()? onPricesUpdated;

/// Background FCM data messages. `prices_updated` hands off to the widget bridge (W-2).
/// Register with `FirebaseMessaging.onBackgroundMessage` once Firebase is initialised.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (message.data['type'] == 'prices_updated') await onPricesUpdated?.call();
}

final notificationsProvider = Provider<Notifications>((ref) => FcmNotifications());
