// Dart mirror of protocol/ws_messages.schema.json (HLD 8.1, 8.2). Schema first, then this file.
// Text frames are {type, id, ts, ...}; binary frames are audio only (protocol/README.md).

import 'dart:developer' as developer;

import 'cards.dart';

export 'cards.dart';

abstract class WsMessage {
  const WsMessage({required this.id, required this.ts});
  final String id, ts; // ts: ISO 8601 with +05:30
  String get type;
  Json get _fields => const {};
  Json toJson() => {'type': type, 'id': id, 'ts': ts, ..._fields};
}

// ---- Client -> server ----

abstract class ClientMessage extends WsMessage {
  const ClientMessage({required super.id, required super.ts});

  factory ClientMessage.fromJson(Json j) {
    final id = j['id'] as String, ts = j['ts'] as String;
    switch (j['type'] as String) {
      case 'session.start':
        return SessionStart(
          id: id,
          ts: ts,
          mode: j['mode'] as String,
          clientVersion: j['client_version'] as String,
          screen: j['screen'] as String,
          locale: j['locale'] as String,
        );
      case 'session.end':
        return SessionEnd(id: id, ts: ts);
      case 'activity.start':
        return ActivityStart(id: id, ts: ts);
      case 'activity.end':
        return ActivityEnd(id: id, ts: ts);
      case 'ui.action':
        return UiAction(
          id: id,
          ts: ts,
          cardId: j['card_id'] as String,
          action: j['action'] as String,
          value: j['value'] as String?,
          cardVersion: j['card_version'] as int?,
        );
      case 'ui.speak':
        return UiSpeak(id: id, ts: ts, cardId: j['card_id'] as String);
      case 'image.attached':
        return ImageAttached(
          id: id,
          ts: ts,
          photoId: j['photo_id'] as String,
          storagePath: j['storage_path'] as String,
          cropHint: j['crop_hint'] as String?,
        );
      case 'ping':
        return Ping(id: id, ts: ts);
    }
    throw FormatException('unknown client message type: ${j['type']}');
  }
}

class SessionStart extends ClientMessage {
  const SessionStart({
    required super.id,
    required super.ts,
    required this.mode,
    required this.clientVersion,
    required this.screen,
    required this.locale,
  });
  final String mode; // talk | onboarding
  final String clientVersion, screen;
  final String locale; // hi | en
  @override
  String get type => 'session.start';
  @override
  Json get _fields => {
    'mode': mode,
    'client_version': clientVersion,
    'screen': screen,
    'locale': locale,
  };
}

class SessionEnd extends ClientMessage {
  const SessionEnd({required super.id, required super.ts});
  @override
  String get type => 'session.end';
}

class ActivityStart extends ClientMessage {
  const ActivityStart({required super.id, required super.ts});
  @override
  String get type => 'activity.start';
}

class ActivityEnd extends ClientMessage {
  const ActivityEnd({required super.id, required super.ts});
  @override
  String get type => 'activity.end';
}

class UiAction extends ClientMessage {
  const UiAction({
    required super.id,
    required super.ts,
    required this.cardId,
    required this.action,
    this.value,
    this.cardVersion,
  });
  final String cardId;
  final String action; // confirm | cancel | undo | choose
  final String? value;
  final int?
  cardVersion; // required for confirm: the card version the farmer saw
  @override
  String get type => 'ui.action';
  @override
  Json get _fields => {
    'card_id': cardId,
    'action': action,
    if (value != null) 'value': value,
    if (cardVersion != null) 'card_version': cardVersion,
  };
}

class UiSpeak extends ClientMessage {
  const UiSpeak({required super.id, required super.ts, required this.cardId});
  final String cardId;
  @override
  String get type => 'ui.speak';
  @override
  Json get _fields => {'card_id': cardId};
}

class ImageAttached extends ClientMessage {
  const ImageAttached({
    required super.id,
    required super.ts,
    required this.photoId,
    required this.storagePath,
    this.cropHint,
  });
  final String photoId, storagePath;
  final String? cropHint;
  @override
  String get type => 'image.attached';
  @override
  Json get _fields => {
    'photo_id': photoId,
    'storage_path': storagePath,
    if (cropHint != null) 'crop_hint': cropHint,
  };
}

class Ping extends ClientMessage {
  const Ping({required super.id, required super.ts});
  @override
  String get type => 'ping';
}

// ---- Server -> client ----

abstract class ServerMessage extends WsMessage {
  const ServerMessage({required super.id, required super.ts});

  factory ServerMessage.fromJson(Json j) {
    final id = j['id'] as String, ts = j['ts'] as String;
    switch (j['type'] as String) {
      case 'session.ready':
        return SessionReady(
          id: id,
          ts: ts,
          sessionId: j['session_id'] as String,
        );
      case 'caption':
        return Caption(
          id: id,
          ts: ts,
          role: j['role'] as String,
          text: j['text'] as String,
          isFinal: j['final'] as bool,
        );
      case 'interrupted':
        return Interrupted(id: id, ts: ts);
      case 'turn.complete':
        return TurnComplete(id: id, ts: ts);
      case 'agent.status':
        return AgentStatus(
          id: id,
          ts: ts,
          agent: j['agent'] as String,
          state: j['state'] as String,
        );
      case 'card':
        final cardType = j['card_type'] as String;
        final parse = cardPayloadParsers[cardType];
        if (parse == null) {
          developer.log('unknown card_type: $cardType', name: 'protocol');
        }
        return CardMessage(
          id: id,
          ts: ts,
          cardId: j['card_id'] as String,
          cardType: cardType,
          payload: parse == null
              ? UnknownCardPayload(j['payload'] as Json)
              : parse(j['payload'] as Json),
          replaces: j['replaces'] as String?,
        );
      case 'navigate':
        return Navigate(
          id: id,
          ts: ts,
          screen: j['screen'] as String,
          params: j['params'] as Json,
        );
      case 'error':
        return ErrorMessage(
          id: id,
          ts: ts,
          code: j['code'] as String,
          message: j['message'] as String,
          recoverable: j['recoverable'] as bool,
        );
      case 'session.closed':
        return SessionClosed(id: id, ts: ts, reason: j['reason'] as String);
    }
    developer.log(
      'unknown server message type: ${j['type']}',
      name: 'protocol',
    );
    return UnknownServerMessage(id: id, ts: ts, raw: j);
  }
}

/// A message type this build does not know; callers ignore it.
class UnknownServerMessage extends ServerMessage {
  const UnknownServerMessage({
    required super.id,
    required super.ts,
    required this.raw,
  });
  final Json raw;
  @override
  String get type => raw['type'] as String;
  @override
  Json toJson() => raw;
}

class SessionReady extends ServerMessage {
  const SessionReady({
    required super.id,
    required super.ts,
    required this.sessionId,
  });
  final String sessionId;
  @override
  String get type => 'session.ready';
  @override
  Json get _fields => {'session_id': sessionId};
}

class Caption extends ServerMessage {
  const Caption({
    required super.id,
    required super.ts,
    required this.role,
    required this.text,
    required this.isFinal,
  });
  final String role; // farmer | sarathi
  final String text;
  final bool isFinal;
  @override
  String get type => 'caption';
  @override
  Json get _fields => {'role': role, 'text': text, 'final': isFinal};
}

class Interrupted extends ServerMessage {
  const Interrupted({required super.id, required super.ts});
  @override
  String get type => 'interrupted';
}

class TurnComplete extends ServerMessage {
  const TurnComplete({required super.id, required super.ts});
  @override
  String get type => 'turn.complete';
}

class AgentStatus extends ServerMessage {
  const AgentStatus({
    required super.id,
    required super.ts,
    required this.agent,
    required this.state,
  });
  final String agent; // mandi | hisaab | crop | sarathi
  final String state; // working | done
  @override
  String get type => 'agent.status';
  @override
  Json get _fields => {'agent': agent, 'state': state};
}

class CardMessage extends ServerMessage {
  const CardMessage({
    required super.id,
    required super.ts,
    required this.cardId,
    required this.cardType,
    required this.payload,
    this.replaces,
  });
  final String cardId, cardType;
  final CardPayload payload;
  final String? replaces; // card_id updated in place
  @override
  String get type => 'card';
  @override
  Json get _fields => {
    'card_id': cardId,
    'card_type': cardType,
    'payload': payload.toJson(),
    if (replaces != null) 'replaces': replaces,
  };
}

class Navigate extends ServerMessage {
  const Navigate({
    required super.id,
    required super.ts,
    required this.screen,
    required this.params,
  });
  final String screen;
  final Json params;
  @override
  String get type => 'navigate';
  @override
  Json get _fields => {'screen': screen, 'params': params};
}

class ErrorMessage extends ServerMessage {
  const ErrorMessage({
    required super.id,
    required super.ts,
    required this.code,
    required this.message,
    required this.recoverable,
  });
  final String code, message; // message is already in the Session locale
  final bool recoverable;
  @override
  String get type => 'error';
  @override
  Json get _fields => {
    'code': code,
    'message': message,
    'recoverable': recoverable,
  };
}

class SessionClosed extends ServerMessage {
  const SessionClosed({
    required super.id,
    required super.ts,
    required this.reason,
  });
  final String reason;
  @override
  String get type => 'session.closed';
  @override
  Json get _fields => {'reason': reason};
}
