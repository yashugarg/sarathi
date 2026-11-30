import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';

class PriceAnalysisScreen extends StatelessWidget {
  const PriceAnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.priceAnalysisTitle)),
      body: Center(child: Text(l10n.placeholderComingSoon)),
    );
  }
}
