import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/briefing/briefing_screen.dart';
import '../features/crop/diagnosis_screen.dart';
import '../features/hisaab/farm_books_screen.dart';
import '../features/home/home_screen.dart';
import '../features/mandi/price_analysis_screen.dart';
import '../features/orb/orb_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const orb = '/orb';
  static const farmBooks = '/farm-books';
  static const prices = '/prices';
  static const diagnosis = '/diagnosis';
  static const briefing = '/briefing';
  static const login = '/login';
  static const welcome = '/welcome';
  static const splash = '/splash';
}

const _authPaths = {Routes.login, Routes.welcome, Routes.splash};

/// Where the sign-in state forces the user; null means free to roam.
String? _authRedirect(AuthStatus status, String path) {
  final target = switch (status) {
    AuthStatus.loading => Routes.splash,
    AuthStatus.signedOut => Routes.login,
    AuthStatus.needsChoice => Routes.welcome,
    AuthStatus.ready => null,
  };
  if (target != null) return path == target ? null : target;
  return _authPaths.contains(path) ? Routes.home : null;
}

/// Without an [auth] listenable (tests) the router never redirects for sign-in state.
GoRouter buildRouter({
  String initialLocation = Routes.home,
  ValueListenable<AuthStatus>? auth,
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: auth,
  // `sarathi://talk` arrives as host "talk" with an empty path; the
  // `sarathi://screen/<name>` form (R-7) is mapped the same way.
  redirect: (context, state) {
    final uri = state.uri;
    if (auth != null && uri.scheme != 'sarathi') {
      final gate = _authRedirect(auth.value, uri.path);
      if (gate != null) return gate;
    }
    if (uri.scheme != 'sarathi') return null;
    if (uri.host == 'talk') return '${Routes.orb}?autostart=1'; // widget / deep link: start talking at once
    if (uri.host == 'screen' && uri.pathSegments.isNotEmpty) {
      return switch (uri.pathSegments.first) {
        'orb' => Routes.orb,
        'farm_books' => Routes.farmBooks,
        'prices' => Routes.prices,
        'diagnosis' => Routes.diagnosis,
        'briefing' => Routes.briefing,
        _ => Routes.home,
      };
    }
    return Routes.home;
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
    GoRoute(path: Routes.farmBooks, builder: (_, _) => const FarmBooksScreen()),
    GoRoute(
      path: Routes.prices,
      builder: (_, _) => const PriceAnalysisScreen(),
    ),
    GoRoute(path: Routes.diagnosis, builder: (_, _) => const DiagnosisScreen()),
    GoRoute(path: Routes.briefing, builder: (_, _) => const BriefingScreen()),
  ],
);

final routerProvider = Provider<GoRouter>((ref) {
  final status = ValueNotifier(ref.read(authControllerProvider).status);
  ref.listen(
    authControllerProvider.select((s) => s.status),
    (_, next) => status.value = next,
  );
  ref.onDispose(status.dispose);
  return buildRouter(auth: status);
});
