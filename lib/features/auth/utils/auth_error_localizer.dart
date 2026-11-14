import 'package:easy_localization/easy_localization.dart';

/// Centralizes localization of client-side and server-side (`authGateway` / Firebase Auth)
/// authentication errors and generic system role display names across `uk`, `de`, `en`, `ru`.
class AuthErrorLocalizer {
  const AuthErrorLocalizer._();

  static const String manualLanguagePrefKey = 'user_selected_language_manually';

  static String trKey(
    String key, {
    Map<String, String>? namedArgs,
    String? languageCode,
  }) {
    final fallbackMap = _fallbacks[key];
    final lang = (languageCode ?? 'uk').trim().toLowerCase();

    // When an explicit languageCode override is supplied (e.g. unit tests or non-BuildContext callers),
    // prefer deterministic lookup if EasyLocalization is not initialized or bound to another locale.
    try {
      final resolved = namedArgs != null
          ? key.tr(namedArgs: namedArgs)
          : key.tr();
      if (resolved.isNotEmpty && resolved != key && !resolved.contains('{')) {
        if (languageCode == null) {
          return resolved;
        }
      }
    } catch (_) {}

    if (fallbackMap != null) {
      String template = fallbackMap[lang] ?? fallbackMap['uk'] ?? key;
      if (namedArgs != null) {
        namedArgs.forEach((k, v) {
          template = template.replaceAll('{$k}', v);
        });
      }
      return template;
    }
    return key;
  }

  static String _trKey(
    String key, {
    Map<String, String>? namedArgs,
    String? languageCode,
  }) =>
      trKey(key, namedArgs: namedArgs, languageCode: languageCode);

  /// Converts raw exceptions from `AuthController`, `FirebaseAuth`, or Cloud Run `authGateway`
  /// into clean user-facing text in the active language without technical stack traces.
  static String localize(Object error, {String? languageCode}) {
    String raw = error
        .toString()
        .replaceFirst(RegExp(r'^(Exception|StateError|ArgumentError):\s*'), '')
        .trim();

    if (raw.isEmpty) {
      return _trKey('auth.err_invalid_credentials', languageCode: languageCode);
    }

    final lower = raw.toLowerCase();

    // 1. Technical Cloud IAM / Custom Token signing errors (never leak console URLs to end-users)
    if (lower.contains('iam.serviceaccounts.signblob') ||
        lower.contains('create-custom-tokens')) {
      return _trKey('auth.err_server_token_config', languageCode: languageCode);
    }

    // 2. Network / Gateway availability
    if (lower.contains('сервер авторизації тимчасово недоступний') ||
        lower.contains('сервер не повернув') ||
        lower.contains('помилка авторизації (http 5') ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('timeoutexception') ||
        lower.contains('failed host lookup')) {
      return _trKey('auth.err_server_unavailable', languageCode: languageCode);
    }

    // 3. Staff not found with login capture
    final staffNotFoundMatch = RegExp(
      r'співробітника з логіном\s*["«„]([^"»“]+)["»“]\s*не знайдено',
      caseSensitive: false,
    ).firstMatch(raw);
    if (staffNotFoundMatch != null) {
      return _trKey(
        'auth.err_staff_not_found',
        namedArgs: {'login': staffNotFoundMatch.group(1) ?? ''},
        languageCode: languageCode,
      );
    }

    // 4. Client not found with login capture
    final clientNotFoundMatch = RegExp(
      r'клієнта з логіном\s*["«„]([^"»“]+)["»“]\s*не знайдено',
      caseSensitive: false,
    ).firstMatch(raw);
    if (clientNotFoundMatch != null) {
      return _trKey(
        'auth.err_client_not_found',
        namedArgs: {'login': clientNotFoundMatch.group(1) ?? ''},
        languageCode: languageCode,
      );
    }

    // 5. Login already taken capture
    final loginTakenMatch = RegExp(
      r'логін\s*["«„]([^"»“]+)["»“]\s*вже зайнятий',
      caseSensitive: false,
    ).firstMatch(raw);
    if (loginTakenMatch != null) {
      return _trKey(
        'auth.err_login_taken',
        namedArgs: {'login': loginTakenMatch.group(1) ?? ''},
        languageCode: languageCode,
      );
    }

    // 6. Staff portal redirect notice
    if (lower.contains('скористайтесь службовим входом')) {
      return _trKey('auth.err_use_staff_portal', languageCode: languageCode);
    }

    // 7. Rate limit / too many requests
    if (lower.contains('забагато невдалих спроб') ||
        lower.contains('too-many-requests') ||
        lower.contains('too many requests')) {
      return _trKey('auth.err_too_many_attempts', languageCode: languageCode);
    }

    // 8. Wrong password / invalid credentials
    if (raw == 'Невірний пароль' || lower == 'wrong password') {
      return _trKey('auth.err_wrong_password', languageCode: languageCode);
    }
    if (lower.contains('невірний email') ||
        lower.contains('wrong-password') ||
        lower.contains('invalid-credential') ||
        lower.contains('invalid_login_credentials')) {
      return _trKey('auth.err_invalid_credentials', languageCode: languageCode);
    }

    // 9. User not found
    if (lower.contains('користувача з такою електронною поштою не знайдено') ||
        lower.contains('user-not-found')) {
      return _trKey('auth.err_user_not_found', languageCode: languageCode);
    }

    // 10. Account disabled
    if (lower.contains('акаунт заблоковано') ||
        lower.contains('user-disabled')) {
      return _trKey('auth.err_account_disabled', languageCode: languageCode);
    }

    // 11. Email already in use
    if (lower.contains('вже зареєстрований') ||
        lower.contains('email-already-in-use')) {
      return _trKey('auth.err_email_already_in_use', languageCode: languageCode);
    }

    // 12. Reserved domain
    if (lower.contains('домен зарезервовано')) {
      return _trKey('auth.err_reserved_domain', languageCode: languageCode);
    }

    // 13. Weak / short password
    if (lower.contains('щонайменше 6 символів') ||
        lower.contains('пароль занадто простий') ||
        lower.contains('weak-password')) {
      return _trKey('auth.password_min_length', languageCode: languageCode);
    }

    // 14. Invalid email format
    if (lower.contains('некоректний формат email') ||
        lower.contains('введіть коректну електронну пошту') ||
        lower.contains('invalid-email')) {
      return _trKey('auth.enter_valid_email', languageCode: languageCode);
    }

    // 15. Staff & TOTP field validations
    if (lower.contains('введіть логін та пароль співробітника')) {
      return _trKey('auth.staff_fill_all_fields', languageCode: languageCode);
    }
    if (lower.contains('введіть логін та пароль')) {
      return _trKey('auth.fill_all_login_fields', languageCode: languageCode);
    }
    if (lower.contains('введіть логін співробітника')) {
      return _trKey('auth.err_enter_staff_login', languageCode: languageCode);
    }
    if (lower.contains('6-значний код із google authenticator') &&
        lower.contains('введіть')) {
      return _trKey('auth.err_enter_totp_code', languageCode: languageCode);
    }
    if (lower == 'введіть пароль') {
      return _trKey('auth.err_enter_password', languageCode: languageCode);
    }
    if (lower.contains('google authenticator')) {
      return _trKey('auth.err_invalid_totp', languageCode: languageCode);
    }

    // 16. Session / token expiration
    if (lower.contains('сесія недійсна') ||
        lower.contains('необхідна активна авторизована сесія') ||
        lower.contains('необхідна авторизація') ||
        lower.contains('порожній токен авторизації') ||
        lower.contains('не вдалося отримати токен авторизації') ||
        lower.contains('[cloud_firestore/unauthenticated]') ||
        lower.contains('unauthenticated')) {
      return _trKey('auth.err_session_expired', languageCode: languageCode);
    }

    // 17. Permissions (including raw Firestore permission-denied exceptions)
    if (lower.contains('недостатньо прав') ||
        lower.contains('доступна лише адміністратору') ||
        lower.contains('доступна лише адміністрації') ||
        lower.contains('permission-denied') ||
        lower.contains('missing or insufficient permissions')) {
      return _trKey(
        'auth.err_insufficient_permissions',
        languageCode: languageCode,
      );
    }

    // 18. Profile resolution
    if (lower.contains('не вдалося визначити профіль користувача') ||
        lower.contains('не вдалося створити профіль авторизації')) {
      return _trKey(
        'auth.err_profile_not_resolved',
        languageCode: languageCode,
      );
    }

    return raw;
  }

  /// Localizes generic/system role names (`Owner`, `Власник`, `Адміністратор Київ`, `Адміністратор Відень`, `Тренер`)
  /// while keeping custom human names (`Олена Коваль`, `Lukas Gruber`) intact.
  static String localizeStaffOrRoleName(
    String? rawName, {
    required String role,
    required String languageCode,
  }) {
    final trimmed = (rawName ?? '').trim();
    final lower = trimmed.toLowerCase();
    final rLower = role.trim().toLowerCase();

    if (rLower == 'owner' || rLower == 'superadmin') {
      if (trimmed.isEmpty ||
          lower == 'owner' ||
          lower == 'власник' ||
          lower == 'владелец' ||
          lower == 'inhaber') {
        return _trKey('auth.default_owner', languageCode: languageCode);
      }
      return trimmed;
    }

    if (rLower == 'admin') {
      if (lower == 'адміністратор київ' ||
          lower == 'администратор киев' ||
          lower == 'admin kyiv' ||
          lower == 'administrator kyiv' ||
          lower == 'administrator kiew') {
        return _trKey(
          'owner.staff.system_admin_kyiv',
          languageCode: languageCode,
        );
      }
      if (lower == 'адміністратор відень' ||
          lower == 'администратор вена' ||
          lower == 'admin vienna' ||
          lower == 'administrator vienna' ||
          lower == 'administrator wien') {
        return _trKey(
          'owner.staff.system_admin_vienna',
          languageCode: languageCode,
        );
      }
      if (trimmed.isEmpty ||
          lower == 'admin' ||
          lower == 'administrator' ||
          lower == 'адмін' ||
          lower == 'админ' ||
          lower == 'адміністратор' ||
          lower == 'администратор') {
        return _trKey('auth.default_admin', languageCode: languageCode);
      }
      return trimmed;
    }

    if (rLower == 'coach') {
      if (trimmed.isEmpty ||
          lower == 'coach' ||
          lower == 'trainer' ||
          lower == 'тренер') {
        final lang = languageCode.trim().toLowerCase();
        if (lang == 'de') return 'Trainer';
        if (lang == 'en') return 'Coach';
        return 'Тренер';
      }
      return trimmed;
    }

    return trimmed;
  }

  static const Map<String, Map<String, String>> _fallbacks = {
    'auth.err_enter_staff_login': {
      'uk': 'Введіть логін співробітника',
      'de': 'Bitte Mitarbeiter-Login eingeben',
      'en': 'Please enter staff login',
      'ru': 'Введите логин сотрудника',
    },
    'auth.err_enter_totp_code': {
      'uk': 'Введіть 6-значний код із Google Authenticator',
      'de': 'Bitte 6-stelligen Google-Authenticator-Code eingeben',
      'en': 'Please enter the 6-digit Google Authenticator code',
      'ru': 'Введите 6-значный код из Google Authenticator',
    },
    'auth.err_enter_password': {
      'uk': 'Введіть пароль',
      'de': 'Bitte Passwort eingeben',
      'en': 'Please enter password',
      'ru': 'Введите пароль',
    },
    'auth.err_invalid_credentials': {
      'uk': 'Невірний email, логін або пароль',
      'de': 'Ungültige E-Mail, Login oder Passwort',
      'en': 'Invalid email, login, or password',
      'ru': 'Неверный email, логин или пароль',
    },
    'auth.err_wrong_password': {
      'uk': 'Невірний пароль',
      'de': 'Falsches Passwort',
      'en': 'Incorrect password',
      'ru': 'Неверный пароль',
    },
    'auth.err_user_not_found': {
      'uk': 'Користувача з такими даними не знайдено',
      'de': 'Kein Konto mit diesen Zugangsdaten gefunden',
      'en': 'No user found with these credentials',
      'ru': 'Пользователь с такими данными не найден',
    },
    'auth.err_staff_not_found': {
      'uk': 'Співробітника з логіном «{login}» не знайдено або невірний пароль',
      'de':
          'Mitarbeiter mit Login „{login}“ nicht gefunden oder falsches Passwort',
      'en': 'Staff member "{login}" not found or incorrect password',
      'ru': 'Сотрудник с логином «{login}» не найден или неверный пароль',
    },
    'auth.err_client_not_found': {
      'uk': 'Клієнта з логіном «{login}» не знайдено або невірний пароль',
      'de': 'Kunde mit Login „{login}“ nicht gefunden oder falsches Passwort',
      'en': 'Client "{login}" not found or incorrect password',
      'ru': 'Клиент с логином «{login}» не найден или неверный пароль',
    },
    'auth.err_use_staff_portal': {
      'uk': 'Для входу персоналу скористайтесь кнопкою «Вхід для персоналу»',
      'de': 'Bitte nutzen Sie für Mitarbeiter den Button „Mitarbeiter-Login“',
      'en': 'Please use the "Staff Login" button for staff accounts',
      'ru': 'Для входа персонала воспользуйтесь кнопкой «Вход для персонала»',
    },
    'auth.err_account_disabled': {
      'uk': 'Акаунт заблоковано',
      'de': 'Konto wurde gesperrt',
      'en': 'Account has been disabled',
      'ru': 'Аккаунт заблокирован',
    },
    'auth.err_too_many_attempts': {
      'uk': 'Забагато невдалих спроб. Зачекайте кілька хвилин і спробуйте знову',
      'de':
          'Zu viele Fehlversuche. Bitte warten Sie einige Minuten und versuchen Sie es erneut',
      'en': 'Too many failed attempts. Please wait a few minutes and try again',
      'ru':
          'Слишком много неудачных попыток. Подождите несколько минут и попробуйте снова',
    },
    'auth.err_reserved_domain': {
      'uk': 'Цей поштовий домен зарезервовано системою',
      'de': 'Diese E-Mail-Domain ist vom System reserviert',
      'en': 'This email domain is reserved by the system',
      'ru': 'Этот почтовый домен зарезервирован системой',
    },
    'auth.err_email_already_in_use': {
      'uk': 'Користувач із таким email вже зареєстрований. Будь ласка, увійдіть.',
      'de':
          'Diese E-Mail-Adresse ist bereits registriert. Bitte melden Sie sich an.',
      'en': 'An account with this email already exists. Please sign in.',
      'ru':
          'Пользователь с таким email уже зарегистрирован. Пожалуйста, войдите.',
    },
    'auth.password_min_length': {
      'uk': 'Пароль має містити щонайменше 6 символів',
      'de': 'Das Passwort muss mindestens 6 Zeichen lang sein',
      'en': 'Password must be at least 6 characters',
      'ru': 'Пароль должен содержать минимум 6 символов',
    },
    'auth.enter_valid_email': {
      'uk': 'Введіть коректний Email',
      'de': 'Gültige E-Mail eingeben',
      'en': 'Enter a valid email',
      'ru': 'Введите корректный Email',
    },
    'auth.staff_fill_all_fields': {
      'uk': 'Введіть службовий логін та пароль',
      'de': 'Mitarbeiter-Login und Passwort eingeben',
      'en': 'Enter staff login and password',
      'ru': 'Введите служебный логин и пароль',
    },
    'auth.fill_all_login_fields': {
      'uk': 'Заповніть усі поля для входу',
      'de': 'Bitte alle Anmeldefelder ausfüllen',
      'en': 'Fill in all login fields',
      'ru': 'Заполните все поля для входа',
    },
    'auth.err_session_expired': {
      'uk': 'Сесія недійсна або застаріла. Будь ласка, увійдіть повторно.',
      'de': 'Sitzung ungültig oder abgelaufen. Bitte erneut anmelden.',
      'en': 'Session is invalid or expired. Please sign in again.',
      'ru': 'Сессия недействительна или устарела. Пожалуйста, войдите снова.',
    },
    'auth.err_invalid_totp': {
      'uk': 'Невірний або неактивований код Google Authenticator',
      'de': 'Ungültiger oder nicht aktivierter Google-Authenticator-Code',
      'en': 'Invalid or unactivated Google Authenticator code',
      'ru': 'Неверный или неактивированный код Google Authenticator',
    },
    'auth.err_login_taken': {
      'uk': 'Логін «{login}» вже зайнятий іншим користувачем',
      'de': 'Der Login „{login}“ wird bereits verwendet',
      'en': 'Login "{login}" is already taken',
      'ru': 'Логин «{login}» уже занят другим пользователем',
    },
    'auth.err_insufficient_permissions': {
      'uk': 'Недостатньо прав для виконання цієї дії',
      'de': 'Unzureichende Berechtigungen für diese Aktion',
      'en': 'Insufficient permissions to perform this action',
      'ru': 'Недостаточно прав для выполнения этого действия',
    },
    'auth.err_server_unavailable': {
      'uk': 'Сервер авторизації тимчасово недоступний. Спробуйте трохи пізніше.',
      'de':
          'Der Anmeldeserver ist vorübergehend nicht erreichbar. Bitte später erneut versuchen.',
      'en':
          'Authentication server is temporarily unavailable. Please try again shortly.',
      'ru': 'Сервер авторизации временно недоступен. Попробуйте чуть позже.',
    },
    'auth.err_server_token_config': {
      'uk':
          'Тимчасова помилка конфігурації сервера токенів. Зверніться до адміністратора.',
      'de':
          'Vorübergehender Server-Konfigurationsfehler (Token-Signierung). Bitte Administrator kontaktieren.',
      'en':
          'Temporary token server configuration issue. Please contact the administrator.',
      'ru':
          'Временная ошибка конфигурации сервера токенов. Обратитесь к администратору.',
    },
    'auth.err_profile_not_resolved': {
      'uk': 'Не вдалося визначити профіль користувача',
      'de': 'Benutzerprofil konnte nicht ermittelt werden',
      'en': 'Could not resolve user profile',
      'ru': 'Не удалось определить профиль пользователя',
    },
    'auth.err_invitation_failed': {
      'uk': 'Помилка надсилання запрошення',
      'de': 'Fehler beim Senden der Einladung',
      'en': 'Failed to send invitation',
      'ru': 'Ошибка отправки приглашения',
    },
    'auth.default_user': {
      'uk': 'Користувач',
      'de': 'Benutzer',
      'en': 'User',
      'ru': 'Пользователь',
    },
    'auth.default_client': {
      'uk': 'Клієнт',
      'de': 'Kunde',
      'en': 'Client',
      'ru': 'Клиент',
    },
    'auth.default_apple_user': {
      'uk': 'Користувач Apple',
      'de': 'Apple-Nutzer',
      'en': 'Apple User',
      'ru': 'Пользователь Apple',
    },
    'auth.default_owner': {
      'uk': 'Власник',
      'de': 'Inhaber',
      'en': 'Owner',
      'ru': 'Владелец',
    },
    'auth.default_admin': {
      'uk': 'Адміністратор',
      'de': 'Administrator',
      'en': 'Administrator',
      'ru': 'Администратор',
    },
    'owner.staff.system_admin_kyiv': {
      'uk': 'Адміністратор Київ',
      'de': 'Administrator Kiew',
      'en': 'Administrator Kyiv',
      'ru': 'Администратор Киев',
    },
    'owner.staff.system_admin_vienna': {
      'uk': 'Адміністратор Відень',
      'de': 'Administrator Wien',
      'en': 'Administrator Vienna',
      'ru': 'Администратор Вена',
    },
  };
}
