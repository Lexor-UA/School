import 'package:flutter/material.dart';

/// Configuration model for White Label branding and SaaS customizations in AquatixLab.
/// Allows swimming schools to customize their visual identity, legal entity, and contact endpoints.
@immutable
class WhiteLabelConfig {
  final String organizationId;
  final String appName;
  final String legalEntityName;
  final String? legalEntityNameEn;
  final String? taxId;
  final String? dunsNumber;
  final String? legalAddress;
  final String? legalAddressEn;
  final String logoUrl;
  final String? splashLogoUrl;
  final int primaryColorValue;
  final int secondaryColorValue;
  final int accentColorValue;
  final String? customDomain;
  final String? websiteUrl;
  final String? supportEmail;
  final String? supportPhone;
  final String? privacyPolicyUrl;
  final String? termsOfServiceUrl;
  final Map<String, bool> featuresEnabled;

  const WhiteLabelConfig({
    required this.organizationId,
    required this.appName,
    required this.legalEntityName,
    this.legalEntityNameEn,
    this.taxId,
    this.dunsNumber,
    this.legalAddress,
    this.legalAddressEn,
    required this.logoUrl,
    this.splashLogoUrl,
    this.primaryColorValue = 0xFF00E5FF, // Aquamarine
    this.secondaryColorValue = 0xFF001F3F, // Dark Navy Ocean
    this.accentColorValue = 0xFF10B981, // Emerald Green
    this.customDomain,
    this.websiteUrl,
    this.supportEmail,
    this.supportPhone,
    this.privacyPolicyUrl,
    this.termsOfServiceUrl,
    this.featuresEnabled = const {
      'multiBranch': true,
      'qrAttendance': true,
      'parentPortal': true,
      'coachJournal': true,
      'onlinePaymentMock': true,
      'automatedNotifications': true,
    },
  });

  Color get primaryColor => Color(primaryColorValue);
  Color get secondaryColor => Color(secondaryColorValue);
  Color get accentColor => Color(accentColorValue);

  /// Localized legal entity name based on UI language code (`uk`/`ru` vs `en`/`de`).
  String localizedLegalEntityName(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    if ((code == 'en' || code == 'de') &&
        (legalEntityNameEn?.trim().isNotEmpty ?? false)) {
      return legalEntityNameEn!.trim();
    }
    if (legalEntityNameEn?.trim().isNotEmpty ?? false) {
      return '$legalEntityName (${legalEntityNameEn!.trim()})';
    }
    return legalEntityName;
  }

  /// Localized registered legal address based on UI language code.
  String localizedLegalAddress(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    if ((code == 'en' || code == 'de') &&
        (legalAddressEn?.trim().isNotEmpty ?? false)) {
      return legalAddressEn!.trim();
    }
    return legalAddress ?? '';
  }

  /// Default White Label configuration for CitySwim Swimming Academy (ТОВ «СІТІСВІМ» / CITYSWIM LLC)
  static const WhiteLabelConfig citySwimDefault = WhiteLabelConfig(
    organizationId: 'cityswim',
    appName: 'CitySwim',
    legalEntityName: 'ТОВ «СІТІСВІМ»',
    legalEntityNameEn: 'CITYSWIM LLC',
    taxId: '43273746',
    dunsNumber: '537796440',
    legalAddress: 'Україна, 03067, м. Київ, вул. Виборзька, 84',
    legalAddressEn: '84 Vyborzka St, 03067 Kyiv, Ukraine',
    logoUrl: 'assets/images/logo_light.png',
    splashLogoUrl: 'assets/images/logo_light.png',
    primaryColorValue: 0xFF00E5FF,
    secondaryColorValue: 0xFF001F3F,
    accentColorValue: 0xFF10B981,
    customDomain: 'cityswim.ua',
    websiteUrl: 'https://cityswim.ua',
    supportEmail: 'info@cityswim.ua',
    supportPhone: '+380672032273',
    privacyPolicyUrl: 'https://cityswim.ua/privacy',
    termsOfServiceUrl: 'https://cityswim.ua/terms',
  );

  WhiteLabelConfig copyWith({
    String? organizationId,
    String? appName,
    String? legalEntityName,
    String? legalEntityNameEn,
    String? taxId,
    String? dunsNumber,
    String? legalAddress,
    String? legalAddressEn,
    String? logoUrl,
    String? splashLogoUrl,
    int? primaryColorValue,
    int? secondaryColorValue,
    int? accentColorValue,
    String? customDomain,
    String? websiteUrl,
    String? supportEmail,
    String? supportPhone,
    String? privacyPolicyUrl,
    String? termsOfServiceUrl,
    Map<String, bool>? featuresEnabled,
  }) {
    return WhiteLabelConfig(
      organizationId: organizationId ?? this.organizationId,
      appName: appName ?? this.appName,
      legalEntityName: legalEntityName ?? this.legalEntityName,
      legalEntityNameEn: legalEntityNameEn ?? this.legalEntityNameEn,
      taxId: taxId ?? this.taxId,
      dunsNumber: dunsNumber ?? this.dunsNumber,
      legalAddress: legalAddress ?? this.legalAddress,
      legalAddressEn: legalAddressEn ?? this.legalAddressEn,
      logoUrl: logoUrl ?? this.logoUrl,
      splashLogoUrl: splashLogoUrl ?? this.splashLogoUrl,
      primaryColorValue: primaryColorValue ?? this.primaryColorValue,
      secondaryColorValue: secondaryColorValue ?? this.secondaryColorValue,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      customDomain: customDomain ?? this.customDomain,
      websiteUrl: websiteUrl ?? this.websiteUrl,
      supportEmail: supportEmail ?? this.supportEmail,
      supportPhone: supportPhone ?? this.supportPhone,
      privacyPolicyUrl: privacyPolicyUrl ?? this.privacyPolicyUrl,
      termsOfServiceUrl: termsOfServiceUrl ?? this.termsOfServiceUrl,
      featuresEnabled: featuresEnabled ?? this.featuresEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
    'organizationId': organizationId,
    'appName': appName,
    'legalEntityName': legalEntityName,
    'legalEntityNameEn': legalEntityNameEn,
    'taxId': taxId,
    'dunsNumber': dunsNumber,
    'legalAddress': legalAddress,
    'legalAddressEn': legalAddressEn,
    'logoUrl': logoUrl,
    'splashLogoUrl': splashLogoUrl,
    'primaryColorValue': primaryColorValue,
    'secondaryColorValue': secondaryColorValue,
    'accentColorValue': accentColorValue,
    'customDomain': customDomain,
    'websiteUrl': websiteUrl,
    'supportEmail': supportEmail,
    'supportPhone': supportPhone,
    'privacyPolicyUrl': privacyPolicyUrl,
    'termsOfServiceUrl': termsOfServiceUrl,
    'featuresEnabled': featuresEnabled,
  };

  factory WhiteLabelConfig.fromJson(Map<String, dynamic> json) {
    final orgId = json['organizationId'] as String? ?? 'cityswim';
    final isCitySwim = orgId == 'cityswim';
    final rawLegalName = (json['legalEntityName'] as String?)?.trim();
    final effectiveLegalName = (rawLegalName == null ||
            rawLegalName.isEmpty ||
            rawLegalName == 'CitySwim International Group')
        ? (isCitySwim ? citySwimDefault.legalEntityName : 'CitySwim')
        : rawLegalName;
    final rawEmail = (json['supportEmail'] as String?)?.trim();
    final effectiveEmail =
        (rawEmail == null || rawEmail.isEmpty || rawEmail == 'support@cityswim.app')
            ? (isCitySwim ? citySwimDefault.supportEmail : rawEmail)
            : rawEmail;
    final rawPhone = (json['supportPhone'] as String?)?.trim();
    final effectivePhone =
        (rawPhone == null || rawPhone.isEmpty || rawPhone == '+43 1 234 5678')
            ? (isCitySwim ? citySwimDefault.supportPhone : rawPhone)
            : rawPhone;

    return WhiteLabelConfig(
      organizationId: orgId,
      appName: json['appName'] as String? ?? 'CitySwim',
      legalEntityName: effectiveLegalName,
      legalEntityNameEn: json['legalEntityNameEn'] as String? ??
          (isCitySwim ? citySwimDefault.legalEntityNameEn : null),
      taxId: json['taxId'] as String? ??
          (isCitySwim ? citySwimDefault.taxId : null),
      dunsNumber: json['dunsNumber'] as String? ??
          (isCitySwim ? citySwimDefault.dunsNumber : null),
      legalAddress: json['legalAddress'] as String? ??
          (isCitySwim ? citySwimDefault.legalAddress : null),
      legalAddressEn: json['legalAddressEn'] as String? ??
          (isCitySwim ? citySwimDefault.legalAddressEn : null),
      logoUrl: json['logoUrl'] as String? ?? 'assets/images/logo_light.png',
      splashLogoUrl: json['splashLogoUrl'] as String?,
      primaryColorValue:
          (json['primaryColorValue'] as num?)?.toInt() ?? 0xFF00E5FF,
      secondaryColorValue:
          (json['secondaryColorValue'] as num?)?.toInt() ?? 0xFF001F3F,
      accentColorValue:
          (json['accentColorValue'] as num?)?.toInt() ?? 0xFF10B981,
      customDomain: json['customDomain'] as String? ??
          (isCitySwim ? citySwimDefault.customDomain : null),
      websiteUrl: json['websiteUrl'] as String? ??
          (isCitySwim ? citySwimDefault.websiteUrl : null),
      supportEmail: effectiveEmail,
      supportPhone: effectivePhone,
      privacyPolicyUrl: json['privacyPolicyUrl'] as String? ??
          (isCitySwim ? citySwimDefault.privacyPolicyUrl : null),
      termsOfServiceUrl: json['termsOfServiceUrl'] as String? ??
          (isCitySwim ? citySwimDefault.termsOfServiceUrl : null),
      featuresEnabled: (json['featuresEnabled'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v as bool),
          ) ??
          const {
            'multiBranch': true,
            'qrAttendance': true,
            'parentPortal': true,
            'coachJournal': true,
            'onlinePaymentMock': true,
            'automatedNotifications': true,
          },
    );
  }
}
