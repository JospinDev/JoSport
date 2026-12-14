import 'i18n_data.dart';

/// The app's languages. French is the source: every text is written in French in the code and
/// looked up in [translations] for the others (French is shown when a translation is missing).
enum AppLang {
  fr('Français', 'fr_FR'),
  en('English', 'en_US'),
  es('Español', 'es_ES');

  const AppLang(this.label, this.dateLocale);

  /// The language's own name.
  final String label;

  /// Locale of dates ("lundi 14 décembre", "Monday, December 14", "lunes 14 de diciembre").
  final String dateLocale;
}

class Lang {
  static AppLang current = AppLang.fr;

  static String get date => current.dateLocale;
}

/// The text [fr] in the current language, with {0}, {1}… replaced by [args].
String tr(String fr, [List<Object?> args = const []]) {
  var s = fr;
  if (Lang.current != AppLang.fr) {
    final t = translations[fr];
    if (t != null) s = Lang.current == AppLang.en ? t.$1 : t.$2;
  }
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

/// [v] with [digits] decimals: "1,85" in French and Spanish, "1.85" in English.
String decimal(num v, int digits) {
  final s = v.toStringAsFixed(digits);
  return Lang.current == AppLang.en ? s : s.replaceAll('.', ',');
}
