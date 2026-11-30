import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';

class FarmBooksScreen extends StatelessWidget {
  const FarmBooksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.farmBooksTitle)),
      body: Center(child: Text(l10n.placeholderComingSoon)),
    );
  }
}
