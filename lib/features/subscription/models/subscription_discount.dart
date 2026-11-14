import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

class SubscriptionDiscount {
  final String id;
  final String serviceName; // Назва абонемента або 'all' (будь-який абонемент)
  final String targetMember; // Ім'я члена сім'ї / дитини або 'all' (всі члени сім'ї)
  final String discountType; // 'fixedPrice' або 'percent'
  final int originalPrice;
  final int discountedPrice; // Підсумкова акційна ціна
  final int discountPercent; // Відсоток знижки
  final DateTime createdAt;

  const SubscriptionDiscount({
    required this.id,
    required this.serviceName,
    required this.targetMember,
    required this.discountType,
    required this.originalPrice,
    required this.discountedPrice,
    required this.discountPercent,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'serviceName': serviceName,
    'targetMember': targetMember,
    'discountType': discountType,
    'originalPrice': originalPrice,
    'discountedPrice': discountedPrice,
    'discountPercent': discountPercent,
    'createdAt': createdAt.toIso8601String(),
  };

  Map<String, dynamic> toMap() => toJson();

  static DateTime _parseCreatedAt(dynamic raw) {
    if (raw == null) return DateTime.now();
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is num) {
      final intVal = raw.toInt();
      // Distinguish epoch seconds vs milliseconds
      final ms = intVal.abs() < 100000000000 ? intVal * 1000 : intVal;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    if (raw is Map) {
      final secs = raw['_seconds'] ?? raw['seconds'];
      final nanos = raw['_nanoseconds'] ?? raw['nanoseconds'] ?? 0;
      if (secs is num) {
        final ms = secs.toInt() * 1000 + ((nanos is num ? nanos.toInt() : 0) ~/ 1000000);
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) return parsed;
      final asNum = num.tryParse(raw.trim());
      if (asNum != null) return _parseCreatedAt(asNum);
    }
    return DateTime.now();
  }

  factory SubscriptionDiscount.fromJson(Map<String, dynamic> json) {
    return SubscriptionDiscount(
      id: json['id']?.toString() ?? '',
      serviceName: json['serviceName']?.toString() ?? 'all',
      targetMember: json['targetMember']?.toString() ?? 'all',
      discountType: json['discountType']?.toString() ?? 'fixedPrice',
      originalPrice: (json['originalPrice'] as num?)?.toInt() ?? 0,
      discountedPrice: (json['discountedPrice'] as num?)?.toInt() ?? 0,
      discountPercent: (json['discountPercent'] as num?)?.toInt() ?? 0,
      createdAt: _parseCreatedAt(json['createdAt']),
    );
  }

  factory SubscriptionDiscount.fromMap(Map<String, dynamic> map) => SubscriptionDiscount.fromJson(map);

  /// Перевіряє, чи підходить ця знижка під конкретний абонемент та члена сім'ї
  bool matches({required String service, required String owner, String? branchId}) {
    final matchesMember = targetMember == 'all' ||
        targetMember.trim().toLowerCase() == owner.trim().toLowerCase();
    if (!matchesMember) return false;

    if (serviceName == 'all' ||
        serviceName.trim().toLowerCase() == service.trim().toLowerCase()) {
      return true;
    }

    final discountPkgs = SubscriptionPackageCatalog.allMatchesByServiceName(
      serviceName,
      branchId: branchId,
    );
    final targetPkgs = SubscriptionPackageCatalog.allMatchesByServiceName(
      service,
      branchId: branchId,
    );
    if (discountPkgs.isNotEmpty && targetPkgs.isNotEmpty) {
      final targetIds = targetPkgs.map((p) => p.id).toSet();
      if (discountPkgs.any((p) => targetIds.contains(p.id))) {
        return true;
      }
    }
    return false;
  }

  /// Обчислює фінальну вартість з урахуванням знижки (підтримує 100% знижку / 0)
  int calculatePrice(int basePrice) {
    if (basePrice <= 0) return 0;
    if (discountType == 'fixedPrice') {
      if (discountedPrice >= 0 && discountedPrice < basePrice) {
        return discountedPrice;
      }
      return basePrice;
    } else {
      if (discountPercent > 0 && discountPercent <= 100) {
        final calculated = (basePrice * (100 - discountPercent) / 100).round();
        return calculated.clamp(0, basePrice);
      }
      return basePrice;
    }
  }

  /// Знаходить найкращу знижку для абонемента серед списку знижок клієнта
  static SubscriptionDiscount? findBestDiscount(
    List<SubscriptionDiscount> discounts, {
    required String service,
    required String owner,
    required int basePrice,
  }) {
    SubscriptionDiscount? best;
    int minPrice = basePrice;

    for (final d in discounts) {
      if (d.matches(service: service, owner: owner)) {
        final price = d.calculatePrice(basePrice);
        if (price < minPrice) {
          minPrice = price;
          best = d;
        }
      }
    }
    return best;
  }
}
