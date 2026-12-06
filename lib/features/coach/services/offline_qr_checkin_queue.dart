import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';

typedef ConnectivityProbe = Future<bool> Function();

final qrConnectivityProbeProvider = Provider<ConnectivityProbe>((ref) {
  return defaultQrConnectivityProbe;
});

Future<bool> defaultQrConnectivityProbe() async {
  if (Firebase.apps.isEmpty) return false;
  try {
    await FirebaseFirestore.instance
        .collection('branches')
        .limit(1)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(milliseconds: 900));
    return true;
  } catch (_) {
    return false;
  }
}

bool isTransientQrNetworkError(Object error) {
  if (error is TimeoutException) return true;
  if (error is FirebaseException) {
    const transientCodes = <String>{
      'unavailable',
      'deadline-exceeded',
      'network-request-failed',
      'unknown',
    };
    if (transientCodes.contains(error.code)) return true;
  }
  final msg = error.toString().toLowerCase();
  return msg.contains('socketexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('network is unreachable') ||
      msg.contains('connection closed') ||
      msg.contains('connection refused') ||
      msg.contains('timed out');
}

@immutable
class PendingQrCheckInEntry {
  final String idempotencyKey;
  final String subId;
  final String userId;
  final String attendeeId;
  final String studentName;
  final String? subServiceName;
  final String classId;
  final String classTitle;
  final String branchId;
  final String dateKey;
  final String code;
  final int passesDeducted;
  final String createdAtIso;
  final int attempts;

  const PendingQrCheckInEntry({
    required this.idempotencyKey,
    required this.subId,
    required this.userId,
    required this.attendeeId,
    required this.studentName,
    this.subServiceName,
    required this.classId,
    required this.classTitle,
    required this.branchId,
    required this.dateKey,
    required this.code,
    required this.passesDeducted,
    required this.createdAtIso,
    this.attempts = 0,
  });

  static String buildIdempotencyKey({
    required String subId,
    required String classId,
    required DateTime date,
  }) {
    final dateKey = DateFormat('yyyyMMdd').format(date);
    return 'checkIn_${subId}_${classId}_$dateKey';
  }

  PendingQrCheckInEntry copyWith({int? attempts}) {
    return PendingQrCheckInEntry(
      idempotencyKey: idempotencyKey,
      subId: subId,
      userId: userId,
      attendeeId: attendeeId,
      studentName: studentName,
      subServiceName: subServiceName,
      classId: classId,
      classTitle: classTitle,
      branchId: branchId,
      dateKey: dateKey,
      code: code,
      passesDeducted: passesDeducted,
      createdAtIso: createdAtIso,
      attempts: attempts ?? this.attempts,
    );
  }

  Map<String, dynamic> toJson() => {
    'idempotencyKey': idempotencyKey,
    'subId': subId,
    'userId': userId,
    'attendeeId': attendeeId,
    'studentName': studentName,
    if (subServiceName != null) 'subServiceName': subServiceName,
    'classId': classId,
    'classTitle': classTitle,
    'branchId': branchId,
    'dateKey': dateKey,
    'code': code,
    'passesDeducted': passesDeducted,
    'createdAtIso': createdAtIso,
    'attempts': attempts,
  };

  factory PendingQrCheckInEntry.fromJson(Map<String, dynamic> json) {
    return PendingQrCheckInEntry(
      idempotencyKey: (json['idempotencyKey'] as String?) ?? '',
      subId: (json['subId'] as String?) ?? '',
      userId: (json['userId'] as String?) ?? '',
      attendeeId: (json['attendeeId'] as String?) ?? '',
      studentName: (json['studentName'] as String?) ?? '',
      subServiceName: json['subServiceName'] as String?,
      classId: (json['classId'] as String?) ?? '',
      classTitle: (json['classTitle'] as String?) ?? '',
      branchId: (json['branchId'] as String?) ?? '',
      dateKey: (json['dateKey'] as String?) ?? '',
      code: (json['code'] as String?) ?? '',
      passesDeducted: (json['passesDeducted'] as num?)?.toInt() ?? 0,
      createdAtIso: (json['createdAtIso'] as String?) ?? '',
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class OfflineQrCheckInState {
  final bool isOnline;
  final bool isSyncing;
  final List<PendingQrCheckInEntry> pendingEntries;

  const OfflineQrCheckInState({
    this.isOnline = true,
    this.isSyncing = false,
    this.pendingEntries = const <PendingQrCheckInEntry>[],
  });

  int get pendingCount => pendingEntries.length;

  OfflineQrCheckInState copyWith({
    bool? isOnline,
    bool? isSyncing,
    List<PendingQrCheckInEntry>? pendingEntries,
  }) {
    return OfflineQrCheckInState(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingEntries: pendingEntries ?? this.pendingEntries,
    );
  }
}

final offlineQrCheckInControllerProvider =
    NotifierProvider<OfflineQrCheckInController, OfflineQrCheckInState>(
      OfflineQrCheckInController.new,
    );

class OfflineQrCheckInController extends Notifier<OfflineQrCheckInState> {
  static const String prefsKey = 'offline_qr_checkins_v1';

  @override
  OfflineQrCheckInState build() {
    final entries = _loadFromPrefs();
    return OfflineQrCheckInState(
      isOnline: Firebase.apps.isNotEmpty,
      isSyncing: false,
      pendingEntries: entries,
    );
  }

  List<PendingQrCheckInEntry> _loadFromPrefs() {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return const <PendingQrCheckInEntry>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <PendingQrCheckInEntry>[];
      return decoded
          .whereType<Map>()
          .map(
            (m) => PendingQrCheckInEntry.fromJson(Map<String, dynamic>.from(m)),
          )
          .where((e) => e.idempotencyKey.isNotEmpty && e.subId.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('Failed to load offline QR check-in queue: $e');
      return const <PendingQrCheckInEntry>[];
    }
  }

  Future<void> _persist(List<PendingQrCheckInEntry> entries) async {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      await prefs.setString(
        prefsKey,
        jsonEncode(entries.map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Failed to persist offline QR check-in queue: $e');
    }
  }

  int pendingDeductionsForSub(String subId) {
    var total = 0;
    for (final entry in state.pendingEntries) {
      if (entry.subId == subId) total += entry.passesDeducted;
    }
    return total;
  }

  void markOffline() {
    if (state.isOnline) {
      state = state.copyWith(isOnline: false);
    }
  }

  void markOnline() {
    if (!state.isOnline) {
      state = state.copyWith(isOnline: true);
    }
  }

  Future<int> refreshConnectivityAndSync({
    Future<bool> Function(PendingQrCheckInEntry)? customExecutor,
  }) async {
    final probe = ref.read(qrConnectivityProbeProvider);
    final online = await probe();
    state = state.copyWith(isOnline: online);
    if (online && state.pendingEntries.isNotEmpty) {
      return flushPendingCheckIns(customExecutor: customExecutor);
    }
    return 0;
  }

  QrCheckInEvaluation evaluateAndEnqueueOffline({
    required Subscription sub,
    required GroupClass targetClass,
    required String initialAttendeeId,
    required String initialStudentName,
    required String code,
    Map<String, String> familyChildrenById = const {},
  }) {
    final dateKey = DateFormat('yyyyMMdd').format(targetClass.branchStartTime);
    final idempotencyKey = PendingQrCheckInEntry.buildIdempotencyKey(
      subId: sub.id,
      classId: targetClass.id,
      date: targetClass.branchStartTime,
    );

    final alreadyQueuedExact = state.pendingEntries.any(
      (e) => e.idempotencyKey == idempotencyKey,
    );

    final effectiveEnrolled = List<String>.from(targetClass.enrolledChildIds);
    final effectiveAttended = List<String>.from(targetClass.attendedChildIds);
    final effectiveBooked = <String, String>{};

    for (final entry in state.pendingEntries) {
      if (entry.classId != targetClass.id) continue;
      if (!effectiveEnrolled.contains(entry.attendeeId)) {
        effectiveEnrolled.add(entry.attendeeId);
      }
      if (!effectiveAttended.contains(entry.attendeeId)) {
        effectiveAttended.add(entry.attendeeId);
      }
      effectiveBooked[entry.attendeeId] = entry.subId;
    }

    final queuedDeductions = pendingDeductionsForSub(sub.id);
    final effectiveRemaining = (sub.remainingClasses - queuedDeductions).clamp(
      0,
      sub.totalClasses > 0 ? sub.totalClasses : 9999,
    );

    if (alreadyQueuedExact) {
      if (!effectiveEnrolled.contains(initialAttendeeId)) {
        effectiveEnrolled.add(initialAttendeeId);
      }
      if (!effectiveAttended.contains(initialAttendeeId)) {
        effectiveAttended.add(initialAttendeeId);
      }
    }

    final evaluation = ScheduleDomainEngine.evaluateQrCheckIn(
      targetClass: targetClass,
      subscription: sub,
      liveRemainingClasses: effectiveRemaining,
      liveIsSubActive: sub.isActive && !sub.pendingApproval && effectiveRemaining > 0,
      initialAttendeeId: initialAttendeeId,
      initialStudentName: initialStudentName,
      liveEnrolledChildIds: effectiveEnrolled,
      liveAttendedChildIds: effectiveAttended,
      liveBookedSubscriptions: effectiveBooked,
      familyChildrenById: familyChildrenById,
      livePendingApproval: sub.pendingApproval,
    );

    if (evaluation.result.status != QrCheckInStatus.success) {
      return evaluation;
    }

    final entry = PendingQrCheckInEntry(
      idempotencyKey: idempotencyKey,
      subId: sub.id,
      userId: sub.userId,
      attendeeId: evaluation.resolvedAttendeeId,
      studentName: evaluation.resolvedStudentName,
      subServiceName: sub.serviceName,
      classId: targetClass.id,
      classTitle: targetClass.title,
      branchId: targetClass.branchId,
      dateKey: dateKey,
      code: code,
      passesDeducted: evaluation.passesDeducted,
      createdAtIso: DateTime.now().toIso8601String(),
    );

    final nextQueue = List<PendingQrCheckInEntry>.from(state.pendingEntries);
    if (!nextQueue.any((e) => e.idempotencyKey == idempotencyKey)) {
      nextQueue.add(entry);
      state = state.copyWith(isOnline: false, pendingEntries: nextQueue);
      unawaited(_persist(nextQueue));
    }

    final rawRes = evaluation.result;
    final offlineResult = QrCheckInResult(
      status: rawRes.status,
      message: rawRes.message,
      studentName: rawRes.studentName,
      serviceName: rawRes.serviceName,
      subServiceName: rawRes.subServiceName,
      classTitle: rawRes.classTitle,
      remainingClasses: rawRes.remainingClasses,
      subId: sub.id,
      queuedOffline: true,
      idempotencyKey: idempotencyKey,
    );

    return QrCheckInEvaluation(
      result: offlineResult,
      shouldUpdateClass: evaluation.shouldUpdateClass,
      shouldUpdateSubscription: evaluation.shouldUpdateSubscription,
      resolvedAttendeeId: evaluation.resolvedAttendeeId,
      resolvedStudentName: evaluation.resolvedStudentName,
      updatedEnrolledChildIds: evaluation.updatedEnrolledChildIds,
      updatedAttendedChildIds: evaluation.updatedAttendedChildIds,
      updatedBookedSubscriptions: evaluation.updatedBookedSubscriptions,
      updatedRemainingClasses: evaluation.updatedRemainingClasses,
      updatedIsSubActive: evaluation.updatedIsSubActive,
      passesDeducted: evaluation.passesDeducted,
    );
  }

  Future<int> flushPendingCheckIns({
    Future<bool> Function(PendingQrCheckInEntry)? customExecutor,
  }) async {
    if (state.isSyncing || state.pendingEntries.isEmpty) return 0;
    if (customExecutor == null && Firebase.apps.isEmpty) return 0;

    state = state.copyWith(isSyncing: true);
    final snapshot = List<PendingQrCheckInEntry>.from(state.pendingEntries);
    final remaining = <PendingQrCheckInEntry>[];
    var syncedCount = 0;

    for (final entry in snapshot) {
      try {
        final ok = customExecutor != null
            ? await customExecutor(entry)
            : await _flushEntryToFirestore(entry);
        if (ok) {
          syncedCount++;
        } else {
          remaining.add(entry.copyWith(attempts: entry.attempts + 1));
        }
      } catch (e) {
        if (isTransientQrNetworkError(e)) {
          remaining.add(entry.copyWith(attempts: entry.attempts + 1));
          state = state.copyWith(isOnline: false);
        } else {
          debugPrint('Terminal error syncing offline QR entry ${entry.idempotencyKey}: $e');
        }
      }
    }

    await _persist(remaining);
    state = state.copyWith(
      isSyncing: false,
      isOnline: remaining.isEmpty || syncedCount > 0 ? true : state.isOnline,
      pendingEntries: remaining,
    );
    return syncedCount;
  }

  Future<bool> _flushEntryToFirestore(PendingQrCheckInEntry entry) async {
    final classRef = FirebaseFirestore.instance.collection('classes').doc(entry.classId);
    final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(entry.subId);

    var terminalDone = false;
    await FirebaseFirestore.instance
        .runTransaction((transaction) async {
          final classSnap = await transaction.get(classRef);
          final subSnap = await transaction.get(subRef);

          if (!classSnap.exists || !subSnap.exists) {
            terminalDone = true;
            return;
          }

          final classData = Map<String, dynamic>.from(classSnap.data() ?? {});
          final subData = Map<String, dynamic>.from(subSnap.data() ?? {});
          subData['id'] = subSnap.id;
          if (subData['expiryDate'] is Timestamp) {
            subData['expiryDate'] = (subData['expiryDate'] as Timestamp)
                .toDate()
                .toIso8601String();
          }

          classData['id'] = classSnap.id;
          if (classData['startTime'] is Timestamp) {
            classData['startTime'] = (classData['startTime'] as Timestamp)
                .toDate()
                .toIso8601String();
          }
          if (classData['endTime'] is Timestamp) {
            classData['endTime'] = (classData['endTime'] as Timestamp)
                .toDate()
                .toIso8601String();
          }

          final groupClass = GroupClass.fromJson(classData);
          final subscription = Subscription.fromJson(subData);
          final liveEnrolled = List<String>.from(
            (classData['enrolledChildIds'] as List?) ?? [],
          );
          final liveAttended = List<String>.from(
            (classData['attendedChildIds'] as List?) ?? [],
          );
          final rawBooked = (classData['bookedSubscriptions'] as Map?) ?? {};
          final liveBooked = <String, String>{
            for (final kv in rawBooked.entries) kv.key.toString(): kv.value.toString(),
          };

          final eval = ScheduleDomainEngine.evaluateQrCheckIn(
            targetClass: groupClass,
            subscription: subscription,
            liveRemainingClasses: subscription.remainingClasses,
            liveIsSubActive: subscription.isActive && !subscription.pendingApproval,
            initialAttendeeId: entry.attendeeId,
            initialStudentName: entry.studentName,
            liveEnrolledChildIds: liveEnrolled,
            liveAttendedChildIds: liveAttended,
            liveBookedSubscriptions: liveBooked,
            maxCapacityOverride:
                (classData['maxCapacity'] as int?) ?? groupClass.maxCapacity,
            livePendingApproval: subscription.pendingApproval,
          );

          if (eval.shouldUpdateSubscription) {
            transaction.update(subRef, {
              'remainingClasses': eval.updatedRemainingClasses,
              'isActive': eval.updatedIsSubActive,
              'lastCheckInKey': entry.idempotencyKey,
            });
          }
          if (eval.shouldUpdateClass) {
            transaction.update(classRef, {
              'enrolledChildIds': eval.updatedEnrolledChildIds,
              'attendedChildIds': eval.updatedAttendedChildIds,
              'bookedSubscriptions': eval.updatedBookedSubscriptions,
            });
          }
          terminalDone = true;
        })
        .timeout(const Duration(seconds: 3));

    return terminalDone;
  }
}
