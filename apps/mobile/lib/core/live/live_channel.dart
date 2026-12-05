import 'dart:async';
import 'dart:typed_data';

import 'package:web_socket_channel/io.dart';

/// The socket as LiveSession sees it: incoming items are `String` (JSON text frames) or
/// `Uint8List` (PCM16 audio). Tests and FakeLiveServer implement this in memory.
abstract interface class LiveChannel {
  Stream<Object> get incoming;
  void sendText(String json);
  void sendBinary(Uint8List pcm);
  Future<void> close();
}

/// Opens a socket. The Firebase ID token travels in the Authorization header, never the URL:
/// Cloud Run logs full request URLs (server/gateway/live.py).
typedef LiveChannelFactory = Future<LiveChannel> Function(Uri url, String? idToken);

class WebSocketLiveChannel implements LiveChannel {
  WebSocketLiveChannel._(this._ch);
  final IOWebSocketChannel _ch;

  static Future<LiveChannel> connect(Uri url, String? idToken) async {
    final ch = IOWebSocketChannel.connect(
      url,
      headers: {if (idToken != null) 'Authorization': 'Bearer $idToken'},
      pingInterval: const Duration(seconds: 20),
    );
    await ch.ready;
    return WebSocketLiveChannel._(ch);
  }

  @override
  Stream<Object> get incoming => _ch.stream.cast<Object>();
  @override
  void sendText(String json) => _ch.sink.add(json);
  @override
  void sendBinary(Uint8List pcm) => _ch.sink.add(pcm);
  @override
  Future<void> close() => _ch.sink.close();
}
