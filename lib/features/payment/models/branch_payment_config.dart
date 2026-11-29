import 'package:flutter/foundation.dart';

/// Конфігурація платіжного шлюзу та реквізитів для конкретної філії / країни.
/// Забезпечує незалежні налаштування для України (UAH, LiqPay + IBAN) та Австрії (EUR, SEPA IBAN / Stripe).
@immutable
class BranchPaymentConfig {
  final String branchId;
  final String organizationId;
  final String provider; // 'liqpay', 'stripe', 'bank_transfer'
  final String gatewayName; // 'LiqPay', 'Stripe', 'BankTransfer'
  final String currency; // 'UAH', 'EUR'
  final String currencySymbol; // '₴', '€'
  final List<String> supportedMethods;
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

  /// Конфігурація для CitySwim Київ (🇺🇦 LiqPay + IBAN ПриватБанк, UAH ₴, Europe/Kyiv)
  static const BranchPaymentConfig kyiv = BranchPaymentConfig(
    branchId: 'kyiv',
    organizationId: 'cityswim',
    provider: 'liqpay',
    gatewayName: 'LiqPay',
    currency: 'UAH',
    currencySymbol: '₴',
    supportedMethods: ['apple_pay', 'google_pay', 'card', 'privat24', 'bank_transfer'],
    isTestMode: true,
    legalEntityDetails: {
      'companyName': 'ТОВ «СІТІСВІМ»',
      'companyNameEn': 'CITYSWIM LLC',
      'taxIdLabel': 'ЄДРПОУ',
      'taxId': '43273746',
      'duns': '537796440',
      'legalAddress': 'Україна, 03067, м. Київ, вул. Виборзька, 84',
      'address': 'м. Київ, вул. Олександра Кониського, 3/9, СК «Драгоманова»',
      'iban': 'UA903052990000026002015019742',
      'bankName': 'АТ КБ «ПРИВАТБАНК»',
      'contactPhone': '+380672032273',
      'contactEmail': 'info@cityswim.ua',
      'websiteUrl': 'https://cityswim.ua',
      'timezone': 'Europe/Kyiv',
      'country': 'Україна',
    },
  );

  /// Конфігурація для CitySwim Відень (🇦🇹 SEPA IBAN / Stripe, EUR €, Europe/Vienna)
  static const BranchPaymentConfig vienna = BranchPaymentConfig(
    branchId: 'vienna',
    organizationId: 'cityswim',
    provider: 'stripe',
    gatewayName: 'Stripe',
    currency: 'EUR',
    currencySymbol: '€',
    supportedMethods: ['apple_pay', 'google_pay', 'card', 'sepa', 'eps', 'bank_transfer'],
    isTestMode: true,
    legalEntityDetails: {
      'companyName': 'Andrii Forys',
      'taxIdLabel': '',
      'taxId': '',
      'address': 'HappyLand Klosterneuburg (In der Au 2–4, 3400 Klosterneuburg, Austria)',
      'iban': 'AT891400000910262955',
      'bankName': 'BAWAG P.S.K., Austria',
      'contactPhone': '+4367763148001',
      'contactEmail': 'info@cityswim.at',
      'websiteUrl': 'https://cityswim.at',
      'timezone': 'Europe/Vienna',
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
    if (normalizedId.isEmpty ||
        normalizedId == 'kyiv' ||
        normalizedId == 'vienna') {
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

  factory BranchPaymentConfig.fromMap(
    Map<String, dynamic> map, {
    required String defaultBranchId,
  }) {
    final base = BranchPaymentConfig.forBranch(defaultBranchId);
    final rawDetails = map['legalEntityDetails'] as Map<String, dynamic>?;
    final Map<String, String> details = <String, String>{
      ...base.legalEntityDetails,
      if (rawDetails != null)
        ...rawDetails.map((k, v) => MapEntry(k, v.toString())),
    };

    if (defaultBranchId == 'kyiv') {
      if (details['companyName'] == 'ТОВ "СітіСвім Україна"' ||
          (details['companyName'] ?? '').trim().isEmpty) {
        details['companyName'] = kyiv.legalEntityDetails['companyName']!;
      }
      if (details['taxId'] == '43892104' ||
          (details['taxId'] ?? '').trim().isEmpty) {
        details['taxId'] = kyiv.legalEntityDetails['taxId']!;
      }
      if (details['iban'] == 'UA82305299000002600123456789' ||
          (details['iban'] ?? '').trim().isEmpty) {
        details['iban'] = kyiv.legalEntityDetails['iban']!;
      }
      if (details['bankName'] == 'АТ КБ "Монобанк"' ||
          details['bankName'] == 'АТ КБ "ПриватБанк"' ||
          (details['bankName'] ?? '').trim().isEmpty) {
        details['bankName'] = kyiv.legalEntityDetails['bankName']!;
      }
      if (details['address'] == 'м. Київ, вул. Васляєва CitySwim' ||
          details['address'] == 'м. Київ, вул. Ділова, 10, Басейн CitySwim' ||
          (details['address'] ?? '').trim().isEmpty) {
        details['address'] = kyiv.legalEntityDetails['address']!;
      }
    }

    if (defaultBranchId == 'vienna') {
      if (details['companyName'] == 'CitySwim Vienna GmbH' ||
          (details['companyName'] ?? '').isEmpty) {
        details['companyName'] = 'Andrii Forys';
      }
      if (details['iban'] == 'AT893700000001234567' ||
          (details['iban'] ?? '').isEmpty) {
        details['iban'] = 'AT891400000910262955';
      }
      if (details['taxId'] == 'ATU78945612') {
        details['taxId'] = '';
      }
      if (details['bankName'] ==
              'Erste Bank der oesterreichischen Sparkassen AG' ||
          (details['bankName'] ?? '').trim().isEmpty) {
        details['bankName'] = 'BAWAG P.S.K., Austria';
      }
      if ((details['address'] ?? '').contains('In der Au 1') ||
          (details['address'] ?? '').contains('Klobuckygasse 25') ||
          (details['address'] ?? '').trim().isEmpty) {
        details['address'] = vienna.legalEntityDetails['address']!;
      }
    }

    return BranchPaymentConfig(
      branchId: map['branchId'] as String? ?? base.branchId,
      organizationId: map['organizationId'] as String? ?? base.organizationId,
      provider: map['provider'] as String? ?? base.provider,
      gatewayName: map['gatewayName'] as String? ?? base.gatewayName,
      currency: map['currency'] as String? ?? base.currency,
      currencySymbol: map['currencySymbol'] as String? ?? base.currencySymbol,
      supportedMethods: (map['supportedMethods'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          base.supportedMethods,
      isTestMode: map['isTestMode'] as bool? ?? base.isTestMode,
      legalEntityDetails: details,
    );
  }
}
