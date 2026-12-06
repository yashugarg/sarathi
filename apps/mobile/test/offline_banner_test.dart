import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sarathi/app/l10n/gen/app_localizations.dart';
import 'package:sarathi/core/data/offline_banner.dart';

const _text = 'Offline. Showing data from 3 Dec 2026';

Widget _host(bool fromCache) => MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Scaffold(
        body: OfflineBanner(fromCache: fromCache, asOf: '2026-12-03T10:00:00+05:30'),
      ),
    );

void main() {
  testWidgets('server snapshot within the grace period: banner never shows', (tester) async {
    await tester.pumpWidget(_host(true));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(_text), findsNothing);
    await tester.pumpWidget(_host(false));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text(_text), findsNothing);
  });

  testWidgets('still from cache after the grace period: banner shows', (tester) async {
    await tester.pumpWidget(_host(true));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(_text), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(_text), findsOneWidget);
    await tester.pumpWidget(_host(false));
    expect(find.text(_text), findsNothing);
  });

  testWidgets('not from cache: no banner', (tester) async {
    await tester.pumpWidget(_host(false));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(_text), findsNothing);
  });
}
