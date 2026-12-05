import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_en.dart';
import 'package:sarathi/app/router.dart';
import 'package:sarathi/features/auth/auth_controller.dart';
import 'package:sarathi/features/auth/auth_gateway.dart';

class FakeGateway implements AuthGateway {
  String? claim;
  bool anonymous = true;
  String? sentCode;
  AuthFailure? applyFails;
  int claimRefreshes = 0;

  @override
  bool get isAnonymous => anonymous;
  @override
  Future<void> ensureSignedIn() async {}
  @override
  Future<String?> idToken({bool forceRefresh = false}) async => 'tok';
  @override
  Future<String?> farmerIdClaim({bool forceRefresh = false}) async {
    if (forceRefresh) claimRefreshes++;
    return claim;
  }

  @override
  void verifyPhone(
    String e164, {
    required void Function(String) onCodeSent,
    required void Function(Object) onAutoCredential,
    required void Function(AuthFailure) onFailed,
  }) {
    sentCode = e164;
    onCodeSent('vid');
  }

  @override
  Future<Object> credentialFor(String id, String code) async => code;
  @override
  Future<void> applyCredential(Object credential) async {
    if (credential != '123456') throw AuthException(AuthFailure.invalidCode);
    anonymous = false;
  }

  @override
  Future<void> signOut() async => claim = null;
}

class FakeApi implements AccountApi {
  FakeApi(this.gw, {this.isNew = true});
  final FakeGateway gw;
  final bool isNew;
  int sampleCalls = 0;

  @override
  Future<BootstrapResult> bootstrap(String t) async {
    gw.claim = 'uid1';
    return BootstrapResult(farmerId: 'uid1', isNew: isNew);
  }

  @override
  Future<void> sampleFarm(String t) async => sampleCalls++;
}

Future<(ProviderContainer, FakeGateway, FakeApi)> pump(
  WidgetTester tester, {
  bool isNew = true,
  String? claim,
}) async {
  tester.platformDispatcher.localeTestValue = const Locale('en');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  final gw = FakeGateway()..claim = claim;
  final api = FakeApi(gw, isNew: isNew);
  final container = ProviderContainer(
    overrides: [
      authGatewayProvider.overrideWithValue(gw),
      accountApiProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const SarathiApp()),
  );
  await tester.pumpAndSettle();
  return (container, gw, api);
}

void main() {
  final l = AppLocalizationsEn();

  testWidgets('signed out lands on login; OTP then sample farm reaches home', (
    tester,
  ) async {
    final (c, gw, api) = await pump(tester);
    expect(find.text(l.authPrompt), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phoneField')), '9876543210');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sendCode')));
    await tester.pumpAndSettle();
    expect(gw.sentCode, '+919876543210');

    await tester.enterText(find.byKey(const Key('codeField')), '123456');
    await tester.tap(find.byKey(const Key('verifyCode')));
    await tester.pumpAndSettle();
    expect(find.text(l.authWelcome), findsOneWidget);
    expect(gw.claimRefreshes, greaterThan(0));
    expect(c.read(currentFarmerIdProvider), 'uid1');

    await tester.tap(find.byKey(const Key('chooseSample')));
    await tester.pumpAndSettle();
    expect(api.sampleCalls, 1);
    expect(find.text(l.authWelcome), findsNothing);
    expect(c.read(authControllerProvider).status, AuthStatus.ready);
  });

  testWidgets('wrong code shows a message and resend unlocks after 30 s', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byKey(const Key('phoneField')), '9876543210');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sendCode')));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byKey(const Key('codeField')), '000000');
    await tester.tap(find.byKey(const Key('verifyCode')));
    await tester.pump();
    await tester.pump();
    expect(find.text(l.authErrorInvalidCode), findsOneWidget);

    TextButton resend() =>
        tester.widget<TextButton>(find.byKey(const Key('resend')));
    expect(resend().onPressed, isNull);
    await tester.pump(const Duration(seconds: 31));
    expect(resend().onPressed, isNotNull);
  });

  testWidgets('sample farm without SMS bootstraps and copies the sample', (
    tester,
  ) async {
    final (c, _, api) = await pump(tester);
    await tester.tap(find.byKey(const Key('trySample')));
    await tester.pumpAndSettle();
    expect(api.sampleCalls, 1);
    expect(c.read(authControllerProvider).status, AuthStatus.ready);
    expect(find.text(l.authPrompt), findsNothing);
  });

  testWidgets('returning user (claim present) skips login', (tester) async {
    final (c, _, _) = await pump(tester, claim: 'uid9');
    expect(c.read(currentFarmerIdProvider), 'uid9');
    expect(find.text(l.authPrompt), findsNothing);
  });

  testWidgets('signed-out state redirects any route to login', (tester) async {
    final status = ValueNotifier(AuthStatus.signedOut);
    final router = buildRouter(auth: status);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGatewayProvider.overrideWithValue(FakeGateway()),
          accountApiProvider.overrideWithValue(FakeApi(FakeGateway())),
        ],
        child: SarathiApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Routes.login);
    status.value = AuthStatus.ready;
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Routes.home);
  });
}
