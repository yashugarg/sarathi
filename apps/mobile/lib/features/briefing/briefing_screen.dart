import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';

class BriefingScreen extends StatelessWidget {
  const BriefingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.briefingTitle)),
      body: Center(child: Text(l10n.placeholderComingSoon)),
    );
  }
}
