import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

part 'subscription.freezed.dart';
part 'subscription.g.dart';

@freezed
abstract class Subscription with _$Subscription {
  const factory Subscription({
    required String id,
    required String userId,
    required int totalClasses,
    required int remainingClasses,
    required bool isActive,
    String? serviceName,
    DateTime? expiryDate,
    String? ownerName,
    @Default('cityswim') String organizationId,
    @Default('kyiv') String branchId,
    @Default('UAH') String currency,
    @Default('₴') String currencySymbol,
    @Default(false) bool pendingApproval,
    String? paymentDocId,
    DateTime? frozenUntil,
    DateTime? freezeStartDate,
    String? freezeReason,
  }) = _Subscription;

  factory Subscription.fromJson(Map<String, dynamic> json) =>
      _$SubscriptionFromJson(_normalizeJson(json));

  static Map<String, dynamic> _normalizeJson(Map<String, dynamic> json) {
    final normalized = Map<String, dynamic>.from(json);
    for (final key in ['expiryDate', 'frozenUntil', 'freezeStartDate']) {
      if (normalized[key] is Timestamp) {
        normalized[key] = (normalized[key] as Timestamp)
            .toDate()
            .toIso8601String();
      }
    }
    return normalized;
  }
}

extension SubscriptionAudienceX on Subscription {
  SubscriptionPackage? get matchedCatalogPackage =>
      SubscriptionPackageCatalog.matchByServiceName(
        serviceName,
        branchId: branchId,
      );

  bool get isSplitSubscription {
    final pkg = matchedCatalogPackage;
    if (pkg != null && pkg.isSplit) return true;
    final s = (serviceName ?? '').toLowerCase();
    return s.contains('спліт') ||
        s.contains('сплит') ||
        s.contains('split') ||
        s.contains('сім');
  }

  bool get isAdultOnlySubscription {
    if (isSplitSubscription) return false;
    final pkg = matchedCatalogPackage;
    if (pkg != null && pkg.isAdult != null) return pkg.isAdult == true;
    final s = (serviceName ?? '').toLowerCase();
    return s.contains('доросл') ||
        s.contains('взросл') ||
        s.contains('adult') ||
        s.contains('erwachsen') ||
        s.contains('аква') ||
        s.contains('aqua');
  }

  bool get isAdultSubscription => isAdultOnlySubscription;

  bool get isChildOnlySubscription {
    if (isSplitSubscription) return false;
    final pkg = matchedCatalogPackage;
    if (pkg != null && pkg.isAdult != null) return pkg.isAdult == false;
    final s = (serviceName ?? '').toLowerCase();
    return s.contains('діт') ||
        s.contains('дит') ||
        s.contains('детск') ||
        s.contains('junior') ||
        s.contains('kids') ||
        s.contains('child') ||
        s.contains('kinder') ||
        s.contains('jugend') ||
        s.contains('підлітк') ||
        s.contains('юніор') ||
        ageRange != null;
  }

  bool get isChildSubscription {
    if (isSplitSubscription) return false;
    return isChildOnlySubscription;
  }

  bool get isUniversalSubscription =>
      !isSplitSubscription &&
      !isAdultOnlySubscription &&
      !isChildOnlySubscription;

  bool get isIndividualSubscription {
    if (isSplitSubscription) return false;
    final pkg = matchedCatalogPackage;
    if (pkg != null) return pkg.isIndividual;
    final s = (serviceName ?? '').toLowerCase();
    return s.contains('індивідуал') ||
        s.contains('индивидуал') ||
        s.contains('персон') ||
        s.contains('individual') ||
        s.contains('einzelunterricht');
  }

  bool get isGroupSubscription =>
      !isIndividualSubscription && !isSplitSubscription;

  (int, int)? get ageRange {
    final s = serviceName ?? '';
    final match = RegExp(
      r'(\d+)(?:\s*[-–]\s*\d+)*\s*[-–]\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(s);
    if (match != null) {
      final min = int.tryParse(match.group(1)!);
      final max = int.tryParse(match.group(2)!);
      if (min != null && max != null && min >= 1 && max >= min && max <= 99) {
        return (min, max);
      }
    }
    return null;
  }

  bool isAgeCompatible(int? age) {
    if (age == null) return true;
    final range = ageRange;
    // До 5 років включно — персональні дитячі абонементи, універсальні пакети (Відень)
    // або абонементи з явно вказаним молодшим віком (напр. 3-4р, 5-8р)
    if (age <= 5) {
      if (range != null &&
          range.$1 <= 5 &&
          !isSplitSubscription &&
          !isAdultOnlySubscription) {
        return age >= range.$1 && age <= range.$2;
      }
      if (isUniversalSubscription) return true;
      return isIndividualSubscription && !isAdultOnlySubscription;
    }
    // З 16 років — дорослий, заборонено використовувати дитячий абонемент
    if (age >= 16 && isChildOnlySubscription) {
      return false;
    }
    if (age < 16 && isAdultOnlySubscription) {
      return false;
    }
    // Від 6 років — індивідуальні, групові або спліт відповідно до вікових груп
    if (range == null) return true;
    return age >= range.$1 && age <= range.$2;
  }

  /// Whether the pass is currently paused (frozen) as of [reference].
  bool isCurrentlyFrozen([DateTime? reference]) {
    final until = frozenUntil;
    if (until == null) return false;
    final check = reference ?? DateTime.now();
    if (!until.isAfter(check)) return false;
    final start = freezeStartDate;
    if (start != null) {
      final startDay = DateTime(start.year, start.month, start.day);
      if (check.isBefore(startDay)) return false;
    }
    return true;
  }
}
