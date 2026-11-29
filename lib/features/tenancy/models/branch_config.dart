import 'package:flutter/foundation.dart';

@immutable
class BranchPool {
  final String id;
  final String name; // 'Sports Pool', 'Wellenbecken', 'Спортивний басейн 25м'
  final List<String> lanes; // ['Lane 1', 'Lane 2', 'Lane 5']
  final double? lengthMeters; // 25.0, 50.0

  const BranchPool({
    required this.id,
    required this.name,
    this.lanes = const [],
    this.lengthMeters,
  });

  String getLocalizedName(String langCode) =>
      BranchConfig.localizePoolName(name, langCode);

  List<String> getLocalizedLanes(String langCode) =>
      lanes.map((l) => BranchConfig.localizeLaneName(l, langCode)).toList();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'lanes': lanes,
    'lengthMeters': lengthMeters,
  };

  factory BranchPool.fromJson(Map<String, dynamic> json) {
    return BranchPool(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      lanes: (json['lanes'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      lengthMeters: (json['lengthMeters'] as num?)?.toDouble(),
    );
  }
}

@immutable
class BranchLocation {
  final String id;
  final String name; // 'HappyLand Klosterneuburg', 'СК «Драгоманова»'
  final String address;
  final List<BranchPool> pools;

  const BranchLocation({
    required this.id,
    required this.name,
    required this.address,
    this.pools = const [],
  });

  String getLocalizedName(String langCode) =>
      BranchConfig.localizeLocationName(name, langCode);

  String getLocalizedAddress(String langCode) =>
      BranchConfig.localizeAddress(address, langCode);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'pools': pools.map((p) => p.toJson()).toList(),
  };

  factory BranchLocation.fromJson(Map<String, dynamic> json) {
    return BranchLocation(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      address: json['address'] as String? ?? '',
      pools: (json['pools'] as List<dynamic>?)
              ?.map((e) => BranchPool.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

@immutable
class BranchConfig {
  final String branchId;
  final List<BranchLocation> locations;
  final String contactPhone;
  final String contactEmail;
  final String websiteUrl;

  const BranchConfig({
    required this.branchId,
    this.locations = const [],
    this.contactPhone = '',
    this.contactEmail = '',
    this.websiteUrl = '',
  });

  /// Дефолтна конфігурація для Філії Київ (СК «Драгоманова»)
  static const BranchConfig kyivConfig = BranchConfig(
    branchId: 'kyiv',
    locations: [
      BranchLocation(
        id: 'kyiv_main',
        name: 'СК «Драгоманова»',
        address: 'м. Київ, вул. Олександра Кониського, 3/9, СК «Драгоманова»',
        pools: [
          BranchPool(
            id: 'pool_25m',
            name: 'Спортивний басейн 25м',
            lanes: [
              'Доріжка 1',
              'Доріжка 2',
              'Доріжка 3',
              'Доріжка 4',
              'Доріжка 5',
            ],
            lengthMeters: 25.0,
          ),
          BranchPool(
            id: 'pool_baby',
            name: 'Дитячий теплий басейн',
            lanes: ['Зона А', 'Зона Б'],
            lengthMeters: 10.0,
          ),
        ],
      ),
    ],
    contactPhone: '+380672032273',
    contactEmail: 'info@cityswim.ua',
    websiteUrl: 'https://cityswim.ua',
  );

  /// Дефолтна конфігурація для Філії Відень (HappyLand Klosterneuburg)
  static const BranchConfig viennaConfig = BranchConfig(
    branchId: 'vienna',
    locations: [
      BranchLocation(
        id: 'happyland',
        name: 'HappyLand Klosterneuburg',
        address: 'In der Au 2–4, 3400 Klosterneuburg, Austria',
        pools: [
          BranchPool(
            id: 'sports_pool',
            name: 'Sports Pool',
            lanes: ['Lane 1', 'Lane 2', 'Lane 3', 'Lane 4', 'Lane 5'],
            lengthMeters: 25.0,
          ),
          BranchPool(
            id: 'wellenbecken',
            name: 'Wellenbecken',
            lanes: ['Zone 1', 'Zone 2'],
            lengthMeters: 15.0,
          ),
        ],
      ),
    ],
    contactPhone: '+4367763148001',
    contactEmail: 'info@cityswim.at',
    websiteUrl: 'https://cityswim.at',
  );

  BranchConfig copyWith({
    String? branchId,
    List<BranchLocation>? locations,
    String? contactPhone,
    String? contactEmail,
    String? websiteUrl,
  }) {
    return BranchConfig(
      branchId: branchId ?? this.branchId,
      locations: locations ?? this.locations,
      contactPhone: contactPhone ?? this.contactPhone,
      contactEmail: contactEmail ?? this.contactEmail,
      websiteUrl: websiteUrl ?? this.websiteUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'branchId': branchId,
    'locations': locations.map((l) => l.toJson()).toList(),
    'contactPhone': contactPhone,
    'contactEmail': contactEmail,
    'websiteUrl': websiteUrl,
  };

  factory BranchConfig.fromJson(Map<String, dynamic> json) {
    final id = json['branchId'] as String? ?? 'kyiv';
    final fallback = id == 'vienna'
        ? viennaConfig
        : (id == 'kyiv' ? kyivConfig : null);
    final rawPhone = (json['contactPhone'] as String?)?.trim() ?? '';
    final rawEmail = (json['contactEmail'] as String?)?.trim() ?? '';
    final rawWebsite = (json['websiteUrl'] as String?)?.trim() ?? '';

    final effectivePhone = (rawPhone.isEmpty ||
            rawPhone == '+380 44 123 4567' ||
            rawPhone == '+43 1 234 5678')
        ? (fallback?.contactPhone ?? rawPhone)
        : rawPhone;
    final effectiveEmail = (rawEmail.isEmpty ||
            rawEmail == 'kyiv@cityswim.app' ||
            rawEmail == 'vienna@cityswim.app')
        ? (fallback?.contactEmail ?? rawEmail)
        : rawEmail;
    final effectiveWebsite = rawWebsite.isEmpty
        ? (fallback?.websiteUrl ?? '')
        : rawWebsite;

    return BranchConfig(
      branchId: id,
      locations: (json['locations'] as List<dynamic>?)
              ?.map((e) => BranchLocation.fromJson(e as Map<String, dynamic>))
              .toList() ??
          (fallback?.locations ?? const []),
      contactPhone: effectivePhone,
      contactEmail: effectiveEmail,
      websiteUrl: effectiveWebsite,
    );
  }

  static final Map<String, BranchConfig> _customConfigs = {};

  static void registerConfig(BranchConfig config) {
    _customConfigs[config.branchId] = config;
  }

  static void removeConfig(String branchId) {
    _customConfigs.remove(branchId);
  }

  /// Створення стандартної локації та 25м басейну для нової філії
  static BranchConfig createDefault({
    required String branchId,
    required String branchName,
    required String city,
  }) {
    final locId = 'loc_${branchId}_main';
    final poolId = 'pool_${branchId}_25m';
    return BranchConfig(
      branchId: branchId,
      locations: [
        BranchLocation(
          id: locId,
          name: '$branchName Center',
          address: city.isNotEmpty ? '$city Aquatics Center' : branchName,
          pools: [
            BranchPool(
              id: poolId,
              name: 'Спортивний басейн 25м',
              lanes: const [
                'Доріжка 1',
                'Доріжка 2',
                'Доріжка 3',
                'Доріжка 4',
              ],
              lengthMeters: 25.0,
            ),
          ],
        ),
      ],
      contactPhone: '+380672032273',
      contactEmail: 'info@cityswim.ua',
      websiteUrl: 'https://cityswim.ua',
    );
  }

  static BranchConfig forBranch(
    String branchId, [
    String? branchName,
    String? city,
  ]) {
    if (_customConfigs.containsKey(branchId)) return _customConfigs[branchId]!;
    if (branchId == 'vienna') return viennaConfig;
    if (branchId == 'kyiv') return kyivConfig;
    final created = createDefault(
      branchId: branchId,
      branchName: branchName ?? branchId,
      city: city ?? '',
    );
    _customConfigs[branchId] = created;
    return created;
  }

  static String localizeLocationName(String rawName, String langCode) {
    final code = langCode.trim().toLowerCase();
    final trimmed = rawName.trim();
    if (trimmed == 'СК «Драгоманова»' ||
        trimmed == 'CitySwim Kyiv Center') {
      switch (code) {
        case 'en':
          return 'SC Drahomanova';
        case 'de':
          return 'SK Drahomanowa';
        case 'ru':
          return 'СК «Драгоманова»';
        default:
          return 'СК «Драгоманова»';
      }
    }
    return rawName;
  }

  static String localizePoolName(String rawName, String langCode) {
    final code = langCode.trim().toLowerCase();
    final trimmed = rawName.trim();
    if (trimmed == 'Головний басейн 25м' ||
        trimmed == 'Спортивний басейн 25м') {
      switch (code) {
        case 'en':
          return 'Sports Pool 25m';
        case 'de':
          return 'Sportbecken 25m';
        case 'ru':
          return 'Спортивный бассейн 25м';
        default:
          return 'Спортивний басейн 25м';
      }
    }
    if (trimmed == 'Дитячий теплий басейн') {
      switch (code) {
        case 'en':
          return 'Warm Kids Pool';
        case 'de':
          return 'Warmes Kinderbecken';
        case 'ru':
          return 'Детский теплый бассейн';
        default:
          return 'Дитячий теплий басейн';
      }
    }
    if (trimmed == 'Sports Pool') {
      switch (code) {
        case 'uk':
          return 'Спортивний басейн (Sports Pool)';
        case 'de':
          return 'Sportbecken (Sports Pool)';
        case 'ru':
          return 'Спортивный бассейн (Sports Pool)';
        default:
          return 'Sports Pool';
      }
    }
    if (trimmed == 'Wellenbecken') {
      switch (code) {
        case 'uk':
          return 'Хвильовий басейн (Wellenbecken)';
        case 'en':
          return 'Wave Pool (Wellenbecken)';
        case 'ru':
          return 'Волновой бассейн (Wellenbecken)';
        default:
          return 'Wellenbecken';
      }
    }
    return rawName;
  }

  static String localizeLaneName(String rawLane, String langCode) {
    final code = langCode.trim().toLowerCase();
    final trimmed = rawLane.trim();

    final laneMatchUk =
        RegExp(r'^Доріжка\s+(\d+)$', caseSensitive: false).firstMatch(trimmed);
    final laneMatchEn =
        RegExp(r'^Lane\s+(\d+)$', caseSensitive: false).firstMatch(trimmed);
    final laneMatchDe =
        RegExp(r'^Bahn\s+(\d+)$', caseSensitive: false).firstMatch(trimmed);
    final laneMatchRu =
        RegExp(r'^Дорожка\s+(\d+)$', caseSensitive: false).firstMatch(trimmed);
    final numStr = laneMatchUk?.group(1) ??
        laneMatchEn?.group(1) ??
        laneMatchDe?.group(1) ??
        laneMatchRu?.group(1);

    if (numStr != null) {
      switch (code) {
        case 'en':
          return 'Lane $numStr';
        case 'de':
          return 'Bahn $numStr';
        case 'ru':
          return 'Дорожка $numStr';
        default:
          return 'Доріжка $numStr';
      }
    }

    if (trimmed == 'Зона А' || trimmed == 'Zone A') {
      switch (code) {
        case 'en':
        case 'de':
          return 'Zone A';
        default:
          return 'Зона А';
      }
    }
    if (trimmed == 'Зона Б' || trimmed == 'Zone B') {
      switch (code) {
        case 'en':
        case 'de':
          return 'Zone B';
        default:
          return 'Зона Б';
      }
    }

    final zoneMatch =
        RegExp(r'^(?:Zone|Зона)\s+(\d+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (zoneMatch != null) {
      final zNum = zoneMatch.group(1)!;
      switch (code) {
        case 'en':
        case 'de':
          return 'Zone $zNum';
        default:
          return 'Зона $zNum';
      }
    }

    return rawLane;
  }

  static String localizeAddress(String rawAddress, String langCode) {
    final code = langCode.trim().toLowerCase();
    final trimmed = rawAddress.trim();
    if (trimmed ==
            'м. Київ, вул. Олександра Кониського, 3/9, СК «Драгоманова»' ||
        trimmed == 'вул. Ділова, 10, Київ') {
      switch (code) {
        case 'en':
          return '3/9 Oleksandra Konyskoho St, SC Drahomanova, Kyiv';
        case 'de':
          return 'Oleksandra-Konyskoho-Str. 3/9, SK Drahomanowa, Kiew';
        case 'ru':
          return 'г. Киев, ул. Александра Конисского, 3/9, СК «Драгоманова»';
        default:
          return 'м. Київ, вул. Олександра Кониського, 3/9, СК «Драгоманова»';
      }
    }
    if (trimmed == 'In der Au 2–4, 3400 Klosterneuburg, Austria' ||
        trimmed == 'In der Au 1, 3400 Klosterneuburg, Österreich' ||
        trimmed == 'Klobuckygasse 25, 3400 Klosterneuburg, Wien') {
      switch (code) {
        case 'uk':
          return 'In der Au 2–4, 3400 Klosterneuburg, Австрія';
        case 'en':
          return 'In der Au 2–4, 3400 Klosterneuburg, Austria';
        case 'ru':
          return 'In der Au 2–4, 3400 Klosterneuburg, Австрия';
        default:
          return 'In der Au 2–4, 3400 Klosterneuburg, Österreich';
      }
    }
    return rawAddress;
  }

  static String translatePoolOrLane(String raw, String langCode) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return raw;
    if (trimmed.contains('•')) {
      final parts = trimmed
          .split('•')
          .map((p) => translatePoolOrLane(p.trim(), langCode))
          .toList();
      return parts.join(' • ');
    }
    final byPool = localizePoolName(trimmed, langCode);
    if (byPool != trimmed) return byPool;
    return localizeLaneName(trimmed, langCode);
  }
}
