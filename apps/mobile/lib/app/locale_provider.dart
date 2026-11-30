import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'package:flutter_riverpod/flutter_riverpod.dart';

const supportedLanguageCodes = ['hi', 'en'];

/// Locale resolution: farmer profile (set later) -> device locale -> hi.
class LocaleNotifier extends Notifier<ui.Locale> {
  @override
  ui.Locale build() => resolveLocale(
        profileLanguage: null,
        deviceLanguage: WidgetsBinding.instance.platformDispatcher.locale.languageCode,
      );

  void set(String languageCode) => state = resolveLocale(
        profileLanguage: languageCode,
        deviceLanguage: null,
      );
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
