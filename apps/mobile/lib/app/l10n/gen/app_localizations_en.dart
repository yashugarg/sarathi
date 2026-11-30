// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Sarathi';

  @override
  String get homeGreeting => 'Namaste';

  @override
  String get homeTalk => 'Talk';

  @override
  String get homeFarmBooks => 'Farm books';

  @override
  String get homePrices => 'Mandi prices';

  @override
  String get homeDiagnosis => 'Crop check';

  @override
  String get homeBriefing => 'Today\'s briefing';

  @override
  String get orbTitle => 'Sarathi is listening';

  @override
  String get farmBooksTitle => 'Farm books';

  @override
  String get priceAnalysisTitle => 'Mandi prices';

  @override
  String get diagnosisTitle => 'Crop check';

  @override
  String get briefingTitle => 'Today\'s briefing';

  @override
  String get placeholderComingSoon => 'Coming soon';

  @override
  String get languageToggle => 'Change language';
}
