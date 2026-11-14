import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../tenancy/controllers/tenancy_controller.dart';
import '../../tenancy/models/branch.dart';
import '../../payment/models/payment_transaction.dart';
import '../../schedule/models/group_class.dart';
import '../../subscription/models/subscription.dart';
import '../../admin/controllers/admin_dashboard_controller.dart';
import '../services/owner_payroll_calculator.dart';

/// Точка реального часового кошика для графіка динаміки виручки філії
class AnalyticsChartBucket {
  final String label;
  final double bucketRevenue;
  final double cumulativeRevenue;

  const AnalyticsChartBucket({
    required this.label,
    required this.bucketRevenue,
    required this.cumulativeRevenue,
  });
}

/// Фінансові та операційні показники для конкретної філії
class BranchFinancialSummary {
  final String branchId;
  final String branchName;
  final String flagEmoji;
  final String currencySymbol;
  final String currencyCode;
  final double totalRevenue;
  final double expenses;
  final double netProfit;
  final double childRevenue;
  final double adultRevenue;
  final double revenueGrowth; // у відсотках порівняно з попереднім аналогічним періодом
  final int clientCount;
  final int coachCount;
  final int occupancyPercent;
  final double ltv;
  final double averageCheck;
  final int newSubscriptions;
  final double churnPercent;
  final int groupSharePercent;
  final int individualSharePercent;
  final int singleVisitSharePercent;
  final int groupTxCount;
  final int individualTxCount;
  final int singleVisitTxCount;
  final List<AnalyticsChartBucket> chartBuckets;

  const BranchFinancialSummary({
    required this.branchId,
    required this.branchName,
    required this.flagEmoji,
    required this.currencySymbol,
    required this.currencyCode,
    required this.totalRevenue,
    required this.expenses,
    required this.netProfit,
    required this.childRevenue,
    required this.adultRevenue,
    required this.revenueGrowth,
    required this.clientCount,
    required this.coachCount,
    required this.occupancyPercent,
    required this.ltv,
    required this.averageCheck,
    required this.newSubscriptions,
    required this.churnPercent,
    this.groupSharePercent = 0,
    this.individualSharePercent = 0,
    this.singleVisitSharePercent = 0,
    this.groupTxCount = 0,
    this.individualTxCount = 0,
    this.singleVisitTxCount = 0,
    this.chartBuckets = const [],
  });

  static final RegExp _thousandsRegex = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');

  /// Форматування суми з символом валюти (наприклад: "124 500 ₴", "€ 14 850", "4 200 zł")
  String formatRevenue() => formatMoney(totalRevenue);
  String formatExpenses() => formatMoney(expenses);
  String formatNetProfit() => formatMoney(netProfit);
  String formatLtv() => formatMoney(ltv);

  String formatMoney(double amount) {
    final formattedNum = amount
        .toStringAsFixed(0)
        .replaceAllMapped(_thousandsRegex, (Match m) => '${m[1]} ');
    if (currencySymbol == '€') {
      return '€ $formattedNum';
    }
    return '$formattedNum $currencySymbol';
  }
}

/// Стан аналітики для Власника з підтримкою ізоляції 2..N філій та мультивалютності (ТЗ п. 8, 26)
class OwnerAnalyticsState {
  final BranchFinancialSummary kyiv;
  final BranchFinancialSummary vienna;
  final Map<String, BranchFinancialSummary> summariesByBranch;
  final String? activeBranchId;
  final bool isAllLocations;
  final String selectedTimeframe; // 'day', 'week', 'month', 'quarter', 'year'
  final List<PaymentTransaction> recentTransactions;

  OwnerAnalyticsState({
    required this.kyiv,
    required this.vienna,
    required this.activeBranchId,
    required this.isAllLocations,
    required this.recentTransactions,
    this.selectedTimeframe = 'month',
    Map<String, BranchFinancialSummary>? summariesByBranch,
  }) : summariesByBranch = Map.unmodifiable(
          summariesByBranch ?? <String, BranchFinancialSummary>{
            'kyiv': kyiv,
            'vienna': vienna,
          },
        );

  /// Список підсумків по всіх зареєстрованих філіях мережі (2, 3 і більше локацій)
  List<BranchFinancialSummary> get branchSummaries => summariesByBranch.values.toList(growable: false);

  /// Отримати фінансовий підсумок для конкретної філії за її ID
  BranchFinancialSummary? summaryForBranch(String branchId) =>
      summariesByBranch[branchId.trim().toLowerCase()];

  /// Чи активний Відень
  bool get isViennaSelected => !isAllLocations && activeBranchId == 'vienna';

  /// Чи активний Київ
  bool get isKyivSelected => !isAllLocations && (activeBranchId == 'kyiv' || activeBranchId == null);

  /// Метрики обраної філії (для одноголокаційного режиму з підтримкою 3+ філій)
  BranchFinancialSummary get currentBranchSummary {
    if (!isAllLocations && activeBranchId != null) {
      final match = summariesByBranch[activeBranchId!.trim().toLowerCase()];
      if (match != null) return match;
    }
    if (isViennaSelected) return vienna;
    return kyiv;
  }

  /// Загальна кількість клієнтів по всіх локаціях мережі (сумування дозволено згідно з ТЗ п. 8)
  int get totalClients => summariesByBranch.values.fold(0, (acc, s) => acc + s.clientCount);

  /// Загальна кількість тренерів по всіх локаціях мережі
  int get totalCoaches => summariesByBranch.values.fold(0, (acc, s) => acc + s.coachCount);

  /// Середня заповнюваність басейнів по всіх локаціях
  int get averageOccupancy {
    if (summariesByBranch.isEmpty) return 0;
    final sum = summariesByBranch.values.fold(0, (acc, s) => acc + s.occupancyPercent);
    return (sum / summariesByBranch.length).round();
  }

  /// Середній ріст виручки по мережі (у %, без додавання різних валют)
  double get averageRevenueGrowth {
    final activeBranches = summariesByBranch.values
        .where((s) => s.totalRevenue > 0 || s.revenueGrowth != 0)
        .toList();
    if (activeBranches.isEmpty) return 0.0;
    final avg = activeBranches.fold(0.0, (acc, s) => acc + s.revenueGrowth) / activeBranches.length;
    return double.parse(avg.toStringAsFixed(1));
  }

  /// Загальна кількість нових абонементів
  int get totalNewSubscriptions => summariesByBranch.values.fold(0, (acc, s) => acc + s.newSubscriptions);

  /// Розподіл типів занять (Групові / Індивідуальні / Разові) для поточного режиму перегляду
  ({int groupPercent, int individualPercent, int singleVisitPercent}) get revenueCategoryShares {
    if (!isAllLocations) {
      final current = currentBranchSummary;
      return (
        groupPercent: current.groupSharePercent,
        individualPercent: current.individualSharePercent,
        singleVisitPercent: current.singleVisitSharePercent,
      );
    }
    // У мультивалютному режимі «Всі локації» зважуємо за кількістю транзакцій (щоб не змішувати ₴, € та zł)
    final totalGroup = summariesByBranch.values.fold(0, (acc, s) => acc + s.groupTxCount);
    final totalIndiv = summariesByBranch.values.fold(0, (acc, s) => acc + s.individualTxCount);
    final totalSingle = summariesByBranch.values.fold(0, (acc, s) => acc + s.singleVisitTxCount);
    final totalTx = totalGroup + totalIndiv + totalSingle;
    if (totalTx <= 0) {
      return (groupPercent: 0, individualPercent: 0, singleVisitPercent: 0);
    }
    return OwnerAnalyticsNotifier.normalizeThreeShares(
      totalGroup.toDouble(),
      totalIndiv.toDouble(),
      totalSingle.toDouble(),
    );
  }

  OwnerAnalyticsState copyWith({
    BranchFinancialSummary? kyiv,
    BranchFinancialSummary? vienna,
    Map<String, BranchFinancialSummary>? summariesByBranch,
    String? activeBranchId,
    bool? isAllLocations,
    String? selectedTimeframe,
    List<PaymentTransaction>? recentTransactions,
  }) {
    final nextKyiv = kyiv ?? this.kyiv;
    final nextVienna = vienna ?? this.vienna;
    final nextMap = Map<String, BranchFinancialSummary>.from(
      summariesByBranch ?? this.summariesByBranch,
    );
    if (kyiv != null) nextMap['kyiv'] = kyiv;
    if (vienna != null) nextMap['vienna'] = vienna;

    return OwnerAnalyticsState(
      kyiv: nextKyiv,
      vienna: nextVienna,
      summariesByBranch: nextMap,
      activeBranchId: activeBranchId ?? this.activeBranchId,
      isAllLocations: isAllLocations ?? this.isAllLocations,
      selectedTimeframe: selectedTimeframe ?? this.selectedTimeframe,
      recentTransactions: recentTransactions ?? this.recentTransactions,
    );
  }
}

/// Запис про фактичну виплату персоналу з колекції `payouts`
class PayoutRecord {
  final String id;
  final String staffId;
  final String staffName;
  final String branchId;
  final String currency;
  final double amount;
  final String period;
  final String periodKey;
  final bool hasExplicitPeriodKey;
  final DateTime createdAt;

  PayoutRecord({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.branchId,
    required this.currency,
    required this.amount,
    required this.period,
    required this.createdAt,
    String? periodKey,
    bool? hasExplicitPeriodKey,
  })  : hasExplicitPeriodKey = hasExplicitPeriodKey ??
            (periodKey != null && periodKey.trim().isNotEmpty),
        periodKey = (periodKey != null && periodKey.trim().isNotEmpty)
            ? periodKey.trim()
            : '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}';

  factory PayoutRecord.fromMap(Map<String, dynamic> map, {String id = ''}) {
    DateTime parsedDate = DateTime.now();
    final rawDate = map['createdAt'];
    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate();
    } else if (rawDate is String) {
      parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
    }
    final rawBranch = (map['branchId'] as String?)?.toLowerCase().trim();
    final rawCurrency = (map['currency'] as String?)?.trim() ?? '';
    final String resolvedBranch = (rawBranch != null && rawBranch.isNotEmpty)
        ? rawBranch
        : (rawCurrency == '€' || rawCurrency.toUpperCase() == 'EUR' ? 'vienna' : 'kyiv');

    final rawPeriodKey = (map['periodKey'] as String?)?.trim() ?? '';
    final derivedPeriodKey = '${parsedDate.year}-${parsedDate.month.toString().padLeft(2, '0')}';

    return PayoutRecord(
      id: id,
      staffId: (map['staffId'] as String?) ?? '',
      staffName: (map['staffName'] as String?) ?? '',
      branchId: resolvedBranch,
      currency: rawCurrency.isNotEmpty
          ? rawCurrency
          : OwnerPayrollCalculator.defaultCurrencyForBranch(resolvedBranch, const {}),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      period: (map['period'] as String?) ?? '',
      periodKey: rawPeriodKey.isNotEmpty ? rawPeriodKey : derivedPeriodKey,
      hasExplicitPeriodKey: rawPeriodKey.isNotEmpty,
      createdAt: parsedDate,
    );
  }
}

/// Горизонт реалтайм-завантаження фінансової історії для дашборду Власника (400 днів)
const Duration kOwnerRealtimeHistoryWindow = Duration(days: 400);

/// Спільний дедуплікований потік персоналу мережі для всіх вкладок OwnerMain
final ownerStaffStreamProvider = StreamProvider<List<StaffRawDoc>>((ref) {
  try {
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', whereIn: ['coach', 'Coach', 'admin', 'Admin', 'administrator'])
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => StaffRawDoc(id: doc.id, data: doc.data()))
          .toList();
    });
  } catch (_) {
    return Stream.value(const <StaffRawDoc>[]);
  }
});

/// Провайдер штату співробітників мережі (безпечно повертає [] у тестах без Firebase)
final ownerStaffProvider = Provider<List<StaffRawDoc>>((ref) {
  return ref.watch(ownerStaffStreamProvider).value ?? const <StaffRawDoc>[];
});

/// Потік платежів з Firestore з підтримкою оффлайн-кешу та вікном 400 днів
final ownerPaymentsStreamProvider = StreamProvider<List<PaymentTransaction>>((ref) {
  try {
    final cutoffTs = Timestamp.fromDate(
      DateTime.now().subtract(kOwnerRealtimeHistoryWindow),
    );
    return FirebaseFirestore.instance
        .collection('payments')
        .where('status', isEqualTo: 'completed')
        .where('createdAt', isGreaterThanOrEqualTo: cutoffTs)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => PaymentTransaction.fromMap(doc.data(), id: doc.id))
          .toList();
    });
  } catch (_) {
    return Stream.value(const <PaymentTransaction>[]);
  }
});

/// Провайдер списку платежів для аналітики
final ownerPaymentsProvider = Provider<List<PaymentTransaction>>((ref) {
  return ref.watch(ownerPaymentsStreamProvider).value ?? [];
});

/// Потік фактичних виплат (витрат) з колекції `payouts` у Firestore (вікно 400 днів)
final ownerPayoutsStreamProvider = StreamProvider<List<PayoutRecord>>((ref) {
  try {
    final cutoffTs = Timestamp.fromDate(
      DateTime.now().subtract(kOwnerRealtimeHistoryWindow),
    );
    return FirebaseFirestore.instance
        .collection('payouts')
        .where('createdAt', isGreaterThanOrEqualTo: cutoffTs)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .where((doc) {
            final status = doc.data()['status'] as String?;
            return status == null || status == 'completed';
          })
          .map((doc) => PayoutRecord.fromMap(doc.data(), id: doc.id))
          .toList();
    });
  } catch (_) {
    return Stream.value(const <PayoutRecord>[]);
  }
});

/// Провайдер списку виплат для аналітики витрат
final ownerPayoutsProvider = Provider<List<PayoutRecord>>((ref) {
  return ref.watch(ownerPayoutsStreamProvider).value ?? [];
});

/// Потік занять мережі для чесного розрахунку завантаженості басейнів по філіях
final ownerClassesStreamProvider = StreamProvider<List<GroupClass>>((ref) {
  try {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 370)).toIso8601String();
    return FirebaseFirestore.instance
        .collection('classes')
        .where('startTime', isGreaterThanOrEqualTo: cutoff)
        .snapshots()
        .map((snapshot) {
      final list = <GroupClass>[];
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          list.add(GroupClass.fromJson(data));
        } catch (_) {}
      }
      return list;
    });
  } catch (_) {
    return Stream.value(const <GroupClass>[]);
  }
});

/// Провайдер занять мережі (безпечно повертає [] у тестах без Firebase)
final ownerClassesProvider = Provider<List<GroupClass>>((ref) {
  return ref.watch(ownerClassesStreamProvider).value ?? const <GroupClass>[];
});

/// Потік усіх абонементів мережі для чесного розрахунку відтоку (churn) по кожній філії
final ownerSubscriptionsStreamProvider = StreamProvider<List<Subscription>>((ref) {
  try {
    return FirebaseFirestore.instance
        .collection('subscriptions')
        .snapshots()
        .map((snapshot) {
      final list = <Subscription>[];
      for (final doc in snapshot.docs) {
        if (doc.id == 'demo_sub_1') continue;
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          if (data['expiryDate'] is Timestamp) {
            data['expiryDate'] = (data['expiryDate'] as Timestamp).toDate().toIso8601String();
          }
          list.add(Subscription.fromJson(data));
        } catch (_) {}
      }
      return list;
    });
  } catch (_) {
    return Stream.value(const <Subscription>[]);
  }
});

/// Провайдер абонементів мережі (безпечно повертає [] у тестах без Firebase)
final ownerSubscriptionsProvider = Provider<List<Subscription>>((ref) {
  return ref.watch(ownerSubscriptionsStreamProvider).value ?? const <Subscription>[];
});

/// Контролер аналітики Власника
class OwnerAnalyticsNotifier extends Notifier<OwnerAnalyticsState> {
  String _currentTimeframe = 'month';
  OwnerAnalyticsState? _lastKnownState;

  @override
  OwnerAnalyticsState build() {
    return _calculateState(_currentTimeframe);
  }

  /// Нормалізація трьох часток у цілі відсотки із сумою рівно 100% (якщо total > 0).
  static ({int groupPercent, int individualPercent, int singleVisitPercent}) normalizeThreeShares(
    double groupVal,
    double indivVal,
    double singleVal,
  ) {
    final total = groupVal + indivVal + singleVal;
    if (total <= 0) {
      return (groupPercent: 0, individualPercent: 0, singleVisitPercent: 0);
    }
    int g = ((groupVal / total) * 100).round().clamp(0, 100);
    int i = ((indivVal / total) * 100).round().clamp(0, 100);
    int s = ((singleVal / total) * 100).round().clamp(0, 100);
    final diff = 100 - (g + i + s);
    if (diff != 0) {
      if (groupVal >= indivVal && groupVal >= singleVal) {
        g = (g + diff).clamp(0, 100);
      } else if (indivVal >= singleVal) {
        i = (i + diff).clamp(0, 100);
      } else {
        s = (s + diff).clamp(0, 100);
      }
    }
    return (groupPercent: g, individualPercent: i, singleVisitPercent: s);
  }

  static bool _isSingleVisitPayment(PaymentTransaction p) {
    final text = '${p.packageId} ${p.packageName}'.toLowerCase();
    return text.contains('single') ||
        text.contains('разов') ||
        text.contains('einzelkarte') ||
        text.contains('einzeltraining') ||
        text.contains('1 трен') ||
        text.contains('1 зан') ||
        text.contains('1 einheit') ||
        text.contains('1 session');
  }

  static bool _isIndividualOrSplitPayment(PaymentTransaction p) {
    if (_isSingleVisitPayment(p)) return false;
    final text = '${p.packageId} ${p.packageName}'.toLowerCase();
    return text.contains('indiv') ||
        text.contains('індивід') ||
        text.contains('индивид') ||
        text.contains('персон') ||
        text.contains('split') ||
        text.contains('спліт') ||
        text.contains('сплит') ||
        text.contains('personal') ||
        text.contains('einzelunterricht');
  }

  static List<AnalyticsChartBucket> _buildChartBuckets({
    required String timeframe,
    required DateTime startDate,
    required List<PaymentTransaction> branchPayments,
  }) {
    late final List<String> labels;
    late final int Function(DateTime dt) bucketIndexFor;

    if (timeframe == 'day') {
      labels = const ['09:00', '13:00', '17:00', '21:00'];
      bucketIndexFor = (dt) {
        if (dt.hour < 11) return 0;
        if (dt.hour < 15) return 1;
        if (dt.hour < 19) return 2;
        return 3;
      };
    } else if (timeframe == 'week') {
      labels = const ['1', '2', '3', '4', '5', '6', '7'];
      bucketIndexFor = (dt) => (dt.weekday - 1).clamp(0, 6);
    } else if (timeframe == 'quarter') {
      final m1 = startDate.month;
      final m2 = DateTime(startDate.year, startDate.month + 1, 1).month;
      final m3 = DateTime(startDate.year, startDate.month + 2, 1).month;
      labels = ['M$m1', 'M$m2', 'M$m3'];
      bucketIndexFor = (dt) {
        final diffMonths = (dt.year - startDate.year) * 12 + (dt.month - startDate.month);
        return diffMonths.clamp(0, 2);
      };
    } else if (timeframe == 'year') {
      labels = const ['Q1', 'Q2', 'Q3', 'Q4'];
      bucketIndexFor = (dt) => ((dt.month - 1) ~/ 3).clamp(0, 3);
    } else {
      // 'month' -> 4 тижневі кошики (1..7, 8..14, 15..21, 22..31)
      labels = const ['W1', 'W2', 'W3', 'W4'];
      bucketIndexFor = (dt) => ((dt.day - 1) ~/ 7).clamp(0, 3);
    }

    final sums = List<double>.filled(labels.length, 0.0);
    for (final tx in branchPayments) {
      final idx = bucketIndexFor(tx.createdAt);
      sums[idx] += tx.amount;
    }

    final buckets = <AnalyticsChartBucket>[];
    double running = 0.0;
    for (int i = 0; i < labels.length; i++) {
      running += sums[i];
      buckets.add(
        AnalyticsChartBucket(
          label: labels[i],
          bucketRevenue: sums[i],
          cumulativeRevenue: running,
        ),
      );
    }
    return buckets;
  }

  OwnerAnalyticsState _calculateState(String timeframe) {
    final tenancyState = ref.watch(tenancyControllerProvider);
    Map<String, BranchSummaryMetric> dashBranchMetrics;
    try {
      dashBranchMetrics = ref.watch(adminDashboardProvider.select((s) => s.branchMetrics));
    } catch (_) {
      dashBranchMetrics = const {};
    }
    final streamAsync = ref.watch(ownerPaymentsStreamProvider);

    // Офлайн-збереження: якщо зник зв'язок/помилка мережі (hasError), але у нас вже є раніше обчислений стан
    if (streamAsync.hasError && _lastKnownState != null) {
      return _lastKnownState!.copyWith(
        activeBranchId: tenancyState.activeBranchId,
        isAllLocations: tenancyState.isAllLocationsSelected,
        selectedTimeframe: timeframe,
      );
    }

    final allPayments = ref.watch(ownerPaymentsProvider);
    final allPayouts = ref.watch(ownerPayoutsProvider);
    final allClasses = ref.watch(ownerClassesProvider);
    final allSubscriptions = ref.watch(ownerSubscriptionsProvider);
    final allStaff = ref.watch(ownerStaffProvider);

    final now = DateTime.now();
    late final DateTime startDate;
    late final DateTime prevStartDate;
    late final DateTime periodEnd;

    if (timeframe == 'day') {
      startDate = DateTime(now.year, now.month, now.day);
      prevStartDate = startDate.subtract(const Duration(days: 1));
      periodEnd = startDate.add(const Duration(days: 1));
    } else if (timeframe == 'week') {
      final d = now.subtract(Duration(days: now.weekday - 1));
      startDate = DateTime(d.year, d.month, d.day);
      prevStartDate = startDate.subtract(const Duration(days: 7));
      periodEnd = startDate.add(const Duration(days: 7));
    } else if (timeframe == 'quarter') {
      final quarterStartMonth = ((now.month - 1) ~/ 3) * 3 + 1;
      startDate = DateTime(now.year, quarterStartMonth, 1);
      prevStartDate = DateTime(startDate.year, startDate.month - 3, 1);
      periodEnd = DateTime(startDate.year, startDate.month + 3, 1);
    } else if (timeframe == 'year') {
      startDate = DateTime(now.year, 1, 1);
      prevStartDate = DateTime(now.year - 1, 1, 1);
      periodEnd = DateTime(now.year + 1, 1, 1);
    } else {
      startDate = DateTime(now.year, now.month, 1);
      prevStartDate = DateTime(now.year, now.month - 1, 1);
      periodEnd = DateTime(now.year, now.month + 1, 1);
    }

    final currentMonthPeriod = '${'common.month_${now.month}'.tr()} ${now.year}';
    final currentMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    final Set<String> activeMonthKeys = switch (timeframe) {
      'quarter' => {
          for (int offset = 0; offset < 3; offset++)
            () {
              final dt = DateTime(startDate.year, startDate.month + offset, 1);
              return '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
            }(),
        },
      'year' => {
          for (int m = 1; m <= 12; m++)
            '${now.year}-${m.toString().padLeft(2, '0')}',
        },
      _ => {currentMonthKey},
    };

    final paymentsInPeriod = allPayments.where((p) {
      return !p.createdAt.isBefore(startDate) && p.createdAt.isBefore(periodEnd);
    }).toList();

    final prevPeriodPayments = allPayments.where((p) {
      return !p.createdAt.isBefore(prevStartDate) && p.createdAt.isBefore(startDate);
    }).toList();

    final payoutsInPeriod = allPayouts.where((p) {
      if (timeframe == 'day' || timeframe == 'week') {
        return !p.createdAt.isBefore(startDate) && p.createdAt.isBefore(periodEnd);
      }
      if (p.hasExplicitPeriodKey) {
        return activeMonthKeys.contains(p.periodKey);
      }
      if (timeframe == 'month' && p.period == currentMonthPeriod) {
        return true;
      }
      return !p.createdAt.isBefore(startDate) && p.createdAt.isBefore(periodEnd);
    }).toList();

    // Гарантуємо наявність усіх доступних філій (включно з базовими kyiv та vienna + 3-тя+ локації)
    final branchMapById = <String, Branch>{
      for (final b in Branch.defaultBranches) b.id: b,
      for (final b in tenancyState.availableBranches) b.id: b,
    };

    final summaries = <String, BranchFinancialSummary>{};

    for (final branch in branchMapById.values) {
      final bId = branch.id.toLowerCase().trim();

      final allTimeBranchPayments = allPayments
          .where((p) => p.branchId.toLowerCase().trim() == bId)
          .toList();
      final branchPayments = paymentsInPeriod
          .where((p) => p.branchId.toLowerCase().trim() == bId)
          .toList();
      final branchPrevPayments = prevPeriodPayments
          .where((p) => p.branchId.toLowerCase().trim() == bId)
          .toList();

      final branchPayouts = payoutsInPeriod.where((p) {
        final pBranch = p.branchId.toLowerCase().trim();
        if (bId == 'vienna') {
          return pBranch == 'vienna' || (pBranch.isEmpty && p.currency == '€');
        }
        if (bId == 'kyiv') {
          return pBranch == 'kyiv' &&
              (p.currency.isEmpty ||
                  p.currency == '₴' ||
                  p.currency.toUpperCase() == 'UAH');
        }
        return pBranch == bId;
      }).toList();

      final double revenue = branchPayments.fold(0.0, (acc, p) => acc + p.amount);
      final double prevRevenue = branchPrevPayments.fold(0.0, (acc, p) => acc + p.amount);
      final double revenueGrowth = prevRevenue > 0
          ? double.parse((((revenue - prevRevenue) / prevRevenue) * 100).toStringAsFixed(1))
          : (revenue > 0 ? 100.0 : 0.0);

      final double childRev = branchPayments
          .where((p) => p.packageId.contains('child') || (p.childId != null && p.childId!.isNotEmpty))
          .fold(0.0, (acc, p) => acc + p.amount);
      final double adultRev = revenue - childRev;

      // Кількість активних клієнтів: беремо з dashBranchMetrics, а якщо там 0 (напр. фільтр іншої філії), рахуємо з allSubscriptions
      final dashMetric = dashBranchMetrics[bId];
      final branchSubs = allSubscriptions
          .where((s) => s.branchId.toLowerCase().trim() == bId && !s.pendingApproval)
          .toList();

      final activeClientIdsFromSubs = <String>{};
      final allSubOwnerKeys = <String>{};
      final activeSubOwnerKeys = <String>{};
      for (final sub in branchSubs) {
        final ownerKey = '${sub.userId}_${(sub.ownerName ?? '').trim().toLowerCase()}';
        allSubOwnerKeys.add(ownerKey);
        final isCurrentlyActive = sub.isActive &&
            sub.remainingClasses > 0 &&
            (sub.expiryDate == null || !now.isAfter(sub.expiryDate!));
        if (isCurrentlyActive) {
          activeClientIdsFromSubs.add(sub.userId);
          activeSubOwnerKeys.add(ownerKey);
        }
      }

      final int clientsCount = (dashMetric != null && dashMetric.activeClientsCount > 0)
          ? dashMetric.activeClientsCount
          : activeClientIdsFromSubs.length;
      final int fallbackCoachesCount = allStaff.where((s) {
        final d = s.data;
        if (d['aliasOf'] != null) return false;
        final role = (d['role'] as String?)?.toLowerCase() ?? '';
        if (role != 'coach') return false;
        final sbId = OwnerPayrollCalculator.resolveStaffBranchId(
          explicitBranchId: (d['branchId'] as String?)?.toLowerCase(),
          loginId: (d['loginId'] as String?) ?? '',
          name: (d['name'] as String?) ?? '',
        );
        final sbIds = (d['branchIds'] as List?)
                ?.map((e) => e.toString().toLowerCase())
                .toList() ??
            const <String>[];
        return sbId == bId || sbIds.contains(bId);
      }).length;
      final int coachesCount = (dashMetric != null && dashMetric.totalCoachesCount > 0)
          ? dashMetric.totalCoachesCount
          : fallbackCoachesCount;

      // Чесний розрахунок завантаженості басейнів із фактичних занять філії за період
      final branchClassesInPeriod = allClasses.where((c) {
        if (c.branchId.toLowerCase().trim() != bId) return false;
        final bStart = c.branchStartTime;
        return !bStart.isBefore(startDate) && bStart.isBefore(periodEnd);
      }).toList();

      int totalCapacity = 0;
      int totalEnrolled = 0;
      for (final gc in branchClassesInPeriod) {
        if (gc.maxCapacity > 0) {
          totalCapacity += gc.maxCapacity;
          totalEnrolled += gc.enrolledChildIds.length.clamp(0, gc.maxCapacity);
        }
      }
      final int occupancyPercent = totalCapacity > 0
          ? ((totalEnrolled / totalCapacity) * 100).round().clamp(0, 100)
          : 0;

      // Чесний розрахунок відтоку клієнтів (churnPercent) із фактичних абонементів філії
      final int churnedOwners = allSubOwnerKeys
          .where((key) => !activeSubOwnerKeys.contains(key))
          .length;
      final double churnPercent = allSubOwnerKeys.isNotEmpty
          ? double.parse(((churnedOwners / allSubOwnerKeys.length) * 100).toStringAsFixed(1))
          : 0.0;

      // Реальний розподіл доходів за типами тренувань (Групові / Індивідуальні+Спліт / Разові)
      double groupRev = 0.0;
      double indivRev = 0.0;
      double singleRev = 0.0;
      int groupCount = 0;
      int indivCount = 0;
      int singleCount = 0;
      for (final tx in branchPayments) {
        if (_isSingleVisitPayment(tx)) {
          singleRev += tx.amount;
          singleCount++;
        } else if (_isIndividualOrSplitPayment(tx)) {
          indivRev += tx.amount;
          indivCount++;
        } else {
          groupRev += tx.amount;
          groupCount++;
        }
      }
      final shares = normalizeThreeShares(groupRev, indivRev, singleRev);

      final double expenses = branchPayouts.fold(0.0, (acc, p) => acc + p.amount);
      final double profit = revenue - expenses;
      final double allTimeBranchRevenue = allTimeBranchPayments.fold(0.0, (acc, p) => acc + p.amount);
      final uniquePayingClientIds = allTimeBranchPayments
          .map((p) => p.clientId.trim())
          .where((id) => id.isNotEmpty)
          .toSet();
      final int ltvDenominator = clientsCount > 0 ? clientsCount : uniquePayingClientIds.length;
      final double ltv = ltvDenominator > 0 ? (allTimeBranchRevenue / ltvDenominator) : 0.0;
      final double avgCheck = branchPayments.isNotEmpty ? (revenue / branchPayments.length) : 0.0;

      final chartBuckets = _buildChartBuckets(
        timeframe: timeframe,
        startDate: startDate,
        branchPayments: branchPayments,
      );

      final displayName = bId == 'kyiv'
          ? 'CitySwim Kyiv'
          : (bId == 'vienna' ? 'CitySwim Vienna' : branch.name);

      summaries[bId] = BranchFinancialSummary(
        branchId: bId,
        branchName: displayName,
        flagEmoji: branch.flagEmoji,
        currencySymbol: branch.currencySymbol,
        currencyCode: branch.currency,
        totalRevenue: revenue,
        expenses: expenses,
        netProfit: profit,
        childRevenue: childRev,
        adultRevenue: adultRev,
        revenueGrowth: revenueGrowth,
        clientCount: clientsCount,
        coachCount: coachesCount,
        occupancyPercent: occupancyPercent,
        ltv: ltv,
        averageCheck: avgCheck,
        newSubscriptions: branchPayments.length,
        churnPercent: churnPercent,
        groupSharePercent: shares.groupPercent,
        individualSharePercent: shares.individualPercent,
        singleVisitSharePercent: shares.singleVisitPercent,
        groupTxCount: groupCount,
        individualTxCount: indivCount,
        singleVisitTxCount: singleCount,
        chartBuckets: chartBuckets,
      );
    }

    final kyivSummary = summaries['kyiv']!;
    final viennaSummary = summaries['vienna']!;

    // Prepare recent transactions sorted by date
    var sortedPayments = List<PaymentTransaction>.from(allPayments);
    if (!tenancyState.isAllLocationsSelected && tenancyState.activeBranchId != null) {
      sortedPayments = sortedPayments
          .where((p) => p.branchId.toLowerCase().trim() == tenancyState.activeBranchId!.toLowerCase().trim())
          .toList();
    }
    sortedPayments.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final newState = OwnerAnalyticsState(
      kyiv: kyivSummary,
      vienna: viennaSummary,
      summariesByBranch: summaries,
      activeBranchId: tenancyState.activeBranchId,
      isAllLocations: tenancyState.isAllLocationsSelected,
      recentTransactions: sortedPayments,
      selectedTimeframe: timeframe,
    );

    if (allPayments.isNotEmpty || newState.totalClients > 0) {
      _lastKnownState = newState;
    }

    return newState;
  }

  /// Зміна часового проміжку
  void setTimeframe(String timeframe) {
    _currentTimeframe = timeframe;
    state = _calculateState(timeframe);
  }
}

/// Riverpod провайдер для аналітики Власника
final ownerAnalyticsControllerProvider =
    NotifierProvider<OwnerAnalyticsNotifier, OwnerAnalyticsState>(
  OwnerAnalyticsNotifier.new,
);

/// Мемоізований індекс команди та фонду оплати праці для миттєвого пошуку/скролу на OwnerStaffScreen
class OwnerIndexedStaffData {
  final List<Map<String, dynamic>> staffList;
  final Map<String, int> payrollByCurrency;
  final Map<String, int> scheduledByCurrency;
  final int totalConductedClasses;
  final int coachCount;
  final int adminCount;

  const OwnerIndexedStaffData({
    required this.staffList,
    required this.payrollByCurrency,
    required this.scheduledByCurrency,
    required this.totalConductedClasses,
    required this.coachCount,
    required this.adminCount,
  });
}

final ownerIndexedStaffProvider = Provider<OwnerIndexedStaffData>((ref) {
  final tenancyState = ref.watch(tenancyControllerProvider);
  final activeBranchId = tenancyState.activeBranchId;
  final isAllLocations = tenancyState.isAllLocations;
  final availableBranches = tenancyState.availableBranches.isNotEmpty
      ? tenancyState.availableBranches
      : Branch.defaultBranches;
  final branchById = <String, Branch>{
    for (final b in availableBranches) b.id.toLowerCase(): b,
  };

  final staffDocs = ref.watch(ownerStaffProvider);
  final allNetworkClasses = ref.watch(ownerClassesProvider);
  final now = DateTime.now();

  final targetBranchLower = activeBranchId?.toLowerCase();
  final currentMonthClassesByBranch = <String, List<GroupClass>>{};
  final currentMonthClassesByCoachKey = <String, List<GroupClass>>{};

  for (final c in allNetworkClasses) {
    final cBranch = (c.branchId.isEmpty ? 'kyiv' : c.branchId).toLowerCase();
    if (!isAllLocations && targetBranchLower != null && cBranch != targetBranchLower) {
      continue;
    }
    final bStart = c.branchStartTime;
    if (bStart.year != now.year || bStart.month != now.month) continue;
    if (c.coachId.isNotEmpty) {
      currentMonthClassesByCoachKey
          .putIfAbsent('$cBranch|${c.coachId}', () => <GroupClass>[])
          .add(c);
    } else if (c.coachName.isNotEmpty) {
      currentMonthClassesByBranch
          .putIfAbsent(cBranch, () => <GroupClass>[])
          .add(c);
    }
  }

  final Map<String, int> payrollByCurrency = {};
  final Map<String, int> scheduledByCurrency = {};
  int totalConductedClasses = 0;
  int coachCount = 0;
  int adminCount = 0;
  final List<Map<String, dynamic>> staffList = [];

  for (final doc in staffDocs) {
    final data = doc.data;
    if (data['aliasOf'] != null) continue;
    final String staffBranchId = ((data['branchId'] as String?) ?? 'kyiv').toLowerCase();
    final List<String> staffBranchIds = (data['branchIds'] as List<dynamic>?)
            ?.map((e) => e.toString().toLowerCase())
            .toList() ??
        [staffBranchId];

    if (!isAllLocations && targetBranchLower != null) {
      final matchesBranch =
          staffBranchId == targetBranchLower || staffBranchIds.contains(targetBranchLower);
      if (!matchesBranch) continue;
    }

    final matchedBranch = branchById[staffBranchId];
    final staffCurrency = (data['currency'] as String?)?.trim().isNotEmpty == true
        ? (data['currency'] as String).trim()
        : (matchedBranch?.currencySymbol ??
            OwnerPayrollCalculator.defaultCurrencyForBranch(staffBranchId, const {}));
    final defaults = OwnerPayrollCalculator.defaultRatesForCurrency(
      staffBranchId == 'vienna' ? '€' : staffCurrency,
    );

    final roleRaw = (data['role'] as String?)?.toLowerCase() ?? '';
    final rawLoginId = (data['loginId'] as String?)?.trim() ?? '';
    final bool isAdmin =
        roleRaw == 'admin' || roleRaw == 'administrator' || rawLoginId.toLowerCase() == 'admin';
    final role = isAdmin ? 'admin' : 'coach';
    final loginId = rawLoginId.isNotEmpty
        ? rawLoginId
        : (isAdmin ? 'admin_$staffBranchId' : 'coach');
    final name = (data['name'] as String?) ??
        (isAdmin ? 'auth.default_admin'.tr() : 'owner.staff.no_name'.tr());
    final phone = (data['phone'] as String?) ?? '';
    final avatarUrl = (data['avatarUrl'] as String?) ??
        (isAdmin
            ? 'https://ui-avatars.com/api/?name=Admin&background=8b5cf6&color=ffffff'
            : 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=0284c7&color=ffffff');

    final rateGroup = (data['rateGroup'] as num?)?.toInt() ?? defaults.rateGroup;
    final rateIndividual = (data['rateIndividual'] as num?)?.toInt() ?? defaults.rateIndividual;
    final rateSplit = (data['rateSplit'] as num?)?.toInt() ?? defaults.rateSplit;
    final adminSalary = (data['adminSalary'] as num?)?.toInt() ?? defaults.adminSalary;
    final searchBlob = '${name.toLowerCase()} ${phone.toLowerCase()} ${loginId.toLowerCase()}';

    if (role == 'admin') {
      adminCount++;
      payrollByCurrency[staffCurrency] = (payrollByCurrency[staffCurrency] ?? 0) + adminSalary;
      staffList.add({
        'id': doc.id,
        'name': name,
        'role': role,
        'phone': phone,
        'loginId': loginId,
        'avatarUrl': avatarUrl,
        'branchId': staffBranchId,
        'currency': staffCurrency,
        'adminSalary': adminSalary,
        'earnedSum': adminSalary,
        'scheduledSum': 0,
        'conductedTotal': 0,
        'rateGroup': rateGroup,
        'rateIndividual': rateIndividual,
        'rateSplit': rateSplit,
        'searchBlob': searchBlob,
      });
    } else {
      coachCount++;
      final byId = currentMonthClassesByCoachKey['$staffBranchId|${doc.id}'] ?? const <GroupClass>[];
      final unassignedPool = currentMonthClassesByBranch[staffBranchId] ?? const <GroupClass>[];
      final nameLower = name.toLowerCase();
      final coachClasses = <GroupClass>[
        ...byId,
        for (final c in unassignedPool)
          if (c.coachName.toLowerCase().contains(nameLower) ||
              nameLower.contains(c.coachName.toLowerCase()))
            c,
      ];

      int conductedG = 0, conductedI = 0, conductedS = 0;
      int scheduledG = 0, scheduledI = 0, scheduledS = 0;

      for (final c in coachClasses) {
        final isConducted = c.attendedChildIds.isNotEmpty;
        final isSplit = OwnerPayrollCalculator.isSplitClass(c);
        final isIndividual = !isSplit && OwnerPayrollCalculator.isIndividualClass(c);

        if (isConducted) {
          if (isSplit) {
            conductedS++;
          } else if (isIndividual) {
            conductedI++;
          } else {
            conductedG++;
          }
        } else {
          if (isSplit) {
            scheduledS++;
          } else if (isIndividual) {
            scheduledI++;
          } else {
            scheduledG++;
          }
        }
      }

      final conductedTotal = conductedG + conductedI + conductedS;
      final scheduledTotal = scheduledG + scheduledI + scheduledS;
      final earnedSum =
          (conductedG * rateGroup) + (conductedI * rateIndividual) + (conductedS * rateSplit);
      final scheduledSum =
          (scheduledG * rateGroup) + (scheduledI * rateIndividual) + (scheduledS * rateSplit);

      totalConductedClasses += conductedTotal;
      payrollByCurrency[staffCurrency] = (payrollByCurrency[staffCurrency] ?? 0) + earnedSum;
      scheduledByCurrency[staffCurrency] = (scheduledByCurrency[staffCurrency] ?? 0) + scheduledSum;

      staffList.add({
        'id': doc.id,
        'name': name,
        'role': role,
        'phone': phone,
        'loginId': loginId,
        'avatarUrl': avatarUrl,
        'branchId': staffBranchId,
        'currency': staffCurrency,
        'rateGroup': rateGroup,
        'rateIndividual': rateIndividual,
        'rateSplit': rateSplit,
        'adminSalary': adminSalary,
        'earnedSum': earnedSum,
        'scheduledSum': scheduledSum,
        'conductedTotal': conductedTotal,
        'scheduledTotal': scheduledTotal,
        'conductedG': conductedG,
        'conductedI': conductedI,
        'conductedS': conductedS,
        'searchBlob': searchBlob,
      });
    }
  }

  return OwnerIndexedStaffData(
    staffList: staffList,
    payrollByCurrency: payrollByCurrency,
    scheduledByCurrency: scheduledByCurrency,
    totalConductedClasses: totalConductedClasses,
    coachCount: coachCount,
    adminCount: adminCount,
  );
});
