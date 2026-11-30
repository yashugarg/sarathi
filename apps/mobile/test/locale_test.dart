import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/locale_provider.dart';
import 'package:sarathi/app/router.dart';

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
}
