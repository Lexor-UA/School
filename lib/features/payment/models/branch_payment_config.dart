import 'package:flutter/foundation.dart';

/// Конфігурація платіжного шлюзу для конкретної філії (ТЗ п. 20, 21, 22)
/// Архітектура забезпечує розділення провайдерів (LiqPay для Києва, Stripe для Відня)
/// у безпечному тестовому режимі без підключення живих платіжних API.
@immutable
class BranchPaymentConfig {
  final String branchId;
  final String organizationId;
  final String provider; // 'liqpay', 'stripe'
  final String gatewayName; // 'LiqPay', 'Stripe'
  final String currency; // 'UAH', 'EUR'
  final String currencySymbol; // '₴', '€'
  final List<String> supportedMethods; // ['card', 'apple_pay', 'google_pay', 'sepa']
  final bool isTestMode;
  final Map<String, String> legalEntityDetails;

  const BranchPaymentConfig({
    required this.branchId,
    this.organizationId = 'cityswim',
    required this.provider,
    required this.gatewayName,
    required this.currency,
    required this.currencySymbol,
    required this.supportedMethods,
    this.isTestMode = true,
    required this.legalEntityDetails,
  });

  /// Конфігурація шлюзу для CitySwim Kyiv (🇺🇦 LiqPay, UAH ₴)
  static const BranchPaymentConfig kyiv = BranchPaymentConfig(
    branchId: 'kyiv',
    organizationId: 'cityswim',
    provider: 'liqpay',
    gatewayName: 'LiqPay',
    currency: 'UAH',
    currencySymbol: '₴',
    supportedMethods: ['apple_pay', 'google_pay', 'card', 'privat24'],
    isTestMode: true,
    legalEntityDetails: {
      'companyName': 'ТОВ "СітіСвім Україна"',
      'taxIdLabel': 'ЄДРПОУ',
      'taxId': '43892104',
      'address': 'м. Київ, вул. Ділова, 10, Басейн CitySwim',
      'iban': 'UA82305299000002600123456789',
      'bankName': 'АТ КБ "ПриватБанк"',
      'country': 'Україна',
    },
  );

  /// Конфігурація шлюзу для CitySwim Vienna (🇦🇹 Stripe / IBAN, EUR €)
  static const BranchPaymentConfig vienna = BranchPaymentConfig(
    branchId: 'vienna',
    organizationId: 'cityswim',
    provider: 'stripe',
    gatewayName: 'Stripe',
    currency: 'EUR',
    currencySymbol: '€',
    supportedMethods: ['apple_pay', 'google_pay', 'card', 'sepa', 'eps'],
    isTestMode: true,
    legalEntityDetails: {
      'companyName': 'Andrii Forys',
      'taxIdLabel': '',
      'taxId': '',
      'address': 'HappyLand Klosterneuburg (In der Au 1, 3400 Klosterneuburg)',
      'iban': 'AT891400000910262955',
      'bankName': '',
      'country': 'Österreich',
    },
  );

  /// Динамічний реєстр платіжних конфігурацій для 3-ї+ філій мережі (SaaS)
  static final Map<String, BranchPaymentConfig> _customConfigs = {};

  static String defaultTaxIdLabelForCountry(String countryCode) {
    switch (countryCode.trim().toUpperCase()) {
      case 'UA':
        return 'ЄДРПОУ';
      case 'AT':
      case 'DE':
        return 'UID-Nummer';
      case 'PL':
        return 'NIP';
      case 'GB':
        return 'VAT Number';
      case 'US':
        return 'EIN';
      default:
        return 'Tax ID';
    }
  }

  /// Реєструє дефолтну банківську конфігурацію для кастомної 3-ї+ філії.
  /// За замовчуванням для всіх не-київських філій активується IBAN (BankTransfer) з підтвердженням адміном.
  static void registerBranchConfig({
    required String branchId,
    String organizationId = 'cityswim',
    required String branchName,
    required String city,
    required String country,
    required String currency,
    required String currencySymbol,
    String? provider,
    Map<String, String>? legalEntityDetails,
  }) {
    final normalizedId = branchId.trim().toLowerCase();
    if (normalizedId.isEmpty || normalizedId == 'kyiv' || normalizedId == 'vienna') {
      return;
    }

    final rawProvider = (provider ?? '').trim().toLowerCase();
    final effectiveProvider = (rawProvider.isEmpty || rawProvider == 'liqpay')
        ? 'bank_transfer'
        : rawProvider;
    final effectiveGatewayName = effectiveProvider == 'stripe'
        ? 'Stripe'
        : 'BankTransfer';
    final displayTitle = branchName.trim().toLowerCase().startsWith('cityswim')
        ? branchName.trim()
        : 'CitySwim ${branchName.trim()}';

    final existing = _customConfigs[normalizedId];
    final mergedDetails = <String, String>{
      ...?existing?.legalEntityDetails,
      ...?legalEntityDetails,
    };

    _customConfigs[normalizedId] = BranchPaymentConfig(
      branchId: normalizedId,
      organizationId: organizationId,
      provider: effectiveProvider,
      gatewayName: effectiveGatewayName,
      currency: currency.trim().toUpperCase(),
      currencySymbol: currencySymbol.trim(),
      supportedMethods: const ['bank_transfer', 'sepa', 'card'],
      isTestMode: true,
      legalEntityDetails: {
        'companyName': (mergedDetails['companyName'] ?? '').trim().isNotEmpty
            ? mergedDetails['companyName']!
            : displayTitle,
        'branchName': displayTitle,
        'taxIdLabel': (mergedDetails['taxIdLabel'] ?? '').trim().isNotEmpty
            ? mergedDetails['taxIdLabel']!
            : defaultTaxIdLabelForCountry(country),
        'taxId': mergedDetails['taxId'] ?? '',
        'address': (mergedDetails['address'] ?? '').trim().isNotEmpty
            ? mergedDetails['address']!
            : city.trim(),
        'iban': mergedDetails['iban'] ?? '',
        'bankName': mergedDetails['bankName'] ?? '',
        'country': country.trim().toUpperCase(),
      },
    );
  }

  /// Видаляє кастомну конфігурацію при видаленні філії
  static void removeBranchConfig(String branchId) {
    final normalizedId = branchId.trim().toLowerCase();
    if (normalizedId != 'kyiv' && normalizedId != 'vienna') {
      _customConfigs.remove(normalizedId);
    }
  }

  /// Отримати конфігурацію для відповідної філії
  static BranchPaymentConfig forBranch(String branchId) {
    final normalizedId = branchId.trim().toLowerCase();
    if (normalizedId == 'vienna') {
      return vienna;
    }
    if (normalizedId == 'kyiv') {
      return kyiv;
    }
    final custom = _customConfigs[normalizedId];
    if (custom != null) {
      return custom;
    }
    return kyiv;
  }

  Map<String, dynamic> toMap() => {
    'branchId': branchId,
    'organizationId': organizationId,
    'provider': provider,
    'gatewayName': gatewayName,
    'currency': currency,
    'currencySymbol': currencySymbol,
    'supportedMethods': supportedMethods,
    'isTestMode': isTestMode,
    'legalEntityDetails': legalEntityDetails,
  };

  BranchPaymentConfig copyWith({
    String? branchId,
    String? organizationId,
    String? provider,
    String? gatewayName,
    String? currency,
    String? currencySymbol,
    List<String>? supportedMethods,
    bool? isTestMode,
    Map<String, String>? legalEntityDetails,
  }) {
    return BranchPaymentConfig(
      branchId: branchId ?? this.branchId,
      organizationId: organizationId ?? this.organizationId,
      provider: provider ?? this.provider,
      gatewayName: gatewayName ?? this.gatewayName,
      currency: currency ?? this.currency,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      supportedMethods: supportedMethods ?? this.supportedMethods,
      isTestMode: isTestMode ?? this.isTestMode,
      legalEntityDetails: legalEntityDetails ?? this.legalEntityDetails,
    );
  }

  factory BranchPaymentConfig.fromMap(Map<String, dynamic> map, {required String defaultBranchId}) {
    final base = BranchPaymentConfig.forBranch(defaultBranchId);
    final rawDetails = map['legalEntityDetails'] as Map<String, dynamic>?;
    final Map<String, String> details = rawDetails != null
        ? rawDetails.map((k, v) => MapEntry(k, v.toString()))
        : Map<String, String>.from(base.legalEntityDetails);

    if (defaultBranchId == 'vienna') {
      if (details['companyName'] == 'CitySwim Vienna GmbH' || (details['companyName'] ?? '').isEmpty) {
        details['companyName'] = 'Andrii Forys';
      }
      if (details['iban'] == 'AT893700000001234567' || (details['iban'] ?? '').isEmpty) {
        details['iban'] = 'AT891400000910262955';
      }
      if (details['taxId'] == 'ATU78945612') {
        details['taxId'] = '';
      }
      if (details['bankName'] == 'Erste Bank der oesterreichischen Sparkassen AG') {
        details['bankName'] = '';
      }
    }

    return BranchPaymentConfig(
      branchId: map['branchId'] as String? ?? base.branchId,
      organizationId: map['organizationId'] as String? ?? base.organizationId,
      provider: map['provider'] as String? ?? base.provider,
      gatewayName: map['gatewayName'] as String? ?? base.gatewayName,
      currency: map['currency'] as String? ?? base.currency,
      currencySymbol: map['currencySymbol'] as String? ?? base.currencySymbol,
      supportedMethods: (map['supportedMethods'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? base.supportedMethods,
      isTestMode: map['isTestMode'] as bool? ?? base.isTestMode,
      legalEntityDetails: details,
    );
  }
}
