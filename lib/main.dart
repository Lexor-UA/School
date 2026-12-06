import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/config/app_environment.dart';
import 'core/theme/app_theme_provider.dart';
import 'core/router/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/services/push_notification_service.dart';
import 'package:swimming_school_app/shared/widgets/ios_keyboard_dismiss_wrapper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final resolvedFirebaseOptions = AppEnvironmentConfig.firebaseOptions;
  await Firebase.initializeApp(options: resolvedFirebaseOptions);

  // Enable offline persistence, caching, and Crashlytics on mobile.
  if (!kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      AppEnvironmentConfig.enableCrashlytics,
    );

    // Pass all uncaught "fatal" errors from the framework to Crashlytics
    FlutterError.onError = (errorDetails) {
      if (AppEnvironmentConfig.enableCrashlytics) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
      } else {
        FlutterError.presentError(errorDetails);
      }
    };

    // Pass all uncaught asynchronous errors that aren't handled by the Flutter framework
    PlatformDispatcher.instance.onError = (error, stack) {
      if (AppEnvironmentConfig.enableCrashlytics) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      }
      return true;
    };

    FirebaseCrashlytics.instance.log(
      'CitySwim App initialized [${AppEnvironmentConfig.current.badgeLabel}] -> ${resolvedFirebaseOptions.projectId}',
    );
  }

  await EasyLocalization.ensureInitialized();

  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['google_fonts'], license);
  });

  final prefs = await SharedPreferences.getInstance();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    if (!kIsWeb) {
      FirebaseCrashlytics.instance.recordError(
        details.exception,
        details.stack,
        reason:
            'ErrorWidget build failure: ${details.context?.toDescription()}',
        fatal: false,
      );
    }
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            kDebugMode ? details.exceptionAsString() : '',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  };

  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('uk'),
        Locale('en'),
        Locale('ru'),
        Locale('de'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('uk'),
      child: ProviderScope(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
        child: const SwimmingSchoolApp(),
      ),
    ),
  );
}

class CustomScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.trackpad,
  };
}

class SwimmingSchoolApp extends ConsumerStatefulWidget {
  const SwimmingSchoolApp({super.key});

  @override
  ConsumerState<SwimmingSchoolApp> createState() => _SwimmingSchoolAppState();
}

class _SwimmingSchoolAppState extends ConsumerState<SwimmingSchoolApp> {
  @override
  void initState() {
    super.initState();
    // Initialize push notifications after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(pushNotificationServiceProvider).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(goRouterProvider);
    final themeConfig = ref.watch(appThemeControllerProvider);
    final envBannerText = AppEnvironmentConfig.nonProductionBannerText();

    return MaterialApp.router(
      title: 'CitySwim',
      scaffoldMessengerKey: appScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      theme: themeConfig.toThemeData(),
      darkTheme: AppThemeConfig.darkOcean.toThemeData(),
      themeMode: themeConfig.isDark ? ThemeMode.dark : ThemeMode.light,
      scrollBehavior: CustomScrollBehavior(),
      builder: (context, child) {
        final mediaQueryData = MediaQuery.of(context);
        final effectiveScaler = resolveAppTextScaler(mediaQueryData);

        Widget content = IosKeyboardDismissWrapper(
          isDark: themeConfig.isDark,
          child: child ?? const SizedBox.shrink(),
        );
        if (envBannerText != null) {
          content = Stack(
            children: [
              content,
              Positioned(
                top: mediaQueryData.padding.top + 4,
                right: 8,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCCF59E0B),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white38, width: 0.8),
                    ),
                    child: Text(
                      envBannerText,
                      style: const TextStyle(
                        color: Color(0xFF04101D),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (themeConfig.isDark
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
          child: MediaQuery(
            data: mediaQueryData.copyWith(textScaler: effectiveScaler),
            child: content,
          ),
        );
      },
      routerConfig: router,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
    );
  }
}
