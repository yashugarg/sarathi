import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/briefing/briefing_screen.dart';
import '../features/crop/diagnosis_screen.dart';
import '../features/hisaab/farm_books_screen.dart';
import '../features/hisaab/worker_ledger_screen.dart';
import '../features/home/home_screen.dart';
import '../features/mandi/price_analysis_screen.dart';
import '../features/orb/orb_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const orb = '/orb';
  static const farmBooks = '/farm-books';
  static const workerLedger = '/worker-ledger';
  static const prices = '/prices';
  static const diagnosis = '/diagnosis';
  static const briefing = '/briefing';
  static const login = '/login';
  static const welcome = '/welcome';
  static const splash = '/splash';
}

const _authPaths = {Routes.login, Routes.welcome, Routes.splash};

/// Canonical screen ids (evals/demo_context.yaml, `open_screen`, `navigate`).
/// Legacy names stay accepted so an old link never dead-ends.
const _screenRoutes = {
  'home': Routes.home,
  'orb': Routes.orb,
  'farm_books': Routes.farmBooks,
  'hisaab': Routes.farmBooks,
  'worker_ledger': Routes.workerLedger,
  'price_analysis': Routes.prices,
  'prices': Routes.prices,
  'diagnosis': Routes.diagnosis,
  'briefing_player': Routes.briefing,
  'briefing': Routes.briefing,
};

/// R-7: the go_router location for a `navigate` event or `sarathi://screen/<id>` link.
/// Params (`party_id`, `party`, `crop`) travel as query parameters.
String locationForScreen(String screen, Map<String, Object?> params) {
  final path = _screenRoutes[screen] ?? Routes.home;
  final q = {
    for (final e in params.entries)
      if (e.value != null) e.key: '${e.value}',
  };
  return Uri(path: path, queryParameters: q.isEmpty ? null : q).toString();
}

/// Where the sign-in state forces the user; null means free to roam.
String? _authRedirect(AuthStatus status, String path, String? pending) {
  final target = switch (status) {
    AuthStatus.loading => Routes.splash,
    AuthStatus.signedOut => Routes.login,
    AuthStatus.needsChoice => Routes.welcome,
    AuthStatus.ready => null,
  };
  if (target != null) return path == target ? null : target;
  return _authPaths.contains(path) ? (pending ?? Routes.home) : null;
}

/// Without an [auth] listenable (tests) the router never redirects for sign-in state.
GoRouter buildRouter({
  String initialLocation = Routes.home,
  ValueListenable<AuthStatus>? auth,
}) {
  // A cold-start deep link lands while auth is still loading; keep its target
  // so it survives splash/login and is used instead of home once ready.
  String? pending;
  String? deepLink(Uri uri) {
    if (uri.host == 'talk') return '${Routes.orb}?autostart=1'; // widget / deep link: start talking at once
    if (uri.host == 'screen' && uri.pathSegments.isNotEmpty) {
      return locationForScreen(uri.pathSegments.first, uri.queryParameters);
    }
    return Routes.home;
  }

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: auth,
    // `sarathi://talk` arrives as host "talk" with an empty path; the
    // `sarathi://screen/<name>` form (R-7) is mapped the same way.
    redirect: (context, state) {
      final uri = state.uri;
      if (auth != null && uri.scheme != 'sarathi') {
        final gate = _authRedirect(auth.value, uri.path, pending);
        if (gate != null) {
          if (!_authPaths.contains(gate)) pending = null;
          return gate;
        }
      }
      if (uri.scheme != 'sarathi') return null;
      final target = deepLink(uri);
      if (auth != null && auth.value != AuthStatus.ready) pending = target;
      return target;
    },
    routes: [
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: Routes.orb,
        builder: (_, state) =>
            OrbScreen(autostart: state.uri.queryParameters['autostart'] == '1'),
      ),
      GoRoute(
        path: Routes.farmBooks,
        builder: (_, _) => const FarmBooksScreen(),
      ),
      GoRoute(
        path: Routes.workerLedger,
        builder: (_, state) => WorkerLedgerScreen(
          partyId: state.uri.queryParameters['party_id'],
          partyName: state.uri.queryParameters['party'],
        ),
      ),
      GoRoute(
        path: Routes.prices,
        builder: (_, state) =>
            PriceAnalysisScreen(crop: state.uri.queryParameters['crop']),
      ),
      GoRoute(
        path: Routes.diagnosis,
        builder: (_, _) => const DiagnosisScreen(),
      ),
      GoRoute(path: Routes.briefing, builder: (_, _) => const BriefingScreen()),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final status = ValueNotifier(ref.read(authControllerProvider).status);
  ref.listen(
    authControllerProvider.select((s) => s.status),
    (_, next) => status.value = next,
  );
  ref.onDispose(status.dispose);
  return buildRouter(auth: status);
});
