import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:sarathi/core/live/live_channel.dart';

/// In-memory stand-in for the sarathi-api `/v1/live` socket. It records what the app sends
/// and replays scripted server frames. No network.
class FakeLiveServer {
  final List<Map<String, dynamic>> received = []; // decoded client text frames
  final List<Uint8List> audioReceived = [];
  final List<String?> tokens = []; // idToken passed per connection
  final List<Uri> urls = [];
  int connections = 0;

  /// While > 0, the next connect attempts throw (simulates a dead network).
  int failConnects = 0;

  /// Answer `session.start` with `session.ready` automatically.
  bool autoReady = true;

  _FakeChannel? _current;
  int _n = 0;

  LiveChannelFactory get factory => (url, token) async {
    if (failConnects > 0) {
      failConnects--;
      throw StateError('connect failed');
    }
    connections++;
    urls.add(url);
    tokens.add(token);
    return _current = _FakeChannel(this);
  };

  List<String> get receivedTypes => [for (final m in received) m['type'] as String];

  void sendJson(Map<String, dynamic> body) {
    _n++;
    _current?._in.add(jsonEncode({
      'id': 's-${_n.toString().padLeft(3, '0')}',
      'ts': '2026-12-05T10:00:00+05:30',
      ...body,
    }));
  }

  void ready() => sendJson({'type': 'session.ready', 'session_id': 'sess-1'});
  void caption(String role, String text, {bool isFinal = false}) =>
      sendJson({'type': 'caption', 'role': role, 'text': text, 'final': isFinal});
  void interrupted() => sendJson({'type': 'interrupted'});
  void turnComplete() => sendJson({'type': 'turn.complete'});
  void agentStatus(String agent, String state) =>
      sendJson({'type': 'agent.status', 'agent': agent, 'state': state});
  void audio(Uint8List pcm) => _current?._in.add(pcm);
  void raw(String text) => _current?._in.add(text);

  /// Server-side close, seen by the app as a socket drop.
  Future<void> drop() async => _current?._in.close();
}

class _FakeChannel implements LiveChannel {
  _FakeChannel(this._server);
  final FakeLiveServer _server;
  final _in = StreamController<Object>();

  @override
  Stream<Object> get incoming => _in.stream;

  @override
  void sendText(String json) {
    final msg = jsonDecode(json) as Map<String, dynamic>;
    _server.received.add(msg);
    if (_server.autoReady && msg['type'] == 'session.start') {
      scheduleMicrotask(_server.ready);
    }
  }

  @override
  void sendBinary(Uint8List pcm) => _server.audioReceived.add(pcm);

  @override
  Future<void> close() async {
    if (!_in.isClosed) await _in.close();
  }
}
