import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart';
import 'package:swimming_school_app/firebase_options.dart';

/// Середовище запуску додатку CitySwim / AquatixLab.
enum AppEnvironment {
  dev,
  staging,
  prod;

  static AppEnvironment parse(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'dev':
      case 'development':
        return AppEnvironment.dev;
      case 'staging':
      case 'stage':
      case 'qa':
        return AppEnvironment.staging;
      case 'prod':
      case 'production':
      default:
        return AppEnvironment.prod;
    }
  }

  bool get isProduction => this == AppEnvironment.prod;
  bool get isStaging => this == AppEnvironment.staging;
  bool get isDevelopment => this == AppEnvironment.dev;

  String get badgeLabel {
    switch (this) {
      case AppEnvironment.dev:
        return 'DEV';
      case AppEnvironment.staging:
        return 'STAGING';
      case AppEnvironment.prod:
        return 'PROD';
    }
  }
}

/// Конфігурація середовища (`--dart-define=APP_ENV=prod|staging|dev`).
///
/// - За наявності `--dart-define=FIREBASE_PROJECT_ID=...` та супутніх ключів
///   автоматично ізолює клієнта на окремий тестовий Firebase-проєкт.
/// - Якщо увімкнено `--dart-define=STRICT_ENV_ISOLATION=true`, спроба запустити
///   `staging` або `dev` поверх бойового `city-swim` блокується зі `StateError`.
class AppEnvironmentConfig {
  AppEnvironmentConfig._();

  static const String _rawEnv = String.fromEnvironment('APP_ENV', defaultValue: 'prod');
  static const bool _strictEnvIsolation = bool.fromEnvironment(
    'STRICT_ENV_ISOLATION',
    defaultValue: false,
  );
  static const String _overrideProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String _overrideApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String _overrideAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String _overrideMessagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String _overrideStorageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const String _overrideAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const String _firebaseVapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  static AppEnvironment get current => AppEnvironment.parse(_rawEnv);

  static bool get strictEnvIsolation => _strictEnvIsolation;

  static String? get firebaseVapidKey => _nonEmptyOrNull(_firebaseVapidKey);

  /// У `dev`-середовищі та `kDebugMode` не засмічуємо бойовий Crashlytics.
  static bool get enableCrashlytics => !kIsWeb && !kDebugMode && !current.isDevelopment;

  /// Повертає `true`, якщо задано окремий (не бойовий) Firebase-проєкт.
  static bool hasDedicatedEnvironmentProject({
    FirebaseOptions? baseOptionsOverride,
    String? projectIdOverride,
  }) {
    final base = baseOptionsOverride ?? DefaultFirebaseOptions.currentPlatform;
    final customProjectId =
        _nonEmptyOrNull(projectIdOverride) ?? _nonEmptyOrNull(_overrideProjectId);
    return customProjectId != null && customProjectId != base.projectId;
  }

  /// Текстовий підпис для кутового індикатора в не-продакшн збірках.
  static String? nonProductionBannerText({
    AppEnvironment? environmentOverride,
    FirebaseOptions? baseOptionsOverride,
    String? projectIdOverride,
  }) {
    final env = environmentOverride ?? current;
    if (env.isProduction) return null;
    final isolated = hasDedicatedEnvironmentProject(
      baseOptionsOverride: baseOptionsOverride,
      projectIdOverride: projectIdOverride,
    );
    return isolated ? env.badgeLabel : '${env.badgeLabel} • SHARED-DB';
  }

  /// Повертає `FirebaseOptions` для поточної платформи з підтримкою безпечного перевизначення
  /// на ізольований `staging` / `dev` Firebase-проєкт через `--dart-define`.
  static FirebaseOptions resolveFirebaseOptions({
    AppEnvironment? environmentOverride,
    FirebaseOptions? baseOptionsOverride,
    String? projectIdOverride,
    String? apiKeyOverride,
    String? appIdOverride,
    String? messagingSenderIdOverride,
    String? storageBucketOverride,
    String? authDomainOverride,
    bool? strictIsolationOverride,
  }) {
    final env = environmentOverride ?? current;
    final base = baseOptionsOverride ?? DefaultFirebaseOptions.currentPlatform;
    final strictIsolation = strictIsolationOverride ?? _strictEnvIsolation;

    final customProjectId =
        _nonEmptyOrNull(projectIdOverride) ?? _nonEmptyOrNull(_overrideProjectId);
    final effectiveProjectId = customProjectId ?? base.projectId;

    if (!env.isProduction && strictIsolation && effectiveProjectId == base.projectId) {
      throw StateError(
        'STRICT_ENV_ISOLATION: Середовище ${env.badgeLabel} налаштоване на сувору ізоляцію, '
        'але підключається до бойового проєкту "${base.projectId}". '
        'Передайте --dart-define=FIREBASE_PROJECT_ID=<staging-project-id> та відповідні ключі.',
      );
    }

    final effectiveApiKey = _nonEmptyOrNull(apiKeyOverride) ??
        _nonEmptyOrNull(_overrideApiKey) ??
        base.apiKey;
    final effectiveAppId = _nonEmptyOrNull(appIdOverride) ??
        _nonEmptyOrNull(_overrideAppId) ??
        base.appId;
    final effectiveSenderId = _nonEmptyOrNull(messagingSenderIdOverride) ??
        _nonEmptyOrNull(_overrideMessagingSenderId) ??
        base.messagingSenderId;
    final effectiveBucket = _nonEmptyOrNull(storageBucketOverride) ??
        _nonEmptyOrNull(_overrideStorageBucket) ??
        (effectiveProjectId != base.projectId
            ? '$effectiveProjectId.firebasestorage.app'
            : base.storageBucket);
    final effectiveAuthDomain = _nonEmptyOrNull(authDomainOverride) ??
        _nonEmptyOrNull(_overrideAuthDomain) ??
        (effectiveProjectId != base.projectId && base.authDomain != null
            ? '$effectiveProjectId.firebaseapp.com'
            : base.authDomain);

    return FirebaseOptions(
      apiKey: effectiveApiKey,
      appId: effectiveAppId,
      messagingSenderId: effectiveSenderId,
      projectId: effectiveProjectId,
      authDomain: effectiveAuthDomain,
      storageBucket: effectiveBucket,
      measurementId: base.measurementId,
      iosBundleId: base.iosBundleId,
      androidClientId: base.androidClientId,
      iosClientId: base.iosClientId,
    );
  }

  static FirebaseOptions get firebaseOptions => resolveFirebaseOptions();

  static String? _nonEmptyOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
