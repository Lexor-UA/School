import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/schedule/models/class_conflict.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/recurring_schedule_generator.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

/// Handles Firestore batch operations for recurring series updates, duplicate class cleanup,
/// class deletion with refunds, and reschedule notifications.
class ScheduleSeriesAndCleanupService {
  const ScheduleSeriesAndCleanupService._();

  static Future<({List<String> deletedIds, int count})>
  cleanupDuplicateClassesInFirestore({
    Set<String>? allowedBranchIds,
  }) async {
    final firestore = FirebaseFirestore.instance;
    final snap = await firestore
        .collection('classes')
        .where(
          'startTime',
          isGreaterThanOrEqualTo: DateTime.now()
              .toUtc()
              .subtract(const Duration(days: 45))
              .toIso8601String(),
        )
        .get();

    final normalizedAllowed = allowedBranchIds
        ?.map((b) => b.trim().toLowerCase())
        .where((b) => b.isNotEmpty)
        .toSet();

    final List<GroupClass> parsed = [];
    for (final doc in snap.docs) {
      try {
        final data = Map<String, dynamic>.from(doc.data() as Map);
        data['id'] = doc.id;
        if (data['startTime'] is Timestamp) {
          data['startTime'] = (data['startTime'] as Timestamp)
              .toDate()
              .toIso8601String();
        }
        if (data['endTime'] is Timestamp) {
          data['endTime'] = (data['endTime'] as Timestamp)
              .toDate()
              .toIso8601String();
        }
        final gc = GroupClass.fromJson(data);
        if (normalizedAllowed != null && normalizedAllowed.isNotEmpty) {
          final docBranch =
              (gc.branchId.isEmpty ? 'kyiv' : gc.branchId).trim().toLowerCase();
          if (!normalizedAllowed.contains(docBranch)) {
            continue;
          }
        }
        parsed.add(gc);
      } catch (_) {}
    }

    final idsToDelete = ScheduleDomainEngine.findDuplicateClassIdsToCleanup(
      parsed,
    );
    if (idsToDelete.isEmpty) {
      return (deletedIds: const <String>[], count: 0);
    }

    const chunkSize = 400;
    for (int i = 0; i < idsToDelete.length; i += chunkSize) {
      final chunk = idsToDelete.sublist(
        i,
        (i + chunkSize > idsToDelete.length)
            ? idsToDelete.length
            : i + chunkSize,
      );
      final batch = firestore.batch();
      for (final id in chunk) {
        batch.delete(firestore.collection('classes').doc(id));
      }
      await batch.commit();
    }

    debugPrint(
      'Successfully cleaned up ${idsToDelete.length} duplicate classes.',
    );
    return (deletedIds: idsToDelete, count: idsToDelete.length);
  }

  static Future<List<GroupClass>?> updateClassSeriesInFirestore({
    required List<GroupClass> currentList,
    required String originalTitle,
    DateTime? originalStartTime,
    String? branchId,
    required String coachId,
    required String lane,
    required String newTitle,
    required String newCategory,
    required int newMaxCapacity,
    String? newCoachId,
    String? newCoachName,
    String? newLane,
    DateTime? newStartTime,
    DateTime? newEndTime,
    String? locationId,
    String? poolId,
  }) async {
    final matchingClasses = currentList.where((c) {
      final isBranchMatch =
          branchId == null || branchId.isEmpty || c.branchId == branchId;
      final isTitleMatch =
          c.title.trim().toLowerCase() == originalTitle.trim().toLowerCase();
      final isCoachMatch =
          coachId.isEmpty || coachId == 'unassigned' || c.coachId == coachId;
      final isLaneMatch = lane.isEmpty || c.lane == lane;
      final cLocal = c.branchStartTime;
      final origLocal = originalStartTime != null
          ? BranchTimezoneHelper.toBranchLocalTime(
              originalStartTime,
              c.branchId,
            )
          : null;
      final isTimeMatch =
          origLocal == null ||
          (cLocal.hour == origLocal.hour && cLocal.minute == origLocal.minute);
      final isDateMatch =
          origLocal == null ||
          !cLocal.isBefore(
            DateTime(origLocal.year, origLocal.month, origLocal.day),
          );
      return isBranchMatch &&
          isTitleMatch &&
          isCoachMatch &&
          isLaneMatch &&
          isTimeMatch &&
          isDateMatch;
    }).toList();

    if (matchingClasses.isEmpty) return null;

    final targetBranchId = (branchId != null && branchId.isNotEmpty)
        ? branchId
        : matchingClasses.first.branchId;

    if (newCoachId != null &&
        newCoachId.isNotEmpty &&
        newCoachId != 'unassigned') {
      try {
        final coachDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(newCoachId)
            .get();
        if (coachDoc.exists && coachDoc.data() != null) {
          final coachData = Map<String, dynamic>.from(coachDoc.data() as Map);
          coachData['id'] = coachDoc.id;
          final coachUser = AppUser.fromJson(coachData);
          final coachValidation =
              BranchDataIntegrityValidator.validateCoachAssignment(
                coach: coachUser,
                branchId: targetBranchId,
              );
          if (!coachValidation.isValid) {
            debugPrint(
              'Coach branch mismatch in updateClassSeries: ${coachValidation.errorMessage}',
            );
            return null;
          }
        }
      } catch (_) {}
    }

    final candidateIds = matchingClasses.map((m) => m.id).toSet();
    final nonMatchingClasses = currentList
        .where((c) => !candidateIds.contains(c.id))
        .toList();
    final Map<String, GroupClass> updatedById = {};

    final batch = FirebaseFirestore.instance.batch();
    for (final c in matchingClasses) {
      // Guard 1: Prevent shrinking series capacity below already enrolled participants
      if (newMaxCapacity <= 0 || c.enrolledChildIds.length > newMaxCapacity) {
        debugPrint(
          'Skipping series slot ${c.id}: enrolled (${c.enrolledChildIds.length}) > newMaxCapacity ($newMaxCapacity)',
        );
        continue;
      }

      final cLocal = c.branchStartTime;
      final newStartLocal = newStartTime != null
          ? BranchTimezoneHelper.toBranchLocalTime(newStartTime, c.branchId)
          : null;
      final newStart = newStartLocal != null
          ? BranchTimezoneHelper.toUtc(
              DateTime(
                cLocal.year,
                cLocal.month,
                cLocal.day,
                newStartLocal.hour,
                newStartLocal.minute,
              ),
              c.branchId,
            )
          : c.startTime;
      final duration = (newStartTime != null && newEndTime != null)
          ? newEndTime.difference(newStartTime)
          : c.endTime.difference(c.startTime);
      final newEnd = newStart.add(duration);

      final effectiveCoachId = (newCoachId != null && newCoachName != null)
          ? newCoachId
          : c.coachId;
      final effectiveCoachName = (newCoachId != null && newCoachName != null)
          ? newCoachName
          : c.coachName;
      final effectiveLane = newLane ?? c.lane;
      final effectiveLocationId = locationId ?? c.locationId;
      final effectivePoolId = poolId ?? c.poolId;

      // Guard 2: Check coach, lane, and participant conflicts against rest of schedule
      final slotConflict = RecurringScheduleGenerator.evaluateConflict(
        classes: [...nonMatchingClasses, ...updatedById.values],
        startTimeUtc: newStart,
        endTimeUtc: newEnd,
        branchId: c.branchId,
        locationId: effectiveLocationId,
        poolId: effectivePoolId,
        lane: effectiveLane,
        coachId: effectiveCoachId,
        excludeClassId: c.id,
        enrolledChildIds: c.enrolledChildIds,
      );
      if (slotConflict != null) {
        debugPrint(
          'Skipping series slot ${c.id} due to conflict: ${slotConflict.message}',
        );
        continue;
      }

      final docRef = FirebaseFirestore.instance.collection('classes').doc(c.id);
      final updates = <String, dynamic>{
        'title': newTitle,
        'category': newCategory,
        'maxCapacity': newMaxCapacity,
        'startTime': GroupClassDateCodec.toCanonicalUtcIso(
          newStart,
          branchOrTimezone: c.branchId,
        ),
        'endTime': GroupClassDateCodec.toCanonicalUtcIso(
          newEnd,
          branchOrTimezone: c.branchId,
        ),
      };
      if (newCoachId != null && newCoachName != null) {
        updates['coachId'] = newCoachId;
        updates['coachName'] = newCoachName;
      }
      if (newLane != null) {
        updates['lane'] = newLane;
      }
      if (locationId != null) {
        updates['locationId'] = locationId;
      }
      if (poolId != null) {
        updates['poolId'] = poolId;
      }
      batch.update(docRef, updates);

      updatedById[c.id] = c.copyWith(
        title: newTitle,
        category: newCategory,
        maxCapacity: newMaxCapacity,
        startTime: newStart,
        endTime: newEnd,
        coachId: effectiveCoachId,
        coachName: effectiveCoachName,
        lane: effectiveLane,
        locationId: effectiveLocationId,
        poolId: effectivePoolId,
      );
    }

    if (updatedById.isEmpty) return null;
    await batch.commit();

    return currentList.map((c) => updatedById[c.id] ?? c).toList();
  }

  static String _trSeries(String key, String fallback) {
    try {
      final translated = key.tr();
      if (translated.isEmpty || translated == key) return fallback;
      return translated;
    } catch (_) {
      return fallback;
    }
  }

  /// Validates whether [participantId] can be safely added to a future series slot [targetClass]
  /// without overbooking, format mismatch, coach/lane/participant collision, pending IBAN status,
  /// or subscription expiration before [targetClass.startTime].
  static ClassConflict? validateSeriesSlotEnrollment({
    required GroupClass targetClass,
    required List<GroupClass> existingClasses,
    required Subscription subscription,
    required String participantId,
    int alreadyAllocatedPasses = 0,
  }) {
    if (subscription.pendingApproval || !subscription.isActive) {
      return ClassConflict(
        type: ClassConflictType.subscriptionExpired,
        message: _trSeries(
          'schedule.series_sub_pending_or_inactive',
          'Абонемент очікує підтвердження оплати або неактивний.',
        ),
      );
    }
    if ((subscription.remainingClasses - alreadyAllocatedPasses) <= 0) {
      return ClassConflict(
        type: ClassConflictType.participantConflict,
        message: _trSeries(
          'schedule.series_insufficient_passes',
          'Недостатньо занять на абонементі для запису в серію.',
        ),
      );
    }
    if (subscription.expiryDate != null) {
      final exp = subscription.expiryDate!;
      final expLocal = exp.isUtc
          ? BranchTimezoneHelper.toBranchLocalTime(exp, targetClass.branchId)
          : exp;
      final endOfExpiryDay = DateTime(
        expLocal.year,
        expLocal.month,
        expLocal.day,
        23,
        59,
        59,
      );
      if (targetClass.branchStartTime.isAfter(endOfExpiryDay)) {
        return ClassConflict(
          type: ClassConflictType.subscriptionExpired,
          message: _trSeries(
            'schedule.series_sub_expires_before',
            'Термін дії абонемента спливає до дати заняття серії.',
          ),
        );
      }
    }
    if (targetClass.isSplit != subscription.isSplitSubscription ||
        (!targetClass.isSplit &&
            targetClass.isIndividual !=
                subscription.isIndividualSubscription)) {
      return ClassConflict(
        type: ClassConflictType.participantConflict,
        message: _trSeries(
          'schedule.series_incompatible_format',
          'Формат абонемента не відповідає типу тренування серії.',
        ),
      );
    }
    if (targetClass.enrolledChildIds.contains(participantId)) {
      return ClassConflict(
        type: ClassConflictType.participantConflict,
        message: _trSeries(
          'schedule.series_already_enrolled',
          'Учасник вже записаний на це заняття.',
        ),
      );
    }
    final effectiveCap = targetClass.isSplit
        ? (targetClass.maxCapacity < 2 ? targetClass.maxCapacity : 2)
        : (targetClass.isIndividual ? 1 : targetClass.maxCapacity);
    if (effectiveCap <= 0 ||
        targetClass.enrolledChildIds.length >= effectiveCap) {
      return ClassConflict(
        type: ClassConflictType.laneConflict,
        message: _trSeries(
          'schedule.series_no_free_spots',
          'У групі немає вільних місць на цю дату серії.',
        ),
      );
    }

    return RecurringScheduleGenerator.evaluateConflict(
      classes: existingClasses,
      startTimeUtc: targetClass.startTime,
      endTimeUtc: targetClass.endTime,
      branchId: targetClass.branchId,
      locationId: targetClass.locationId,
      poolId: targetClass.poolId,
      lane: targetClass.lane,
      coachId: targetClass.coachId,
      excludeClassId: targetClass.id,
      enrolledChildIds: [...targetClass.enrolledChildIds, participantId],
    );
  }

  static Future<void> notifyEnrolledClientsAboutChange({
    required String classId,
    required String title,
    required DateTime startTime,
    required String coachId,
    required String coachName,
    required List<String> enrolledChildIds,
  }) async {
    try {
      final Set<String> targetRecipientUserIds = {};
      for (final attId in enrolledChildIds) {
        try {
          final childDoc = await FirebaseFirestore.instance
              .collection('children')
              .doc(attId)
              .get();
          if (childDoc.exists) {
            final parentId = childDoc.data()?['parentId'] as String?;
            if (parentId != null && parentId.isNotEmpty) {
              targetRecipientUserIds.add(parentId);
            }
          } else {
            targetRecipientUserIds.add(attId);
          }
        } catch (_) {
          targetRecipientUserIds.add(attId);
        }
      }

      final timeStr =
          '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
      final dateStr =
          '${startTime.day.toString().padLeft(2, '0')}.${startTime.month.toString().padLeft(2, '0')}';
      final coachStr =
          (coachId != 'unassigned' &&
              coachName.isNotEmpty &&
              !coachName.toLowerCase().contains('не призначен'))
          ? coachName
          : 'schedule.coach_tbd'.tr();

      final notifTitle = 'schedule.notif_reschedule_title'.tr(
        namedArgs: {'title': title},
      );
      final notifMessage = 'schedule.notif_reschedule_body'.tr(
        namedArgs: {
          'title': title,
          'date': dateStr,
          'time': timeStr,
          'coach': coachStr,
        },
      );

      for (final recipientId in targetRecipientUserIds) {
        try {
          await FirebaseFirestore.instance.collection('notifications').add({
            'userId': recipientId,
            'title': notifTitle,
            'message': notifMessage,
            'timestamp': FieldValue.serverTimestamp(),
            'icon': 'calendarClock',
            'iconColor': 0xFF38BDF8,
            'isRead': false,
            'status': 'unread',
            'actionType': 'calendar',
            'classId': classId,
          });
        } catch (e) {
          debugPrint(
            'Failed to send reschedule notification to $recipientId: $e',
          );
        }
      }
    } catch (e) {
      debugPrint('Error in notifyEnrolledClientsAboutChange: $e');
    }
  }

  static Future<
    ({
      String title,
      String coachId,
      String coachName,
      String classBranchId,
      int enrolledCount,
    })
  >
  deleteClassWithRefunds({
    required String classId,
    required String defaultBranchId,
  }) async {
    final doc = await FirebaseFirestore.instance
        .collection('classes')
        .doc(classId)
        .get();
    String title = 'schedule.class_default'.tr();
    String coachId = '';
    String coachName = '';
    String classBranchId = defaultBranchId;
    List<String> enrolledChildIds = [];
    List<String> attendedChildIds = [];
    DateTime? classStartTime;
    Map<String, dynamic>? bookedSubMap;

    if (doc.exists) {
      final data = doc.data()!;
      title = data['title'] as String? ?? title;
      coachId = data['coachId'] as String? ?? coachId;
      coachName = data['coachName'] as String? ?? coachName;
      classBranchId = (data['branchId'] as String?)?.trim().isNotEmpty == true
          ? (data['branchId'] as String).trim()
          : classBranchId;
      enrolledChildIds = List<String>.from(data['enrolledChildIds'] ?? []);
      attendedChildIds = List<String>.from(data['attendedChildIds'] ?? []);
      if (data['startTime'] is Timestamp) {
        classStartTime = (data['startTime'] as Timestamp).toDate();
      } else if (data['startTime'] is String) {
        classStartTime = DateTime.tryParse(data['startTime'] as String);
      }
      if (data['bookedSubscriptions'] is Map) {
        bookedSubMap = Map<String, dynamic>.from(
          data['bookedSubscriptions'] as Map,
        );
      }
    }

    final Map<String, int> refundCountBySubId = {};
    final bool isFutureClass =
        classStartTime == null || classStartTime.isAfter(DateTime.now());
    final bool isSplitClass =
        title.toLowerCase().contains('спліт') ||
        title.toLowerCase().contains('split');

    if (isFutureClass && enrolledChildIds.isNotEmpty) {
      for (final childId in enrolledChildIds) {
        if (attendedChildIds.contains(childId)) continue;
        try {
          final bookedSubId = bookedSubMap?[childId] as String?;
          if (bookedSubId != null && bookedSubId.trim().isNotEmpty) {
            final cleanSubId = bookedSubId.trim();
            refundCountBySubId[cleanSubId] = isSplitClass
                ? 1
                : ((refundCountBySubId[cleanSubId] ?? 0) + 1);
            continue;
          }

          String? parentId;
          String? ownerName;

          final childDoc = await FirebaseFirestore.instance
              .collection('children')
              .doc(childId)
              .get();
          if (childDoc.exists) {
            final cData = childDoc.data()!;
            parentId = cData['parentId'] as String?;
            ownerName = cData['name'] as String?;
          } else {
            final userDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(childId)
                .get();
            if (userDoc.exists) {
              parentId = childId;
              ownerName = userDoc.data()?['name'] as String?;
            }
          }

          if (parentId != null) {
            final subsSnap = await FirebaseFirestore.instance
                .collection('subscriptions')
                .where('userId', isEqualTo: parentId)
                .get();

            DocumentSnapshot? targetSub;
            if (subsSnap.docs.isNotEmpty) {
              if (ownerName != null) {
                for (final sDoc in subsSnap.docs) {
                  if (sDoc.data()['ownerName'] == ownerName) {
                    targetSub = sDoc;
                    break;
                  }
                }
              }
              targetSub ??= subsSnap.docs.firstWhere((sDoc) {
                final sName = (sDoc.data()['serviceName'] as String? ?? '')
                    .toLowerCase();
                return sName.contains('спліт') || sName.contains('сім');
              }, orElse: () => subsSnap.docs.first);

              refundCountBySubId[targetSub.id] = isSplitClass
                  ? 1
                  : ((refundCountBySubId[targetSub.id] ?? 0) + 1);
            }
          }
        } catch (refundErr) {
          debugPrint(
            'Error resolving attendee $childId for refund: $refundErr',
          );
        }
      }
    }

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final classRef = FirebaseFirestore.instance
          .collection('classes')
          .doc(classId);

      final Map<String, DocumentSnapshot> subDocs = {};
      for (final subId in refundCountBySubId.keys) {
        final subRef = FirebaseFirestore.instance
            .collection('subscriptions')
            .doc(subId);
        subDocs[subId] = await transaction.get(subRef);
      }

      for (final entry in refundCountBySubId.entries) {
        final subDoc = subDocs[entry.key];
        final refundCount = entry.value;
        if (subDoc != null && subDoc.exists) {
          final subData = subDoc.data() as Map<String, dynamic>;
          final curRemaining = subData['remainingClasses'] as int? ?? 0;
          final totalClasses =
              subData['totalClasses'] as int? ?? (curRemaining + refundCount);
          if (curRemaining < totalClasses) {
            transaction.update(subDoc.reference, {
              'remainingClasses': (curRemaining + refundCount).clamp(
                0,
                totalClasses,
              ),
              'isActive': true,
            });
          }
        }
      }

      transaction.delete(classRef);
    });

    return (
      title: title,
      coachId: coachId,
      coachName: coachName,
      classBranchId: classBranchId,
      enrolledCount: enrolledChildIds.length,
    );
  }
}
