import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/admin/presentation/widgets/payment_subscriptions_list_section.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

void main() {
  group('DisplayFormatters', () {
    test('formats Ukrainian and Austrian phone numbers uniformly', () {
      expect(
        DisplayFormatters.formatPhoneDisplay('0671234567'),
        '+380 67 123 45 67',
      );
      expect(
        DisplayFormatters.formatPhoneDisplay('+380991112233'),
        '+380 99 111 22 33',
      );
      expect(
        DisplayFormatters.formatPhoneDisplay('+4367763148001'),
        '+43 677 6314 8001',
      );
      expect(
        DisplayFormatters.formatPhoneDisplay('+43 1 234 5678'),
        '+43 677 6314 8001',
      );
      expect(DisplayFormatters.formatPhoneDisplay(''), '');
    });

    test('formats and strips IBAN spacing cleanly', () {
      const rawIban = 'AT89 1400 0009 1026 2955';
      const stripped = 'AT891400000910262955';
      expect(DisplayFormatters.stripIbanSpaces(rawIban), stripped);
      expect(DisplayFormatters.formatIbanDisplay(stripped), rawIban);
    });

    test('localizes age across uk, de, en, ru', () {
      expect(DisplayFormatters.formatAgeLocalized(1, 'uk'), '1 рік');
      expect(DisplayFormatters.formatAgeLocalized(3, 'uk'), '3 роки');
      expect(DisplayFormatters.formatAgeLocalized(9, 'uk'), '9 років');
      expect(DisplayFormatters.formatAgeLocalized(1, 'de'), '1 Jahr');
      expect(DisplayFormatters.formatAgeLocalized(7, 'de'), '7 Jahre');
      expect(DisplayFormatters.formatAgeLocalized(1, 'en'), '1 yr');
      expect(DisplayFormatters.formatAgeLocalized(9, 'en'), '9 yrs');
      expect(DisplayFormatters.formatAgeLocalized(9, 'ru'), '9 лет');
    });

    test('pluralizes new message counts accurately', () {
      expect(DisplayFormatters.formatPluralNewMessages(1, 'uk'), '1 нове повідомлення');
      expect(DisplayFormatters.formatPluralNewMessages(2, 'uk'), '2 нових повідомлення');
      expect(DisplayFormatters.formatPluralNewMessages(5, 'uk'), '5 нових повідомлень');
      expect(DisplayFormatters.formatPluralNewMessages(1, 'de'), '1 neue Nachricht');
      expect(DisplayFormatters.formatPluralNewMessages(2, 'de'), '2 neue Nachrichten');
      expect(DisplayFormatters.formatPluralNewMessages(1, 'en'), '1 new message');
      expect(DisplayFormatters.formatPluralNewMessages(2, 'en'), '2 new messages');
    });

    test('localizes CitySwim branch titles per locale', () {
      expect(DisplayFormatters.localizedCitySwimBranchTitle('kyiv', 'uk'), 'CitySwim Київ');
      expect(DisplayFormatters.localizedCitySwimBranchTitle('vienna', 'de'), 'CitySwim Wien');
      expect(DisplayFormatters.localizedCitySwimBranchTitle('vienna', 'en'), 'CitySwim Vienna');
    });

    test('sanitizes duplicated words in activity logs and addresses', () {
      expect(
        DisplayFormatters.sanitizeActivityLogTitle('Створено 104 занять занять'),
        'Створено 104 занять',
      );
      expect(
        DisplayFormatters.stripDuplicateVenueFromAddress(
          address: 'вул. Героїв Полку Азов 14, СРК Восход',
          venueTitle: 'СРК Восход',
        ),
        'вул. Героїв Полку Азов 14',
      );
    });

    test('formats 11-digit UA phones and sanitizes payment purposes (Round 2)', () {
      expect(
        DisplayFormatters.formatPhoneDisplay('+38050123456'),
        '+380 50 123 456',
      );
      expect(
        DisplayFormatters.formatPhoneDisplay('05012345678'),
        '050 123 45 678',
      );
      expect(
        DisplayFormatters.sanitizePaymentPurpose(
          'Оплата за абонемент Абонемент на 4 тренування, дитина Тимур',
        ),
        'Оплата за абонемент на 4 тренування, дитина Тимур',
      );
      expect(
        DisplayFormatters.sanitizePaymentPurpose(
          'Payment for subscription Subscription 8 classes',
        ),
        'Payment for subscription 8 classes',
      );
      expect(
        DisplayFormatters.sanitizePaymentPurpose(
          'Оплата за абонемент Київ Базовий',
        ),
        'Оплата за абонемент Київ Базовий',
      );
    });

    test('generates EPC069-12 SEPA GiroCode payload', () {
      final payload = DisplayFormatters.buildEpcSepaQrPayload(
        beneficiaryName: 'Andrii Forys',
        iban: 'AT89 1400 0009 1026 2955',
        bic: 'BAWAATWW',
        amountEur: 120.0,
        remittanceInfo: 'Abo Kinder Gruppe Tim',
      );
      final lines = payload.split('\n');
      expect(lines[0], 'BCD');
      expect(lines[1], '002');
      expect(lines[2], '1');
      expect(lines[3], 'SCT');
      expect(lines[4], 'BAWAATWW');
      expect(lines[5], 'Andrii Forys');
      expect(lines[6], 'AT891400000910262955');
      expect(lines[7], 'EUR120.00');
      expect(lines[10], 'Abo Kinder Gruppe Tim');
    });
  });

  group('isPaymentSubExpiringSoon', () {
    test('does not flag fresh 1-class pass as expiring soon unless expiry <= 5d', () {
      final singleLessonPass = Subscription(
        id: 'sub1',
        userId: 'u1',
        totalClasses: 1,
        remainingClasses: 1,
        isActive: true,
        expiryDate: DateTime.now().add(const Duration(days: 25)),
      );
      expect(isPaymentSubExpiringSoon(singleLessonPass), isFalse);
    });

    test('flags multi-class pass when <= 2 remaining lessons', () {
      final multiLowPass = Subscription(
        id: 'sub2',
        userId: 'u1',
        totalClasses: 8,
        remainingClasses: 2,
        isActive: true,
        expiryDate: DateTime.now().add(const Duration(days: 25)),
      );
      expect(isPaymentSubExpiringSoon(multiLowPass), isTrue);

      final multiHealthyPass = Subscription(
        id: 'sub3',
        userId: 'u1',
        totalClasses: 8,
        remainingClasses: 5,
        isActive: true,
        expiryDate: DateTime.now().add(const Duration(days: 25)),
      );
      expect(isPaymentSubExpiringSoon(multiHealthyPass), isFalse);
    });
  });
}
