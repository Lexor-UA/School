/// Shared presentation helpers for consistent phone, IBAN, age, pluralization,
/// localized branch naming, and Austrian EPC SEPA GiroCode QR generation.
class DisplayFormatters {
  DisplayFormatters._();

  static const String legacyViennaDemoPhone = '+43 1 234 5678';
  static const String canonicalViennaAdminPhone = '+4367763148001';

  /// Formats phone numbers consistently across all portals (`+380 XX YYY YY YY`,
  /// `+43 XXX XXXX XXXX`, etc.) while keeping legacy demo numbers clean.
  static String formatPhoneDisplay(String? raw) {
    if (raw == null) return '';
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    if (trimmed == legacyViennaDemoPhone) {
      trimmed = canonicalViennaAdminPhone;
    }

    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';

    // Normalize Ukrainian phone variants: 380XXXXXXXXX, 80XXXXXXXXX, 0XXXXXXXXX
    String normalizedDigits = digits;
    if (digits.length == 11 && digits.startsWith('80')) {
      normalizedDigits = '3$digits';
    } else if (digits.length == 10 && digits.startsWith('0')) {
      normalizedDigits = '38$digits';
    }

    if (normalizedDigits.startsWith('380') && normalizedDigits.length >= 12) {
      final op = normalizedDigits.substring(3, 5);
      final p1 = normalizedDigits.substring(5, 8);
      final p2 = normalizedDigits.substring(8, 10);
      final p3 = normalizedDigits.substring(10, 12);
      final tail = normalizedDigits.length > 12
          ? normalizedDigits.substring(12)
          : '';
      return '+380 $op $p1 $p2 $p3$tail';
    }

    if (normalizedDigits.startsWith('380') && normalizedDigits.length == 11) {
      final op = normalizedDigits.substring(3, 5);
      final p1 = normalizedDigits.substring(5, 8);
      final p2 = normalizedDigits.substring(8, 11);
      return '+380 $op $p1 $p2';
    }

    if (digits.startsWith('0') && digits.length >= 11) {
      final prefix = trimmed.startsWith('+') ? '+' : '';
      return '$prefix${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6, 8)} ${digits.substring(8)}';
    }

    // Austrian numbers (+43 ...)
    if (normalizedDigits.startsWith('43') && normalizedDigits.length >= 9) {
      final national = normalizedDigits.substring(2);
      if (national.length >= 10) {
        return '+43 ${national.substring(0, 3)} ${national.substring(3, 7)} ${national.substring(7)}';
      }
      if (national.length >= 7) {
        return '+43 ${national.substring(0, 3)} ${national.substring(3)}';
      }
      return '+43 $national';
    }

    // Fallback: ensure '+' prefix for international-looking numbers
    if (!trimmed.startsWith('+') && normalizedDigits.length >= 10) {
      return '+$normalizedDigits';
    }
    return trimmed;
  }

  /// Strips whitespace from an IBAN string for clipboard copying or QR payloads.
  static String stripIbanSpaces(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), '').toUpperCase().trim();

  /// Groups IBAN characters into blocks of 4 so trailing single characters
  /// do not wrap awkwardly onto a new line.
  static String formatIbanDisplay(String raw) {
    final clean = stripIbanSpaces(raw);
    if (clean.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < clean.length; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write(' ');
      }
      buffer.write(clean[i]);
    }
    return buffer.toString();
  }

  /// Returns a localized age label across `uk`, `de`, `en`, and `ru`.
  static String formatAgeLocalized(int age, String languageCode) {
    final lang = languageCode.toLowerCase();
    final mod10 = age % 10;
    final mod100 = age % 100;

    switch (lang) {
      case 'de':
        return age == 1 ? '1 Jahr' : '$age Jahre';
      case 'en':
        return age == 1 ? '1 yr' : '$age yrs';
      case 'ru':
        if (mod10 == 1 && mod100 != 11) return '$age год';
        if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
          return '$age года';
        }
        return '$age лет';
      case 'uk':
      default:
        if (mod10 == 1 && mod100 != 11) return '$age рік';
        if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
          return '$age роки';
        }
        return '$age років';
    }
  }

  /// Returns localized branch city display label for UI badges.
  static String localizedBranchCity(String branchId, String languageCode) {
    final lang = languageCode.toLowerCase();
    final isVienna = branchId.toLowerCase() == 'vienna';
    switch (lang) {
      case 'de':
        return isVienna ? 'Wien' : 'Kiew';
      case 'en':
        return isVienna ? 'Vienna' : 'Kyiv';
      case 'ru':
        return isVienna ? 'Вена' : 'Киев';
      case 'uk':
      default:
        return isVienna ? 'Відень' : 'Київ';
    }
  }

  /// Returns localized `CitySwim <City>` presentation label for modals/badges.
  static String localizedCitySwimBranchTitle(
    String branchId,
    String languageCode,
  ) {
    return 'CitySwim ${localizedBranchCity(branchId, languageCode)}';
  }

  /// Properly pluralized "N new messages" string for Slavic, German, and English.
  static String formatPluralNewMessages(int count, String languageCode) {
    final lang = languageCode.toLowerCase();
    final mod10 = count % 10;
    final mod100 = count % 100;

    switch (lang) {
      case 'de':
        return count == 1 ? '1 neue Nachricht' : '$count neue Nachrichten';
      case 'en':
        return count == 1 ? '1 new message' : '$count new messages';
      case 'ru':
        if (mod10 == 1 && mod100 != 11) return '$count новое сообщение';
        if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
          return '$count новых сообщения';
        }
        return '$count новых сообщений';
      case 'uk':
      default:
        if (mod10 == 1 && mod100 != 11) return '$count нове повідомлення';
        if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
          return '$count нових повідомлення';
        }
        return '$count нових повідомлень';
    }
  }

  /// Sanitizes duplicate words in activity log text (e.g. `104 занять занять`).
  static String sanitizeActivityLogTitle(String raw) {
    return raw.replaceAllMapped(
      RegExp(
        r'(занять|lessons|Einheiten|занятий)\s+\1',
        caseSensitive: false,
      ),
      (m) => m.group(1)!,
    );
  }

  /// Removes duplicated subscription keywords in payment purpose strings
  /// (e.g. `Оплата за абонемент Абонемент на 4 тренування...`).
  static String sanitizePaymentPurpose(String raw) {
    return raw.replaceAllMapped(
      RegExp(
        r'(абонемент|subscription|abo|abonnement|abonement)\s+\1(?=\s|$|[.,;:])',
        caseSensitive: false,
      ),
      (m) => m.group(1)!,
    );
  }

  /// Strips redundant venue suffix from street address when venue title
  /// is already displayed above it.
  static String stripDuplicateVenueFromAddress({
    required String address,
    required String venueTitle,
  }) {
    final trimmedAddr = address.trim();
    final trimmedVenue = venueTitle.trim();
    if (trimmedAddr.isEmpty || trimmedVenue.isEmpty) return trimmedAddr;
    final suffixComma = ', $trimmedVenue';
    if (trimmedAddr.endsWith(suffixComma)) {
      return trimmedAddr.substring(0, trimmedAddr.length - suffixComma.length).trim();
    }
    if (trimmedAddr == trimmedVenue) return '';
    return trimmedAddr;
  }

  /// Builds an EPC069-12 SEPA Credit Transfer QR payload (GiroCode) for Austrian
  /// and European banking apps (BAWAG P.S.K., Erste George, Raiffeisen, N26).
  static String buildEpcSepaQrPayload({
    required String beneficiaryName,
    required String iban,
    required double amountEur,
    required String remittanceInfo,
    String bic = 'BAWAATWW',
  }) {
    final cleanName = beneficiaryName
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
    final safeName = cleanName.length > 70
        ? cleanName.substring(0, 70)
        : cleanName;
    final cleanIban = stripIbanSpaces(iban);
    final cleanBic = bic.trim().toUpperCase();
    final safeAmount = amountEur > 0 ? amountEur.toStringAsFixed(2) : '0.00';
    final cleanPurpose = remittanceInfo
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
    final safePurpose = cleanPurpose.length > 140
        ? cleanPurpose.substring(0, 140)
        : cleanPurpose;

    return [
      'BCD',
      '002',
      '1',
      'SCT',
      cleanBic,
      safeName,
      cleanIban,
      'EUR$safeAmount',
      '',
      '',
      safePurpose,
    ].join('\n');
  }

  /// Formats an integer with space thousands separator (`1200` -> `1 200`).
  static String formatIntWithSpaces(int amount) {
    final s = amount.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(' ');
      }
      buf.write(s[i]);
    }
    return amount < 0 ? '-$buf' : buf.toString();
  }

  /// Prevents duplicated subscription word in payment purpose templates
  /// such as `Оплата за абонемент Абонемент на 4 тренування`.
  static String cleanPaymentPurpose(String raw) {
    return raw.replaceAllMapped(
      RegExp(
        r'\b(абонемент|абонемента|subscription|abonnement|abo)\s+(абонемент|subscription|abonnement|abo)\b',
        caseSensitive: false,
      ),
      (m) => m.group(2)!,
    );
  }
}
