import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n.dart';

/// The chosen language, saved on the phone. Changing it rebuilds the whole app in that language.
class Language {
  static const _key = 'app_lang_v1';
  static final notifier = ValueNotifier<AppLang>(AppLang.fr);

  /// The saved language, or the phone's when it is English or Spanish (French otherwise).
  static void load(SharedPreferences prefs) {
    final saved = prefs.getString(_key);
    final device = PlatformDispatcher.instance.locale.languageCode;
    final lang = AppLang.values.where((l) => l.name == (saved ?? device)).firstOrNull ?? AppLang.fr;
    _apply(lang);
  }

  static Future<void> set(AppLang lang) async {
    if (lang == Lang.current) return;
    await (await SharedPreferences.getInstance()).setString(_key, lang.name);
    _apply(lang);
    // Pages kept by the router and const widgets are not rebuilt on their own: rebuild every widget.
    WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll(WidgetsBinding.instance.rootElement));
  }

  static void _rebuildAll(Element? element) {
    if (element == null) return;
    element.markNeedsBuild();
    element.visitChildren(_rebuildAll);
  }

  static void _apply(AppLang lang) {
    Lang.current = lang;
    Intl.defaultLocale = lang.dateLocale;
    notifier.value = lang;
  }
}

/// Flags shown next to each language.
String langFlag(AppLang l) => switch (l) {
  AppLang.fr => '🇫🇷',
  AppLang.en => '🇬🇧',
  AppLang.es => '🇪🇸',
};
