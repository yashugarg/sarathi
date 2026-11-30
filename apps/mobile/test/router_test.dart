import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/app.dart';
import 'package:sarathi/app/l10n/gen/app_localizations_hi.dart';
import 'package:sarathi/app/router.dart';

void main() {
  testWidgets('sarathi://talk deep link opens the Orb overlay', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final router = buildRouter(initialLocation: 'sarathi://talk');
    await tester.pumpWidget(
        ProviderScope(child: SarathiApp(router: router)));
    await tester.pumpAndSettle();

    expect(find.text(AppLocalizationsHi().orbTitle), findsOneWidget);
    expect(router.state.uri.path, Routes.orb);
  });

  testWidgets('starts on Home in Hindi', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('hi');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(
        ProviderScope(child: SarathiApp(router: buildRouter())));
    await tester.pumpAndSettle();

    expect(find.text('नमस्ते'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
