import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

part 'group_class.freezed.dart';
part 'group_class.g.dart';

@freezed
abstract class GroupClass with _$GroupClass {
  const factory GroupClass({
    required String id,
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String coachId,
    required String coachName,
    required int maxCapacity,
    @Default([]) List<String> enrolledChildIds,
    @Default([]) List<String> attendedChildIds,
    required String category, // 'Плавання', 'Стрибки' etc.
    @Default('') String lane, // 'Доріжка 3' etc.
    @Default('cityswim') String organizationId,
    @Default('kyiv') String branchId,
    @Default('Europe/Kyiv') String timezone,
    @Default('kyiv_main') String locationId,
    @Default('pool_25m') String poolId,
  }) = _GroupClass;

  factory GroupClass.fromJson(Map<String, dynamic> json) => _$GroupClassFromJson(
        _normalizeJson(json),
      );

  static Map<String, dynamic> _normalizeJson(Map<String, dynamic> json) {
    final copy = Map<String, dynamic>.from(json);
    copy['id'] = copy['id']?.toString() ?? '';
    copy['title'] = (copy['title'] != null && copy['title'].toString().trim().isNotEmpty)
        ? copy['title'].toString()
        : (copy['category']?.toString() ?? 'Тренування');
    copy['coachId'] = copy['coachId']?.toString() ?? '';
    copy['coachName'] = (copy['coachName'] != null && copy['coachName'].toString().trim().isNotEmpty)
        ? copy['coachName'].toString()
        : 'Тренер';
    copy['category'] = (copy['category'] != null && copy['category'].toString().trim().isNotEmpty)
        ? copy['category'].toString()
        : 'Плавання';
    copy['maxCapacity'] = (copy['maxCapacity'] is num)
        ? (copy['maxCapacity'] as num).toInt()
        : (int.tryParse(copy['maxCapacity']?.toString() ?? '') ?? 8);

    final effectiveBranchOrTz = (copy['timezone'] != null && copy['timezone'].toString().trim().isNotEmpty)
        ? copy['timezone'].toString().trim()
        : (copy['branchId'] != null && copy['branchId'].toString().trim().isNotEmpty
            ? copy['branchId'].toString().trim()
            : 'kyiv');

    final parsedStartUtc = GroupClassDateCodec.parseUtc(
      copy['startTime'],
      branchOrTimezone: effectiveBranchOrTz,
      fallback: DateTime.now().toUtc(),
    );
    copy['startTime'] = parsedStartUtc.toIso8601String();

    final parsedEndUtc = GroupClassDateCodec.parseUtc(
      copy['endTime'],
      branchOrTimezone: effectiveBranchOrTz,
      fallback: parsedStartUtc.add(const Duration(minutes: 45)),
    );
    copy['endTime'] = parsedEndUtc.toIso8601String();

    if (copy['enrolledChildIds'] is List) {
      copy['enrolledChildIds'] = (copy['enrolledChildIds'] as List)
          .where((e) => e != null)
          .map((e) => e.toString())
          .toList();
    } else {
      copy['enrolledChildIds'] = const <String>[];
    }

    if (copy['attendedChildIds'] is List) {
      copy['attendedChildIds'] = (copy['attendedChildIds'] as List)
          .where((e) => e != null)
          .map((e) => e.toString())
          .toList();
    } else {
      copy['attendedChildIds'] = const <String>[];
    }

    return copy;
  }
}

extension GroupClassAudienceX on GroupClass {
  bool get isSplit {
    final t = title.toLowerCase();
    return t.contains('спліт') || t.contains('split');
  }

  bool get isChildOnly {
    if (isSplit || isAdultOnly) return false;
    final t = title.toLowerCase();
    final c = category.toLowerCase();
    final range = ageRange;
    return t.contains('діт') ||
        t.contains('дит') ||
        t.contains('молодш') ||
        t.contains('малюк') ||
        t.contains('junior') ||
        t.contains('kids') ||
        t.contains('child') ||
        t.contains('kinder') ||
        t.contains('jugend') ||
        t.contains('підлітк') ||
        t.contains('юніор') ||
        c.contains('діт') ||
        c.contains('дит') ||
        c.contains('молодш') ||
        c.contains('junior') ||
        c.contains('kinder') ||
        c.contains('jugend') ||
        (range != null && range.$2 <= 15);
  }

  bool get isAdultOnly {
    if (isSplit) return false;
    final t = title.toLowerCase();
    final c = category.toLowerCase();
    return t.contains('доросл') ||
        t.contains('adult') ||
        t.contains('аква') ||
        c.contains('доросл') ||
        c.contains('adult') ||
        c.contains('аква');
  }

  bool get isIndividual {
    if (isSplit) return false;
    final t = title.toLowerCase();
    final c = category.toLowerCase();
    return t.contains('індивідуал') ||
        t.contains('индивидуал') ||
        t.contains('individual') ||
        t.contains('einzelunterricht') ||
        t.contains('персон') ||
        c.contains('індивідуал') ||
        c.contains('индивидуал') ||
        c.contains('individual') ||
        c.contains('einzelunterricht') ||
        maxCapacity <= 1;
  }

  bool get isGroup => !isSplit && !isIndividual;

  bool get isUniversal => !isChildOnly && !isAdultOnly;

  (int, int)? get ageRange => parseAgeRange(title) ?? parseAgeRange(category);

  bool isAgeCompatible(int? age) {
    if (age == null) return true;
    final range = ageRange;
    // До 5 років включно — дозволені персональні дитячі заняття або молодші групи
    // з явно вказаним віком (напр. "Молодша група 3-4р", "5-8р").
    if (age <= 5) {
      if (range != null && range.$1 <= 5 && isChildOnly && !isSplit) {
        return age >= range.$1 && age <= range.$2;
      }
      return isIndividual && isChildOnly;
    }
    // З 16 років — дорослий! Заборонено запис у дитячі групи (потрібен окремий дорослий акаунт)
    if (age >= 16 && isChildOnly) {
      return false;
    }
    // Для дорослих занять — вік від 16 років
    if (age < 16 && isAdultOnly) {
      return false;
    }
    // Від 6 років дозволено індивідуально, в групах та спліт (за діапазоном віку)
    if (range == null) return true;
    return age >= range.$1 && age <= range.$2;
  }

  String localizedTitle(String langCode) {
    final code = langCode.trim().toLowerCase();
    final trimmed = title.trim();
    if (trimmed.isEmpty) return localizedCategory(code);

    final lower = trimmed.toLowerCase();
    if (trimmed == 'Плавання для дорослих' || lower == 'групові тренування для дорослих' || lower == 'доросла група') {
      switch (code) {
        case 'en':
          return 'Adult Swimming';
        case 'de':
          return 'Erwachsenenschwimmen';
        case 'ru':
          return 'Плавание для взрослых';
        default:
          return 'Плавання для дорослих';
      }
    }
    if (trimmed == 'Дитяча група' || trimmed == 'Дитяче плавання') {
      switch (code) {
        case 'en':
          return 'Kids Group';
        case 'de':
          return 'Kindergruppe';
        case 'ru':
          return 'Детская группа';
        default:
          return trimmed;
      }
    }
    if (trimmed == 'Спліт-тренування (2 особи)' || lower == 'спліт-тренування' || lower == 'спліт') {
      switch (code) {
        case 'en':
          return 'Split Training (2 people)';
        case 'de':
          return 'Split-Training (2 Personen)';
        case 'ru':
          return 'Сплит-тренировка (2 чел.)';
        default:
          return 'Спліт-тренування (2 особи)';
      }
    }
    if (lower == 'індивідуальне тренування' || lower == 'індивідуальне заняття' || lower == 'персональне тренування') {
      switch (code) {
        case 'en':
          return 'Individual Training';
        case 'de':
          return 'Einzeltraining';
        case 'ru':
          return 'Индивидуальная тренировка';
        default:
          return 'Індивідуальне тренування';
      }
    }
    if (lower == 'аквааеробіка') {
      switch (code) {
        case 'en':
          return 'Aqua Aerobics';
        case 'de':
          return 'Wassergymnastik';
        case 'ru':
          return 'Аквааэробика';
        default:
          return 'Аквааеробіка';
      }
    }
    if (lower == 'стрибки') {
      switch (code) {
        case 'en':
          return 'Diving';
        case 'de':
          return 'Wasserspringen';
        case 'ru':
          return 'Прыжки в воду';
        default:
          return 'Стрибки';
      }
    }
    if (lower == 'тренування' || lower == 'плавання') {
      switch (code) {
        case 'en':
          return 'Swimming';
        case 'de':
          return 'Schwimmen';
        case 'ru':
          return 'Плавание';
        default:
          return trimmed;
      }
    }
    final range = parseAgeRange(trimmed);
    if (range != null && isChildOnly && isGroup) {
      switch (code) {
        case 'en':
          return 'Kids Group (${range.$1}-${range.$2} yrs)';
        case 'de':
          return 'Kindergruppe (${range.$1}-${range.$2} J.)';
        case 'ru':
          return 'Детская группа (${range.$1}-${range.$2} лет)';
        default:
          return trimmed;
      }
    }
    return title;
  }

  String localizedCategory(String langCode) {
    final code = langCode.trim().toLowerCase();
    final lower = category.trim().toLowerCase();
    if (lower.contains('аква')) {
      switch (code) {
        case 'en':
          return 'Aqua Aerobics';
        case 'de':
          return 'Wassergymnastik';
        case 'ru':
          return 'Аквааэробика';
        default:
          return 'Аквааеробіка';
      }
    }
    if (lower.contains('стриб')) {
      switch (code) {
        case 'en':
          return 'Diving';
        case 'de':
          return 'Wasserspringen';
        case 'ru':
          return 'Прыжки в воду';
        default:
          return 'Стрибки';
      }
    }
    if (lower.contains('спліт') || lower.contains('split')) {
      switch (code) {
        case 'en':
          return 'Split';
        case 'de':
          return 'Split';
        case 'ru':
          return 'Сплит';
        default:
          return 'Спліт';
      }
    }
    switch (code) {
      case 'en':
        return 'Swimming';
      case 'de':
        return 'Schwimmen';
      case 'ru':
        return 'Плавание';
      default:
        return category.isNotEmpty ? category : 'Плавання';
    }
  }
}

(int, int)? parseAgeRange(String text) {
  final match = RegExp(r'(\d+)(?:\s*[-–]\s*\d+)*\s*[-–]\s*(\d+)', caseSensitive: false).firstMatch(text);
  if (match != null) {
    final min = int.tryParse(match.group(1)!);
    final max = int.tryParse(match.group(2)!);
    if (min != null && max != null && min >= 1 && max >= min && max <= 99) {
      return (min, max);
    }
  }
  return null;
}

bool isServiceAgeCompatible(String title, int? age) {
  if (age == null) return true;
  final lower = title.toLowerCase();
  final isIndividual = lower.contains('індивідуал') || lower.contains('персон') || lower.contains('individual');
  final isSplit = lower.contains('спліт') || lower.contains('split');
  final isAdult = lower.contains('доросла') || lower.contains('дорослих') || lower.contains('adult');
  final isChild = lower.contains('діт') || lower.contains('дит') || lower.contains('junior') || lower.contains('kids') || lower.contains('підлітк');

  // До 5 років включно — дозволені лише персональні індивідуальні заняття/абонементи для дітей
  if (age <= 5) {
    return isIndividual && !isSplit && !isAdult;
  }
  // З 16 років — дорослий
  if (age >= 16 && isChild) {
    return false;
  }
  if (age < 16 && isAdult) {
    return false;
  }

  // Від 6 років
  final range = parseAgeRange(title);
  if (range == null) return true;
  return age >= range.$1 && age <= range.$2;
}

extension GroupClassTimezoneX on GroupClass {
  /// Місцевий час початку тренування за часовим поясом філії
  DateTime get branchStartTime =>
      BranchTimezoneHelper.toBranchLocalTime(startTime, timezone.isNotEmpty ? timezone : branchId);

  /// Місцевий час завершення тренування за часовим поясом філії
  DateTime get branchEndTime =>
      BranchTimezoneHelper.toBranchLocalTime(endTime, timezone.isNotEmpty ? timezone : branchId);

  /// Форматований час початку тренування у часовому поясі філії (HH:mm)
  String formatBranchTime({String pattern = 'HH:mm'}) {
    return BranchTimezoneHelper.formatTime(startTime,
        branchId: timezone.isNotEmpty ? timezone : branchId, pattern: pattern);
  }

  /// Форматована дата тренування у часовому поясі філії (dd.MM.yyyy)
  String formatBranchDate({String pattern = 'dd.MM.yyyy'}) {
    return BranchTimezoneHelper.formatDate(startTime,
        branchId: timezone.isNotEmpty ? timezone : branchId, pattern: pattern);
  }

  /// Форматований інтервал часу тренування у часовому поясі філії (HH:mm - HH:mm)
  String formatBranchTimeRange({String pattern = 'HH:mm'}) {
    final start = BranchTimezoneHelper.formatTime(startTime,
        branchId: timezone.isNotEmpty ? timezone : branchId, pattern: pattern);
    final end = BranchTimezoneHelper.formatTime(endTime,
        branchId: timezone.isNotEmpty ? timezone : branchId, pattern: pattern);
    return '$start - $end';
  }
}

/// Єдиний кодек для нормалізації `classes.startTime` та `classes.endTime` у канонічний UTC ISO-8601 (`...Z`).
/// Підтримує читання `Timestamp`, `DateTime`, UTC ISO-рядків (`...Z` / `+HH:MM`) та legacy локальних ISO-рядків.
class GroupClassDateCodec {
  GroupClassDateCodec._();

  static final RegExp _explicitOffsetRegex = RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false);

  /// Перевірка, чи містить ISO-8601 рядок явну вказівку часового поясу (`Z` або `+02:00`).
  static bool hasExplicitTimezoneOffset(String iso) {
    return _explicitOffsetRegex.hasMatch(iso.trim());
  }

  /// Безпечний парсинг будь-якого представлення дати заняття у канонічний UTC `DateTime`.
  static DateTime parseUtc(
    dynamic raw, {
    String? branchOrTimezone,
    DateTime? fallback,
  }) {
    final effectiveTz = (branchOrTimezone != null && branchOrTimezone.trim().isNotEmpty)
        ? branchOrTimezone.trim()
        : 'kyiv';

    if (raw is Timestamp) {
      return raw.toDate().toUtc();
    }
    if (raw is DateTime) {
      return raw.isUtc ? raw : BranchTimezoneHelper.toUtc(raw, effectiveTz);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty) {
        final parsed = DateTime.tryParse(trimmed);
        if (parsed != null) {
          if (hasExplicitTimezoneOffset(trimmed) || parsed.isUtc) {
            return parsed.toUtc();
          }
          // Legacy naive local ISO string without 'Z' -> interpret in branch wall-clock timezone
          return BranchTimezoneHelper.toUtc(parsed, effectiveTz);
        }
      }
    }
    return (fallback ?? DateTime.now()).toUtc();
  }

  /// Перетворення `DateTime` у канонічний UTC ISO-8601 рядок (`...Z`) для збереження та діапазонних запитів у Firestore.
  static String toCanonicalUtcIso(DateTime dt, {String? branchOrTimezone}) {
    return parseUtc(dt, branchOrTimezone: branchOrTimezone).toIso8601String();
  }

  /// Підготовка `GroupClass` до запису у Firestore із гарантовано канонічними UTC ISO-8601 полями `startTime` / `endTime`.
  static Map<String, dynamic> toFirestoreMap(GroupClass groupClass) {
    final map = groupClass.toJson();
    final effectiveTz = groupClass.timezone.isNotEmpty ? groupClass.timezone : groupClass.branchId;
    map['startTime'] = toCanonicalUtcIso(groupClass.startTime, branchOrTimezone: effectiveTz);
    map['endTime'] = toCanonicalUtcIso(groupClass.endTime, branchOrTimezone: effectiveTz);
    return map;
  }
}

