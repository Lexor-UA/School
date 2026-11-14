import 'package:swimming_school_app/features/schedule/models/group_class.dart';

class StaffRawDoc {
  final String id;
  final Map<String, dynamic> data;

  const StaffRawDoc({required this.id, required this.data});
}

class PayoutRecordRawDoc {
  final String id;
  final Map<String, dynamic> data;

  const PayoutRecordRawDoc({required this.id, required this.data});
}

class MonthlyPayrollSummary {
  final List<Map<String, dynamic>> staffPayouts;
  final int totalPayoutFundUah;
  final int totalPayoutFundEur;
  final int remainingFundUah;
  final int remainingFundEur;
  final Map<String, int> totalsByCurrency;
  final Map<String, int> remainingByCurrency;
  final int unpaidCount;
  final Map<String, String> paidStaffPayoutDocIds;

  const MonthlyPayrollSummary({
    required this.staffPayouts,
    required this.totalPayoutFundUah,
    required this.totalPayoutFundEur,
    required this.remainingFundUah,
    required this.remainingFundEur,
    required this.totalsByCurrency,
    required this.remainingByCurrency,
    required this.unpaidCount,
    required this.paidStaffPayoutDocIds,
  });
}

/// Pure, deterministic payroll & payout calculation engine for Owner Portal.
class OwnerPayrollCalculator {
  const OwnerPayrollCalculator._();

  static final RegExp _thousandsRegex = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');

  static String formatNumber(int number) {
    return number.toString().replaceAllMapped(
      _thousandsRegex,
      (Match m) => '${m[1]} ',
    );
  }

  static String formatMoney(int amount, String currencySymbol) {
    final formatted = formatNumber(amount);
    final sym = currencySymbol.trim().isEmpty ? '₴' : currencySymbol.trim();
    if (sym == '€' || sym == r'$' || sym == '£') {
      return '$sym $formatted';
    }
    return '$formatted $sym';
  }

  static String getPeriodKey(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
  }

  static bool matchesPeriod(
    String docPeriod,
    DateTime dt, {
    String? docPeriodKey,
    String? localizedMonthName,
  }) {
    final expectedKey = getPeriodKey(dt);
    if (docPeriodKey != null && docPeriodKey.trim().isNotEmpty) {
      return docPeriodKey.trim() == expectedKey;
    }

    const ukMonths = [
      'Січень',
      'Лютий',
      'Березень',
      'Квітень',
      'Травень',
      'Червень',
      'Липень',
      'Серпень',
      'Вересень',
      'Жовтень',
      'Листопад',
      'Грудень',
    ];
    const enMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const deMonths = [
      'Januar',
      'Februar',
      'März',
      'April',
      'Mai',
      'Juni',
      'Juli',
      'August',
      'September',
      'Oktober',
      'November',
      'Dezember',
    ];
    const ruMonths = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];

    final normalized = docPeriod.trim().toLowerCase();
    if (normalized == expectedKey) return true;

    final idx = dt.month - 1;
    final candidates = <String>{
      if (localizedMonthName != null && localizedMonthName.trim().isNotEmpty)
        localizedMonthName.trim().toLowerCase(),
      '${ukMonths[idx].toLowerCase()} ${dt.year}',
      '${enMonths[idx].toLowerCase()} ${dt.year}',
      '${deMonths[idx].toLowerCase()} ${dt.year}',
      if (dt.month == 1) 'jänner ${dt.year}',
      '${ruMonths[idx].toLowerCase()} ${dt.year}',
    };
    return candidates.contains(normalized);
  }

  static bool isSplitClass(GroupClass c) {
    final tLower = c.title.toLowerCase();
    final cLower = c.category.toLowerCase();
    return tLower.contains('спліт') ||
        tLower.contains('split') ||
        (cLower.contains('індивідуал') && c.maxCapacity == 2);
  }

  static bool isIndividualClass(GroupClass c) {
    if (isSplitClass(c)) return false;
    final tLower = c.title.toLowerCase();
    final cLower = c.category.toLowerCase();
    return cLower.contains('індивідуал') ||
        tLower.contains('індивідуал') ||
        c.maxCapacity == 1;
  }

  static String resolveStaffBranchId({
    String? explicitBranchId,
    required String loginId,
    required String name,
  }) {
    final cleanExplicit = explicitBranchId?.trim().toLowerCase();
    if (cleanExplicit != null && cleanExplicit.isNotEmpty) {
      return cleanExplicit;
    }
    final loginLower = loginId.toLowerCase();
    final nameLower = name.toLowerCase();
    if (loginLower.contains('vienna') ||
        nameLower.contains('vienna') ||
        nameLower.contains('huber') ||
        nameLower.contains('gruber')) {
      return 'vienna';
    }
    if (loginLower.contains('warsaw') || nameLower.contains('warsaw')) {
      return 'warsaw';
    }
    return 'kyiv';
  }

  static String defaultCurrencyForBranch(
    String branchId,
    Map<String, String> branchCurrencies,
  ) {
    final fromConfig = branchCurrencies[branchId.toLowerCase()];
    if (fromConfig != null && fromConfig.trim().isNotEmpty) {
      return fromConfig.trim();
    }
    switch (branchId.toLowerCase()) {
      case 'vienna':
        return '€';
      case 'warsaw':
        return 'zł';
      default:
        return '₴';
    }
  }

  static ({int rateGroup, int rateIndividual, int rateSplit, int adminSalary})
      defaultRatesForCurrency(String currencyOrBranch) {
    final norm = currencyOrBranch.trim().toLowerCase();
    if (norm == '€' || norm == 'eur' || norm == 'vienna') {
      return (
        rateGroup: 25,
        rateIndividual: 35,
        rateSplit: 45,
        adminSalary: 1800,
      );
    }
    if (norm == 'zł' || norm == 'pln' || norm == 'warsaw') {
      return (
        rateGroup: 90,
        rateIndividual: 130,
        rateSplit: 160,
        adminSalary: 6500,
      );
    }
    if (norm == r'$' || norm == 'usd' || norm == '£' || norm == 'gbp') {
      return (
        rateGroup: 25,
        rateIndividual: 35,
        rateSplit: 45,
        adminSalary: 1800,
      );
    }
    return (
      rateGroup: 400,
      rateIndividual: 450,
      rateSplit: 600,
      adminSalary: 20000,
    );
  }

  static String formatMultiCurrencyMap(
    Map<String, int> amountsByCurrency, {
    Iterable<String> preferredCurrencies = const ['₴', '€'],
  }) {
    final orderedSymbols = <String>[];
    for (final c in preferredCurrencies) {
      final sym = c.trim();
      if (sym.isNotEmpty && !orderedSymbols.contains(sym)) {
        orderedSymbols.add(sym);
      }
    }
    for (final c in amountsByCurrency.keys) {
      final sym = c.trim();
      if (sym.isNotEmpty && !orderedSymbols.contains(sym)) {
        orderedSymbols.add(sym);
      }
    }
    if (orderedSymbols.isEmpty) {
      return formatMoney(0, '₴');
    }
    return orderedSymbols
        .map((sym) => formatMoney(amountsByCurrency[sym] ?? 0, sym))
        .join(' • ');
  }

  static MonthlyPayrollSummary calculateMonthlyPayroll({
    required List<StaffRawDoc> staffDocs,
    required List<GroupClass> allClasses,
    required List<PayoutRecordRawDoc> payoutHistoryDocs,
    required DateTime targetMonth,
    required bool isAllLocations,
    String? activeBranchId,
    Map<String, String> branchCurrencies = const {},
    String defaultAdminName = 'Admin',
    String defaultStaffName = 'Staff',
    String? localizedMonthName,
  }) {
    int totalPayoutFundUah = 0;
    int totalPayoutFundEur = 0;
    final Map<String, int> totalsByCurrency = {};
    final List<Map<String, dynamic>> staffPayouts = [];
    final normalizedActiveBranch = activeBranchId?.trim().toLowerCase();

    final Map<String, List<GroupClass>> targetMonthClassesByCoachKey = {};
    final Map<String, List<GroupClass>> unassignedTargetClassesByBranch = {};
    for (final c in allClasses) {
      final dt = c.branchStartTime;
      if (dt.year != targetMonth.year || dt.month != targetMonth.month) continue;
      final cBranch = (c.branchId.isEmpty ? 'kyiv' : c.branchId).toLowerCase();
      if (c.coachId.isNotEmpty) {
        (targetMonthClassesByCoachKey['$cBranch|${c.coachId}'] ??= []).add(c);
      } else if (c.coachName.isNotEmpty) {
        (unassignedTargetClassesByBranch[cBranch] ??= []).add(c);
      }
    }

    for (final doc in staffDocs) {
      final data = doc.data;
      if (data['aliasOf'] != null) continue;

      final roleRaw = (data['role'] as String?)?.toLowerCase() ?? '';
      final loginId = (data['loginId'] as String?) ?? '';
      final bool isAdmin = roleRaw == 'admin' ||
          roleRaw == 'administrator' ||
          loginId.toLowerCase() == 'admin';
      final role = isAdmin ? 'admin' : 'coach';
      final name = (data['name'] as String?) ??
          (isAdmin ? defaultAdminName : defaultStaffName);
      final phone = (data['phone'] as String?) ?? '';

      final explicitBranchId = (data['branchId'] as String?)?.toLowerCase();
      final branchIds = (data['branchIds'] as List?)
              ?.map((e) => e.toString().toLowerCase())
              .toList() ??
          [];
      final staffBranchId = resolveStaffBranchId(
        explicitBranchId: explicitBranchId,
        loginId: loginId,
        name: name,
      );

      if (!isAllLocations && normalizedActiveBranch != null) {
        final matchesBranch = staffBranchId == normalizedActiveBranch ||
            (explicitBranchId != null &&
                explicitBranchId == normalizedActiveBranch) ||
            branchIds.contains(normalizedActiveBranch);
        if (!matchesBranch) continue;
      }

      final isViennaStaff = staffBranchId == 'vienna';
      final staffCurrency = (data['currency'] as String?)?.trim().isNotEmpty == true
          ? (data['currency'] as String).trim()
          : defaultCurrencyForBranch(staffBranchId, branchCurrencies);
      final defaults = defaultRatesForCurrency(
        isViennaStaff ? '€' : staffCurrency,
      );

      final avatarUrl = (data['avatarUrl'] as String?) ??
          (isAdmin
              ? 'https://ui-avatars.com/api/?name=Admin&background=db2777&color=ffffff'
              : 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=db2777&color=ffffff');

      final rateGroup =
          (data['rateGroup'] as num?)?.toInt() ?? defaults.rateGroup;
      final rateIndividual =
          (data['rateIndividual'] as num?)?.toInt() ?? defaults.rateIndividual;
      final rateSplit =
          (data['rateSplit'] as num?)?.toInt() ?? defaults.rateSplit;
      final adminSalary =
          (data['adminSalary'] as num?)?.toInt() ?? defaults.adminSalary;

      final isEurCurrency =
          isViennaStaff || staffCurrency == '€' || staffCurrency.toUpperCase() == 'EUR';
      final isUahCurrency =
          !isEurCurrency && (staffCurrency == '₴' || staffCurrency.toUpperCase() == 'UAH');

      if (role == 'admin') {
        totalsByCurrency[staffCurrency] =
            (totalsByCurrency[staffCurrency] ?? 0) + adminSalary;
        if (isEurCurrency) {
          totalPayoutFundEur += adminSalary;
        } else if (isUahCurrency) {
          totalPayoutFundUah += adminSalary;
        }
        staffPayouts.add({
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
          'earnedSum': adminSalary,
          'conductedTotal': 0,
          'conductedG': 0,
          'conductedI': 0,
          'conductedS': 0,
        });
      } else {
        final byId =
            targetMonthClassesByCoachKey['$staffBranchId|${doc.id}'] ?? const <GroupClass>[];
        final unassignedPool =
            unassignedTargetClassesByBranch[staffBranchId] ?? const <GroupClass>[];
        final nameLower = name.toLowerCase();
        final coachClasses = unassignedPool.isEmpty
            ? byId
            : <GroupClass>[
                ...byId,
                for (final c in unassignedPool)
                  if (c.coachName.toLowerCase().contains(nameLower) ||
                      nameLower.contains(c.coachName.toLowerCase()))
                    c,
              ];

        int conductedG = 0;
        int conductedI = 0;
        int conductedS = 0;

        for (final c in coachClasses) {
          if (c.attendedChildIds.isEmpty) continue;
          if (isSplitClass(c)) {
            conductedS++;
          } else if (isIndividualClass(c)) {
            conductedI++;
          } else {
            conductedG++;
          }
        }

        final conductedTotal = conductedG + conductedI + conductedS;
        final earnedSum = (conductedG * rateGroup) +
            (conductedI * rateIndividual) +
            (conductedS * rateSplit);

        totalsByCurrency[staffCurrency] =
            (totalsByCurrency[staffCurrency] ?? 0) + earnedSum;
        if (isEurCurrency) {
          totalPayoutFundEur += earnedSum;
        } else if (isUahCurrency) {
          totalPayoutFundUah += earnedSum;
        }

        staffPayouts.add({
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
          'conductedTotal': conductedTotal,
          'conductedG': conductedG,
          'conductedI': conductedI,
          'conductedS': conductedS,
        });
      }
    }

    final Map<String, String> paidStaffPayoutDocIds = {};
    for (final doc in payoutHistoryDocs) {
      final d = doc.data;
      final docPeriod = d['period'] as String? ?? '';
      final docPeriodKey = d['periodKey'] as String?;
      if (matchesPeriod(
        docPeriod,
        targetMonth,
        docPeriodKey: docPeriodKey,
        localizedMonthName: localizedMonthName,
      )) {
        final sId = (d['staffId'] as String?)?.trim() ?? '';
        final sName = (d['staffName'] as String?)?.toLowerCase().trim() ?? '';
        final docBranch =
            ((d['branchId'] as String?)?.trim().toLowerCase() ?? 'kyiv');
        if (sId.isNotEmpty) {
          paidStaffPayoutDocIds['id:$sId'] = doc.id;
        } else if (sName.isNotEmpty) {
          paidStaffPayoutDocIds['name:$docBranch:$sName'] = doc.id;
        }
      }
    }

    int remainingFundUah = 0;
    int remainingFundEur = 0;
    final Map<String, int> remainingByCurrency = {};
    int unpaidCount = 0;

    for (final item in staffPayouts) {
      final sId = (item['id'] as String? ?? '').trim();
      final sNameLower = (item['name'] as String? ?? '').toLowerCase().trim();
      final sBranch = (item['branchId'] as String? ?? 'kyiv').toLowerCase();
      final idKey = 'id:$sId';
      final legacyNameKey = 'name:$sBranch:$sNameLower';
      final isPaid =
          (sId.isNotEmpty && paidStaffPayoutDocIds.containsKey(idKey)) ||
              paidStaffPayoutDocIds.containsKey(legacyNameKey);
      final payoutDocId =
          (sId.isNotEmpty ? paidStaffPayoutDocIds[idKey] : null) ??
              paidStaffPayoutDocIds[legacyNameKey];
      item['isPaid'] = isPaid;
      item['payoutDocId'] = payoutDocId;

      if (!isPaid) {
        unpaidCount++;
        final amount = item['earnedSum'] as int;
        final cur = item['currency'] as String? ??
            defaultCurrencyForBranch(sBranch, branchCurrencies);
        remainingByCurrency[cur] = (remainingByCurrency[cur] ?? 0) + amount;
        if (cur == '€' || cur.toUpperCase() == 'EUR') {
          remainingFundEur += amount;
        } else if (cur == '₴' || cur.toUpperCase() == 'UAH') {
          remainingFundUah += amount;
        }
      }
    }

    return MonthlyPayrollSummary(
      staffPayouts: staffPayouts,
      totalPayoutFundUah: totalPayoutFundUah,
      totalPayoutFundEur: totalPayoutFundEur,
      remainingFundUah: remainingFundUah,
      remainingFundEur: remainingFundEur,
      totalsByCurrency: totalsByCurrency,
      remainingByCurrency: remainingByCurrency,
      unpaidCount: unpaidCount,
      paidStaffPayoutDocIds: paidStaffPayoutDocIds,
    );
  }
}

