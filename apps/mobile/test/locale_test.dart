import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/locale_provider.dart';
import 'package:sarathi/app/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('switching locale hi -> en re-renders Home in English',
      (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: SarathiApp(router: buildRouter())));
    await tester.pumpAndSettle();
    expect(find.text('नमस्ते'), findsOneWidget);

    container.read(localeProvider.notifier).set('en');
    await tester.pumpAndSettle();

    expect(find.text('Namaste'), findsOneWidget);
    expect(find.text('नमस्ते'), findsNothing);
  });

  test('unsupported device locale falls back to hi', () {
    expect(resolveLocale(deviceLanguage: 'fr').languageCode, 'hi');
    expect(resolveLocale(deviceLanguage: 'en').languageCode, 'en');
    expect(resolveLocale(profileLanguage: 'hi', deviceLanguage: 'en')
        .languageCode, 'hi');
  });

  test('chosen language persists and wins over the device locale', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(first.dispose);
    first.read(localeProvider.notifier).set('hi');
    expect(prefs.getString('language_code'), 'hi');

    // Fresh container (app restart) while the device locale is English.
    TestWidgetsFlutterBinding.ensureInitialized();
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.localeTestValue = const Locale('en');
    addTearDown(binding.platformDispatcher.clearLocaleTestValue);
    final second = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(second.dispose);
    expect(second.read(localeProvider).languageCode, 'hi');
  });
}
