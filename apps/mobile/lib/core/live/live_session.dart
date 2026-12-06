import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/flavor.dart';
import '../audio/audio_capture.dart';
import '../audio/audio_player.dart';
import '../audio/audio_providers.dart';
import '../audio/level_meter.dart';
import '../protocol/messages.dart';
import 'live_channel.dart';

/// HLD 6.2 states. `closing` is brief; `degraded` means the farmer must use the tap UI.
enum LiveStatus { idle, connecting, listening, speaking, closing, reconnecting, degraded }

class Utterance {
  const Utterance({
    required this.text,
    required this.isFinal,
    this.cutOff = false,
    this.pending = '',
  });

  /// Everything heard so far in this turn (chunks accumulated; never replaced by a later empty one).
  final String text;
  final bool isFinal;
  final bool cutOff; // the turn was interrupted by barge-in

  /// The tail of [text] (the newest chunk) that is not settled yet; shown grey until final.
  final String pending;
  Utterance copyWith({String? text, bool? isFinal, bool? cutOff, String? pending}) => Utterance(
    text: text ?? this.text,
    isFinal: isFinal ?? this.isFinal,
    cutOff: cutOff ?? this.cutOff,
    pending: pending ?? this.pending,
  );
}

class LiveState {
  const LiveState({
    this.status = LiveStatus.idle,
    this.farmer,
    this.sarathi,
    this.cards = const [],
    this.agents = const {},
    this.holdToTalk = false,
    this.talking = false,
    this.paused = false,
    this.errorCode,
  });
  final LiveStatus status;
  final Utterance? farmer, sarathi; // latest caption per role
  final List<CardMessage> cards; // newest last
  final Map<String, String> agents; // agent -> working | done
  final bool holdToTalk, talking;

  /// The farmer paused the mic (रोकें): the session stays open but no audio goes up.
  final bool paused;
  final String? errorCode; // set when degraded by a server error

  LiveState copyWith({
    LiveStatus? status,
    Utterance? farmer,
    Utterance? sarathi,
    List<CardMessage>? cards,
    Map<String, String>? agents,
    bool? holdToTalk,
    bool? talking,
    bool? paused,
    String? errorCode,
    bool clearCaptions = false,
    bool clearSarathi = false,
  }) => LiveState(
    status: status ?? this.status,
    farmer: clearCaptions ? null : farmer ?? this.farmer,
    sarathi: clearCaptions || clearSarathi ? null : sarathi ?? this.sarathi,
    cards: cards ?? this.cards,
    agents: agents ?? this.agents,
    holdToTalk: holdToTalk ?? this.holdToTalk,
    talking: talking ?? this.talking,
    paused: paused ?? this.paused,
    errorCode: errorCode ?? this.errorCode,
  );
}

class LiveConfig {
  const LiveConfig({
    this.idleTimeout = const Duration(seconds: 60),
    this.backoff = const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4)],
    this.readyTimeout = const Duration(seconds: 10),
    // Half-duplex is on by default: speakerphone echo can self-interrupt (HLD 6.2) and the
    // real-phone echo test is still open, so the safe path ships.
    this.halfDuplex = true,
    this.clientVersion = '1.0.0+1',
  });
  final Duration idleTimeout, readyTimeout;
  final List<Duration> backoff;
  final bool halfDuplex;
  final String clientVersion;
}

final liveConfigProvider = Provider<LiveConfig>((ref) => const LiveConfig());

/// Supplies the Firebase ID token. Ticket 20 (auth) overrides this; null sends no header.
final idTokenProvider = Provider<Future<String?> Function()>((ref) => () async => null);

final liveChannelFactoryProvider = Provider<LiveChannelFactory>(
  (ref) => WebSocketLiveChannel.connect,
);

final liveUrlProvider = Provider<Uri>((ref) {
  final base = Uri.parse(apiBaseUrl);
  return base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '/v1/live');
});

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final liveSessionProvider = NotifierProvider<LiveSession, LiveState>(LiveSession.new);

class LiveSession extends Notifier<LiveState> {
  LiveChannel? _channel;
  StreamSubscription<Object>? _incoming;
  StreamSubscription<Uint8List>? _mic;
  Timer? _idle;
  Completer<void>? _ready;
  int _seq = 0;
  int _generation = 0; // bumps on every (re)connect so stale socket events are dropped
  String _locale = 'hi';
  String _mode = 'talk';
  bool _turnHasReply = false; // Sarathi has begun answering the farmer's current turn
  final _navigations = StreamController<Navigate>.broadcast();
  final _meter = LevelMeter();
  final _inputLevel = LevelNotifier();
  double _levelAudioMs = 0; // audio time since the last published level

  late final LiveConfig _cfg = ref.read(liveConfigProvider);
  late final AudioCapture _capture = ref.read(audioCaptureProvider);
  late final AudioPlayer _player = ref.read(audioPlayerProvider);

  /// Smoothed 0..1 level of the farmer's voice from the phone mic, ~20 fps; 0 while paused,
  /// while Sarathi is audible (half-duplex) or when no session is running. Purely local.
  ValueListenable<double> get inputLevel => _inputLevel;

  /// `navigate` messages (voice navigation, R-7); the orb screen routes them.
  Stream<Navigate> get navigations => _navigations.stream;

  @override
  LiveState build() {
    _capture;
    _player;
    _cfg; // resolve now: ref.read is illegal after dispose
    ref.onDispose(() {
      _teardown();
      _navigations.close();
      _inputLevel.dispose();
    });
    return const LiveState();
  }

  // ---- public API ----

  /// Orb tap: connect, `session.start`, wait for `session.ready`, then open the mic.
  Future<void> start({String locale = 'hi', String mode = 'talk', String screen = 'orb'}) async {
    if (state.status != LiveStatus.idle && state.status != LiveStatus.degraded) return;
    _locale = locale;
    _mode = mode;
    state = LiveState(status: LiveStatus.connecting, holdToTalk: state.holdToTalk);
    if (await _connect(screen: screen)) {
      await _startMic();
    } else if (state.status == LiveStatus.connecting) {
      await _reconnect();
    }
  }

  /// Back / "done": tell the server and go idle.
  Future<void> end() async {
    if (state.status == LiveStatus.idle) return;
    state = state.copyWith(status: LiveStatus.closing);
    _send(SessionEnd(id: _id(), ts: _ts()));
    await _toIdle();
  }

  /// रोकें / बोलें: stop (or resume) sending mic audio without ending the session.
  void setPaused(bool on) {
    if (state.paused == on) return;
    if (on) _resetLevel();
    state = state.copyWith(paused: on, talking: false);
  }

  void setHoldToTalk(bool on) => state = state.copyWith(holdToTalk: on, talking: false);

  void pressTalk() {
    if (!state.holdToTalk || state.talking) return;
    state = state.copyWith(talking: true);
    _send(ActivityStart(id: _id(), ts: _ts()));
  }

  void releaseTalk() {
    if (!state.holdToTalk || !state.talking) return;
    state = state.copyWith(talking: false);
    _send(ActivityEnd(id: _id(), ts: _ts()));
  }

  /// Confirm tap: carries the version of the card the farmer saw (HLD 9.2).
  void confirm(CardMessage card) {
    final payload = card.payload;
    if (payload is! EntryConfirm) return;
    _send(UiAction(
      id: _id(),
      ts: _ts(),
      cardId: card.cardId,
      action: 'confirm',
      cardVersion: payload.cardVersion,
    ));
  }

  void cardAction(String cardId, String action, {String? value}) =>
      _send(UiAction(id: _id(), ts: _ts(), cardId: cardId, action: action, value: value));

  /// Crop photo already in Storage: tell the server where it is (the Crop doctor reads it there).
  void attachImage({required String photoId, required String storagePath, String? cropHint}) =>
      _send(ImageAttached(
        id: _id(),
        ts: _ts(),
        photoId: photoId,
        storagePath: storagePath,
        cropHint: cropHint,
      ));

  void speakCard(String cardId) => _send(UiSpeak(id: _id(), ts: _ts(), cardId: cardId));

  // ---- connection ----

  Future<bool> _connect({String screen = 'orb'}) async {
    final gen = ++_generation;
    await _closeChannel();
    try {
      final token = await ref.read(idTokenProvider)();
      final ch = await ref.read(liveChannelFactoryProvider)(ref.read(liveUrlProvider), token);
      if (gen != _generation) {
        await ch.close();
        return false;
      }
      _channel = ch;
      final ready = _ready = Completer<void>();
      _incoming = ch.incoming.listen(
        (item) => _onIncoming(gen, item),
        onDone: () => _onDrop(gen),
        onError: (_) => _onDrop(gen),
      );
      _send(SessionStart(
        id: _id(),
        ts: _ts(),
        mode: _mode,
        clientVersion: _cfg.clientVersion,
        screen: screen,
        locale: _locale,
      ));
      await ready.future.timeout(_cfg.readyTimeout);
      return gen == _generation;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reconnect() async {
    state = state.copyWith(status: LiveStatus.reconnecting);
    await _mic?.cancel();
    _mic = null;
    for (final delay in _cfg.backoff) {
      await Future<void>.delayed(delay);
      if (state.status != LiveStatus.reconnecting) return; // ended meanwhile
      if (await _connect()) {
        await _startMic();
        return;
      }
    }
    if (state.status == LiveStatus.reconnecting) {
      await _stopAudio();
      await _closeChannel();
      _idle?.cancel();
      _idle = null;
      state = state.copyWith(status: LiveStatus.degraded);
    }
  }

  void _onDrop(int gen) {
    if (gen != _generation) return;
    // Fail fast: a socket that dies before session.ready must not wait out readyTimeout.
    final ready = _ready;
    if (ready != null && !ready.isCompleted) {
      ready.completeError(StateError('dropped before ready'));
      return;
    }
    switch (state.status) {
      case LiveStatus.idle || LiveStatus.closing || LiveStatus.degraded || LiveStatus.reconnecting:
        return;
      default:
    }
    unawaited(_reconnect());
  }

  // ---- incoming ----

  void _onIncoming(int gen, Object item) {
    if (gen != _generation) return;
    if (item is Uint8List) {
      _onAudio(item);
      return;
    }
    if (item is! String) return;
    final ServerMessage msg;
    try {
      msg = ServerMessage.fromJson(jsonDecode(item) as Map<String, dynamic>);
    } catch (_) {
      return; // malformed or unknown frames are ignored, never fatal
    }
    _bumpIdle();
    switch (msg) {
      case SessionReady():
        final ready = _ready;
        if (ready != null && !ready.isCompleted) ready.complete();
        _turnHasReply = false;
        state = state.copyWith(status: LiveStatus.listening, clearCaptions: true);
        _armIdle();
      case Caption(:final role, :final text, :final isFinal):
        _onCaption(role, text, isFinal);
      case Interrupted():
        unawaited(_player.flush());
        _turnHasReply = false;
        state = state.copyWith(
          status: LiveStatus.listening,
          sarathi: state.sarathi?.copyWith(cutOff: true, isFinal: true, pending: ''),
        );
      case TurnComplete():
        _turnHasReply = false;
        if (state.status == LiveStatus.speaking) {
          state = state.copyWith(status: LiveStatus.listening);
        }
      case AgentStatus(:final agent, state: final st):
        state = state.copyWith(agents: {...state.agents, agent: st});
      case CardMessage():
        _onCard(msg);
      case Navigate():
        _navigations.add(msg);
      case ErrorMessage(:final code, :final recoverable):
        if (!recoverable) unawaited(_fail(code));
      case SessionClosed():
        final ready = _ready;
        if (ready != null && !ready.isCompleted) ready.completeError(StateError('closed'));
        unawaited(_toIdle());
      default:
        break; // unknown types are ignored
    }
  }

  /// Gemini Live sends input and output transcription as incremental chunks (server/sarathi/voice/
  /// adk_live.py `_caption`), then closes the turn with an EMPTY `final: true` caption
  /// (`_close_captions`). So chunks are appended, and an empty final only marks the turn final: it
  /// must never replace the words (that was the empty "आपने कहा" bubble).
  void _onCaption(String role, String text, bool isFinal) {
    final farmer = role == 'farmer';
    final prev = farmer ? state.farmer : state.sarathi;
    // A farmer chunk that lags in after Sarathi began answering still belongs to the same turn.
    final continuing = prev != null && (!prev.isFinal || (farmer && _turnHasReply));
    if (text.isEmpty) {
      if (isFinal && prev != null && !prev.isFinal) {
        final u = prev.copyWith(isFinal: true, pending: '');
        state = farmer ? state.copyWith(farmer: u) : state.copyWith(sarathi: u);
      }
      return; // nothing heard: keep whatever was there
    }
    if (!farmer) _turnHasReply = true;
    var base = continuing ? prev.text : '';
    if (continuing && prev.isFinal && base.isNotEmpty && !base.endsWith(' ') && !text.startsWith(' ')) {
      base += ' ';
    }
    final u = Utterance(
      text: base + text,
      isFinal: isFinal,
      pending: isFinal ? '' : text,
      cutOff: continuing && prev.cutOff,
    );
    if (farmer) {
      // A new farmer turn: the previous answer is no longer the thing on screen.
      state = continuing ? state.copyWith(farmer: u) : state.copyWith(farmer: u, clearSarathi: true);
    } else {
      state = state.copyWith(sarathi: u);
    }
  }

  void _onAudio(Uint8List pcm) {
    _turnHasReply = true;
    _bumpIdle();
    if (state.status == LiveStatus.listening) {
      state = state.copyWith(status: LiveStatus.speaking);
    }
    unawaited(_player.enqueue(pcm));
  }

  void _onCard(CardMessage card) {
    final cards = [...state.cards];
    var at = card.replaces == null ? -1 : cards.indexWhere((c) => c.cardId == card.replaces);
    // The same Card can arrive twice (tap confirm, then the model's own confirm): update it in place.
    final same = cards.indexWhere((c) => c.cardId == card.cardId);
    if (same >= 0) {
      if (at >= 0 && at != same) cards.removeAt(at);
      at = cards.indexWhere((c) => c.cardId == card.cardId);
    }
    if (at >= 0) {
      cards[at] = card;
    } else {
      cards.add(card);
    }
    _turnHasReply = true;
    state = state.copyWith(cards: cards);
  }

  Future<void> _fail(String code) async {
    _idle?.cancel();
    _idle = null;
    // Degrade first so a pending connect doesn't start a reconnect for a fatal error.
    state = state.copyWith(status: LiveStatus.degraded, errorCode: code);
    final ready = _ready;
    if (ready != null && !ready.isCompleted) ready.completeError(StateError(code));
    await _stopAudio();
    await _closeChannel();
  }

  // ---- mic ----

  Future<void> _startMic() async {
    await _mic?.cancel();
    _mic = null;
    await _capture.stop(); // never two captures at once after a reconnect
    final frames = await _capture.start();
    if (frames == null) {
      // No mic means a live-but-deaf session: end it and let the orb say why.
      _send(SessionEnd(id: _id(), ts: _ts()));
      await _fail('mic_denied');
      return;
    }
    _mic = frames.listen(_onMicFrame);
  }

  void _onMicFrame(Uint8List frame) {
    final s = state;
    if (s.status != LiveStatus.listening && s.status != LiveStatus.speaking) return;
    // Half-duplex: no mic while Sarathi is audible (HLD 6.2 echo mitigation 2).
    if (_cfg.halfDuplex && (s.status == LiveStatus.speaking || _player.isPlaying)) {
      _resetLevel();
      return;
    }
    if (s.paused) {
      _resetLevel();
      return;
    }
    _updateLevel(frame);
    if (s.holdToTalk && !s.talking) return;
    _channel?.sendBinary(frame);
  }

  void _updateLevel(Uint8List frame) {
    final level = _meter.add(frame);
    // Cap UI updates at ~20 fps of audio time; the meter itself still sees every frame.
    _levelAudioMs += frame.lengthInBytes / 32.0;
    if (_levelAudioMs < 50 && _inputLevel.value != 0) return;
    _levelAudioMs = 0;
    _inputLevel.publish(level);
  }

  void _resetLevel() {
    _meter.reset();
    _levelAudioMs = 0;
    if (_inputLevel.value != 0) _inputLevel.publish(0);
  }

  Future<void> _stopAudio() async {
    _resetLevel();
    await _mic?.cancel();
    _mic = null;
    await _capture.stop();
    await _player.stop();
  }

  // ---- idle / teardown ----

  void _armIdle() {
    _idle?.cancel();
    _idle = Timer(_cfg.idleTimeout, () {
      // A farmer who paused the mic on purpose is not idle; the server's own timeout still applies.
      if (state.paused) {
        _armIdle();
      } else {
        unawaited(end());
      }
    });
  }

  void _bumpIdle() {
    if (_idle != null) _armIdle();
  }

  Future<void> _toIdle() async {
    _idle?.cancel();
    _idle = null;
    _generation++;
    await _stopAudio();
    await _closeChannel();
    state = LiveState(holdToTalk: state.holdToTalk);
  }

  Future<void> _closeChannel() async {
    await _incoming?.cancel();
    _incoming = null;
    final ch = _channel;
    _channel = null;
    try {
      await ch?.close();
    } catch (_) {}
  }

  void _teardown() {
    _idle?.cancel();
    _generation++;
    _mic?.cancel();
    _incoming?.cancel();
    _channel?.close();
  }

  // ---- helpers ----

  /// Sink for any client message; ticket 19's `CardActions(send: session.send)` uses it.
  void send(ClientMessage m) => _channel?.sendText(jsonEncode(m.toJson()));
  void _send(ClientMessage m) => send(m);
  String _id() => 'c-${(++_seq).toString().padLeft(3, '0')}';

  /// ISO 8601 with +05:30 (protocol/README.md).
  String _ts() {
    final ist = ref.read(clockProvider)().toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${ist.toIso8601String().split('.').first}+05:30';
  }
}
