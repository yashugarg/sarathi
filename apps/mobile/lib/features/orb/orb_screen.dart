import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';

class OrbScreen extends StatelessWidget {
  const OrbScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.orbTitle)),
      body: Center(child: Text(l10n.placeholderComingSoon)),
    );
  }
}
