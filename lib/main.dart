import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/intro.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'core/notifications.dart';
import 'features/alerts/alerts_host.dart';
import 'features/onboarding/onboarding.dart';
import 'core/i18n.dart';
import 'state/alert_prefs.dart';
import 'state/favorites.dart';
import 'state/language.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // Dates in French, English and Spanish.
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  Language.load(prefs);
  await Notifications.init();
  runApp(
    // A new language rebuilds everything (screens and loaded data), on the same page.
    ValueListenableBuilder<AppLang>(
      valueListenable: Language.notifier,
      builder: (_, lang, _) => ProviderScope(
        key: ValueKey(lang),
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          favoritesStoreProvider.overrideWithValue(FavoritesStore(prefs)),
        ],
        child: JoSportApp(lang: lang),
      ),
    ),
  );
}

class JoSportApp extends StatelessWidget {
  const JoSportApp({super.key, required this.lang});
  final AppLang lang;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'JoSport',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: appRouter,
      builder: (context, child) => AlertsHost(
        child: IntroOverlay(child: OnboardingGate(child: child ?? const SizedBox.shrink())),
      ),
      locale: Locale(lang.name),
      supportedLocales: [for (final l in AppLang.values) Locale(l.name)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
