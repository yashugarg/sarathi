import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/gen/app_localizations.dart';

/// One per ARB file (gen_l10n): a new language is a new `app_<code>.arb`, no code change.
final supportedLanguageCodes = [
  for (final l in AppLocalizations.supportedLocales) l.languageCode,
];

const _languagePrefKey = 'language_code';

/// Loaded in main() before runApp so the first frame already has the saved
/// language. Null in tests that don't care about persistence.
final sharedPreferencesProvider = Provider<SharedPreferences?>((_) => null);

/// Locale resolution: saved choice -> device locale -> hi.
class LocaleNotifier extends Notifier<ui.Locale> {
  @override
  ui.Locale build() => resolveLocale(
        profileLanguage:
            ref.read(sharedPreferencesProvider)?.getString(_languagePrefKey),
        deviceLanguage: WidgetsBinding.instance.platformDispatcher.locale.languageCode,
      );

  /// The language switch: steps through every language that has an ARB file.
  void next() {
    final i = supportedLanguageCodes.indexOf(state.languageCode);
    set(supportedLanguageCodes[(i + 1) % supportedLanguageCodes.length]);
  }

  void set(String languageCode) {
    state = resolveLocale(profileLanguage: languageCode, deviceLanguage: null);
    ref.read(sharedPreferencesProvider)?.setString(_languagePrefKey, state.languageCode);
  }
}

ui.Locale resolveLocale({String? profileLanguage, String? deviceLanguage}) {
  for (final code in [profileLanguage, deviceLanguage]) {
    if (code != null && supportedLanguageCodes.contains(code)) {
      return ui.Locale(code);
    }
  }
  return const ui.Locale('hi');
}

final localeProvider =
    NotifierProvider<LocaleNotifier, ui.Locale>(LocaleNotifier.new);
