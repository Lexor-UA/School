import 'package:flutter/foundation.dart';
import '../../tenancy/services/branch_invitation_service.dart';
import 'branch_payment_config.dart';
import 'payment_transaction.dart';

/// Модель електронного чека / інвойса з локальними реквізитами філії (ТЗ п. 20, 21)
@immutable
class PaymentReceipt {
  final String receiptNumber;
  final String branchId;
  final String branchName;
  final String clientName;
  final String? childName;
  final String packageName;
  final int classesCount;
  final int validityDays;
  final double amount;
  final String currency;
  final String currencySymbol;
  final String paymentGateway;
  final String paymentMethod;
  final String transactionId;
  final DateTime paidAt;
  final Map<String, String> legalDetails;
  final bool isTestMode;
  final PaymentStatus status;

  const PaymentReceipt({
    required this.receiptNumber,
    required this.branchId,
    required this.branchName,
    required this.clientName,
    this.childName,
    required this.packageName,
    required this.classesCount,
    required this.validityDays,
    required this.amount,
    required this.currency,
    required this.currencySymbol,
    required this.paymentGateway,
    required this.paymentMethod,
    required this.transactionId,
    required this.paidAt,
    required this.legalDetails,
    this.isTestMode = false,
    this.status = PaymentStatus.completed,
  });

  String get formattedAmount => '$amount $currencySymbol';

  /// Створення квитанції на основі транзакції та конфігурації філії
  factory PaymentReceipt.fromTransaction({
    required PaymentTransaction transaction,
    required BranchPaymentConfig config,
    int classesCount = 8,
    int validityDays = 30,
  }) {
    final String branchTitle;
    if (transaction.branchId == 'vienna') {
      branchTitle = 'CitySwim Vienna';
    } else if (transaction.branchId == 'kyiv') {
      branchTitle = 'CitySwim Kyiv';
    } else {
      final configuredName = (config.legalEntityDetails['branchName'] ?? '').trim();
      final registered = BranchInvitationService.getRegisteredBranch(transaction.branchId);
      if (configuredName.isNotEmpty) {
        branchTitle = configuredName;
      } else if (registered != null) {
        branchTitle = registered.name.trim().toLowerCase().startsWith('cityswim')
            ? registered.name.trim()
            : 'CitySwim ${registered.name.trim()}';
      } else {
        final raw = transaction.branchId.trim();
        final formatted = raw.isEmpty
            ? 'Branch'
            : '${raw[0].toUpperCase()}${raw.substring(1)}';
        branchTitle = 'CitySwim $formatted';
      }
    }

    final meta = transaction.metadata;
    final bool resolvedIsTestMode = meta != null && meta.containsKey('isMockPayment')
        ? (meta['isMockPayment'] == true)
        : (meta != null && meta.containsKey('isTestMode')
            ? (meta['isTestMode'] == true)
            : config.isTestMode);

    return PaymentReceipt(
      receiptNumber: transaction.receiptNumber,
      branchId: transaction.branchId,
      branchName: branchTitle,
      clientName: transaction.clientName,
      childName: transaction.childName,
      packageName: transaction.packageName,
      classesCount: classesCount,
      validityDays: validityDays,
      amount: transaction.amount,
      currency: transaction.currency,
      currencySymbol: transaction.currencySymbol,
      paymentGateway: config.gatewayName,
      paymentMethod: transaction.paymentMethod,
      transactionId: transaction.transactionId,
      paidAt: transaction.createdAt,
      legalDetails: config.legalEntityDetails,
      isTestMode: resolvedIsTestMode,
      status: transaction.status,
    );
  }

  /// Текстове представлення чека для експорту або показу (`uk`, `en`, `de`, `ru`)
  String formatPlainText({String langCode = 'uk'}) {
    final code = langCode.trim().toLowerCase();
    final dateStr = paidAt.toIso8601String().replaceAll('T', ' ').substring(0, 19);
    final companyName = legalDetails['companyName'] ?? '';
    final taxIdLabel = legalDetails['taxIdLabel'] ?? 'ID';
    final taxId = legalDetails['taxId'] ?? '';
    final address = legalDetails['address'] ?? '';
    final iban = legalDetails['iban'] ?? '';
    final bankName = legalDetails['bankName'] ?? '';

    if (code == 'en') {
      final buffer = StringBuffer();
      buffer.writeln('========================================');
      buffer.writeln('          $branchName');
      buffer.writeln('         ELECTRONIC RECEIPT');
      buffer.writeln('========================================');
      buffer.writeln('Receipt No:  $receiptNumber');
      buffer.writeln('Date/Time:   $dateStr');
      buffer.writeln('Transaction: $transactionId');
      buffer.writeln('Gateway:     $paymentGateway${isTestMode ? ' (Test Mode / Mock)' : ''}');
      buffer.writeln('----------------------------------------');
      buffer.writeln('Payer:       $clientName');
      if (childName != null && childName!.isNotEmpty) {
        buffer.writeln('Swimmer:     $childName');
      }
      buffer.writeln('Package:     $packageName');
      buffer.writeln('Classes:     $classesCount');
      buffer.writeln('Valid for:   $validityDays days');
      buffer.writeln('----------------------------------------');
      buffer.writeln('TOTAL AMOUNT: $formattedAmount');
      final statusLabel = status == PaymentStatus.pending
          ? 'PENDING BANK CONFIRMATION'
          : (isTestMode ? 'PAID SUCCESSFULLY (TEST)' : 'PAID SUCCESSFULLY');
      buffer.writeln('STATUS:      $statusLabel');
      buffer.writeln('========================================');
      buffer.writeln('Provider Legal Details:');
      if (companyName.isNotEmpty) buffer.writeln('  Company:     $companyName');
      if (taxId.isNotEmpty) buffer.writeln('  $taxIdLabel: $taxId');
      if (address.isNotEmpty) buffer.writeln('  Address:     $address');
      if (iban.isNotEmpty) buffer.writeln('  IBAN:        $iban');
      if (bankName.isNotEmpty) buffer.writeln('  Bank:        $bankName');
      buffer.writeln('========================================');
      return buffer.toString();
    }

    if (code == 'de') {
      final buffer = StringBuffer();
      buffer.writeln('========================================');
      buffer.writeln('          $branchName');
      buffer.writeln('       ELEKTRONISCHER BELEG');
      buffer.writeln('========================================');
      buffer.writeln('Beleg-Nr.:   $receiptNumber');
      buffer.writeln('Datum/Zeit:  $dateStr');
      buffer.writeln('Transaktion: $transactionId');
      buffer.writeln('Gateway:     $paymentGateway${isTestMode ? ' (Testmodus / Mock)' : ''}');
      buffer.writeln('----------------------------------------');
      buffer.writeln('Zahler:      $clientName');
      if (childName != null && childName!.isNotEmpty) {
        buffer.writeln('Schüler:     $childName');
      }
      buffer.writeln('Leistung:    $packageName');
      buffer.writeln('Einheiten:   $classesCount');
      buffer.writeln('Gültigkeit:  $validityDays Tage');
      buffer.writeln('----------------------------------------');
      buffer.writeln('GESAMTBETRAG: $formattedAmount');
      final statusLabel = status == PaymentStatus.pending
          ? 'WARTET AUF BANKBESTÄTIGUNG'
          : (isTestMode ? 'ERFOLGREICH BEZAHLT (TEST)' : 'ERFOLGREICH BEZAHLT');
      buffer.writeln('STATUS:      $statusLabel');
      buffer.writeln('========================================');
      buffer.writeln('Anbieterdaten:');
      if (companyName.isNotEmpty) buffer.writeln('  Unternehmen: $companyName');
      if (taxId.isNotEmpty) buffer.writeln('  $taxIdLabel: $taxId');
      if (address.isNotEmpty) buffer.writeln('  Adresse:     $address');
      if (iban.isNotEmpty) buffer.writeln('  IBAN:        $iban');
      if (bankName.isNotEmpty) buffer.writeln('  Bank:        $bankName');
      buffer.writeln('========================================');
      return buffer.toString();
    }

    if (code == 'ru') {
      final buffer = StringBuffer();
      buffer.writeln('========================================');
      buffer.writeln('          $branchName');
      buffer.writeln('       ЭЛЕКТРОННАЯ КВИТАНЦИЯ');
      buffer.writeln('========================================');
      buffer.writeln('Квитанция №: $receiptNumber');
      buffer.writeln('Дата/Время:  $dateStr');
      buffer.writeln('Транзакция:  $transactionId');
      buffer.writeln('Шлюз:        $paymentGateway${isTestMode ? ' (Тестовый режим / Mock)' : ''}');
      buffer.writeln('----------------------------------------');
      buffer.writeln('Плательщик:  $clientName');
      if (childName != null && childName!.isNotEmpty) {
        buffer.writeln('Ученик:      $childName');
      }
      buffer.writeln('Услуга:      $packageName');
      buffer.writeln('Занятий:     $classesCount');
      buffer.writeln('Действует:   $validityDays дней');
      buffer.writeln('----------------------------------------');
      buffer.writeln('СУММА К ОПЛАТЕ: $formattedAmount');
      final statusLabel = status == PaymentStatus.pending
          ? 'ОЖИДАЕТ ПОДТВЕРЖДЕНИЯ БАНКА'
          : (isTestMode ? 'ОПЛАЧЕНО УСПЕШНО (ТЕСТ)' : 'ОПЛАЧЕНО УСПЕШНО');
      buffer.writeln('СТАТУС:      $statusLabel');
      buffer.writeln('========================================');
      buffer.writeln('Реквизиты поставщика услуг:');
      if (companyName.isNotEmpty) buffer.writeln('  Организация: $companyName');
      if (taxId.isNotEmpty) buffer.writeln('  $taxIdLabel: $taxId');
      if (address.isNotEmpty) buffer.writeln('  Адрес:       $address');
      if (iban.isNotEmpty) buffer.writeln('  IBAN:        $iban');
      if (bankName.isNotEmpty) buffer.writeln('  Банк:        $bankName');
      buffer.writeln('========================================');
      return buffer.toString();
    }

    final buffer = StringBuffer();
    buffer.writeln('========================================');
    buffer.writeln('          $branchName');
    buffer.writeln('    ЕЛЕКТРОННА КВИТАНЦІЯ / BELEG');
    buffer.writeln('========================================');
    buffer.writeln('Квитанція №: $receiptNumber');
    buffer.writeln('Дата/Час:    $dateStr');
    buffer.writeln('Транзакція:  $transactionId');
    buffer.writeln(
      'Шлюз:        $paymentGateway${isTestMode ? ' (Тестовий режим / Mock)' : ''}',
    );
    buffer.writeln('----------------------------------------');
    buffer.writeln('Платник:     $clientName');
    if (childName != null && childName!.isNotEmpty) {
      buffer.writeln('Учень:       $childName');
    }
    buffer.writeln('Послуга:     $packageName');
    buffer.writeln('К-сть занять: $classesCount');
    buffer.writeln('Діє:         $validityDays днів');
    buffer.writeln('----------------------------------------');
    buffer.writeln('СУМА ДО СПЛАТИ: $formattedAmount');
    final statusLabel = status == PaymentStatus.pending
        ? 'ОЧІКУЄ ПІДТВЕРДЖЕННЯ БАНКУ'
        : (isTestMode ? 'ОПЛАЧЕНО УСПІШНО (ТЕСТ)' : 'ОПЛАЧЕНО УСПІШНО');
    buffer.writeln('СТАТУС:      $statusLabel');
    buffer.writeln('========================================');
    buffer.writeln('Реквізити надавача послуг:');
    final fallbackTaxLabel = legalDetails['taxIdLabel'] ?? 'Код';
    if (companyName.isNotEmpty) buffer.writeln('  Організація: $companyName');
    if (taxId.isNotEmpty) buffer.writeln('  $fallbackTaxLabel: $taxId');
    if (address.isNotEmpty) buffer.writeln('  Адреса:      $address');
    if (iban.isNotEmpty) buffer.writeln('  IBAN:        $iban');
    if (bankName.isNotEmpty) buffer.writeln('  Банк:        $bankName');
    buffer.writeln('========================================');
    return buffer.toString();
  }
}
