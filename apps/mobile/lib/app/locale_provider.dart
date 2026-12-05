import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const supportedLanguageCodes = ['hi', 'en'];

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
