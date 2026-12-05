import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../features/auth/auth_controller.dart' show currentFarmerIdProvider;
import '../../core/live/live_session.dart';
import '../../core/protocol/cards.dart';
import 'notifications.dart';
import 'permissions.dart';

/// Wraps the app below the router's context: subscribes the signed-in farmer to their FCM topic,
/// opens the Briefing when a push is tapped, and shows the OS permission prompt when the
/// server's `permission_*` notice arrives.
class NotificationHost extends ConsumerStatefulWidget {
  const NotificationHost({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<NotificationHost> createState() => _NotificationHostState();
}

class _NotificationHostState extends ConsumerState<NotificationHost> {
  StreamSubscription<String>? _taps;
  String? _subscribedFor;
  int _seenCards = 0;

  @override
  void initState() {
    super.initState();
    final n = ref.read(notificationsProvider);
    _taps = n.briefingTaps.listen((_) => _openBriefing());
    unawaited(n.launchBriefing().then((d) {
      if (d != null) _openBriefing();
    }));
  }

  void _openBriefing() {
    if (mounted) widget.router.go(Routes.briefing);
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final farmer = ref.watch(currentFarmerIdProvider);
    if (farmer != null && farmer != _subscribedFor) {
      _subscribedFor = farmer;
      unawaited(ref.read(notificationsProvider).subscribe(farmer));
    }
    ref.listen(liveSessionProvider.select((s) => s.cards), (_, cards) {
      if (cards.length < _seenCards) _seenCards = 0; // a new session starts a fresh stack
      for (final c in cards.skip(_seenCards)) {
        final p = c.payload;
        if (p is Notice && p.code.startsWith('permission_')) {
          final which = p.params?['permission'];
          if (which is String) unawaited(ref.read(permissionsProvider).request(which));
        }
      }
      _seenCards = cards.length;
    });
    return widget.child;
  }
}
