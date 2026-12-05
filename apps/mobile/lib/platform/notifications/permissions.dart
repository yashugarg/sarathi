import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

/// OS permission prompts, asked in context (the server's `permission_*` notices).
/// `name` is one of mic | camera | notifications. Returns whether it is now granted.
abstract interface class Permissions {
  Future<bool> request(String name);
}

class OsPermissions implements Permissions {
  @override
  Future<bool> request(String name) async {
    final p = switch (name) {
      'mic' => Permission.microphone,
      'camera' => Permission.camera,
      'notifications' => Permission.notification,
      _ => null,
    };
    if (p == null) return false;
    return (await p.request()).isGranted;
  }
}

class FakePermissions implements Permissions {
  final List<String> requested = [];
  bool grant = true;
  @override
  Future<bool> request(String name) async {
    requested.add(name);
    return grant;
  }
}

final permissionsProvider = Provider<Permissions>((ref) => OsPermissions());
