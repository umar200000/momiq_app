import 'core/localization/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'core/config/app_environment.dart';
import 'core/startup/startup_gate.dart';
import 'features/profile/presentation/profile_export_tile.dart'
    show clearInterruptedProfileExports;

import 'core/theme/app_colors.dart';
import 'features/splash/presentation/pages/splash_page.dart';
import 'features/customer/data/customer_api.dart';
import 'features/role_selection/presentation/pages/role_selection_page.dart';

Stream<LicenseEntry> bundledFontLicenses() async* {
  const files = {
    'Quicksand': 'assets/fonts/OFL.txt',
    'Baloo 2': 'assets/fonts/Baloo2-OFL.txt',
  };
  for (final entry in files.entries) {
    yield LicenseEntryWithLineBreaks([
      entry.key,
    ], await rootBundle.loadString(entry.value));
  }
}

void main() {
  final startupClock = Stopwatch()..start();
  void trace(String stage) {
    if (kDebugMode) {
      debugPrint('Momiq startup: $stage ${startupClock.elapsedMilliseconds}ms');
    }
  }

  WidgetsFlutterBinding.ensureInitialized();
  trace('binding');
  LicenseRegistry.addLicense(bundledFontLicenses);
  WidgetsBinding.instance.addPostFrameCallback((_) => trace('first-frame'));
  runApp(
    AppLanguage(
      child: Momiq(
        prepare: () async {
          AppEnvironment.current.validate(release: kReleaseMode);
          await clearInterruptedProfileExports();
          trace('exports');
          await AppLanguage.restore();
          trace('language');
        },
      ),
    ),
  );
}

class Momiq extends StatefulWidget {
  const Momiq({super.key, this.prepare});
  final Future<void> Function()? prepare;

  @override
  State<Momiq> createState() => _MomiqState();
}

class _MomiqState extends State<Momiq> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    CustomerApi.revokedSessions.addListener(_sessionRevoked);
  }

  void _sessionRevoked() {
    final version = CustomerApi.revokedSessions.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          CustomerApi.active != null ||
          CustomerApi.sessionVersion != version) {
        return;
      }
      _navigator.currentState?.pushAndRemoveUntil<void>(
        MaterialPageRoute(builder: (_) => const RoleSelectionPage()),
        (_) => false,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    CustomerApi.revokedSessions.removeListener(_sessionRevoked);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<AppLanguage>();
    return MaterialApp(
      navigatorKey: _navigator,
      locale: Locale(AppLanguage.current.value),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('uz'), Locale('en'), Locale('ru')],
      title: 'Momiq',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AppEnvironment.current.name == 'production'
          ? child!
          : Banner(
              message: AppEnvironment.current.name.toUpperCase(),
              location: BannerLocation.topEnd,
              child: child!,
            ),
      theme: ThemeData(
        fontFamily: 'Quicksand',
        scaffoldBackgroundColor: AppColors.cream,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.gold),
        useMaterial3: true,
      ),
      home: widget.prepare == null
          ? const SplashPage()
          : StartupGate(prepare: widget.prepare!, child: const SplashPage()),
    );
  }
}
