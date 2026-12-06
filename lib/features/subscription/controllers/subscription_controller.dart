import 'dart:async';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:swimming_school_app/features/coach/services/offline_qr_checkin_queue.dart';
import 'package:swimming_school_app/features/parent/controllers/family_controller.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_data_integrity_validator.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/utils/branch_timezone_helper.dart';

part 'subscription_controller.g.dart';

@Riverpod(keepAlive: true)
class SubscriptionController extends _$SubscriptionController {
  StreamSubscription<QuerySnapshot>? _subSubscription;

  @override
  List<Subscription> build() {
    final user = ref.watch(authControllerProvider);
    final isParent = user?.role == UserRole.parent;
    final activeBranchId = isParent ? null : ref.watch(activeBranchProvider)?.id;
    final isAllLocations = isParent ? false : ref.watch(isAllLocationsSelectedProvider);
    final family = isParent ? ref.watch(familyStreamProvider).value : null;

    ref.onDispose(() {
      _subSubscription?.cancel();
      _subSubscription = null;
    });

    _listenToSubscriptions(
      user: user,
      isParent: isParent,
      activeBranchId: activeBranchId,
      isAllLocations: isAllLocations,
      family: family,
    );
    try {
      return state;
    } catch (_) {
      return const <Subscription>[];
    }
  }

  void _listenToSubscriptions({
    required AppUser? user,
    required bool isParent,
    required String? activeBranchId,
    required bool isAllLocations,
    required Family? family,
  }) {
    _subSubscription?.cancel();
    if (user == null) {
      Future.microtask(() => state = const <Subscription>[]);
      return;
    }

    Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection('subscriptions');
    List<String> relevantUserIds = const <String>[];

    if (isParent) {
      relevantUserIds = <String>{
        user.id,
        if (family != null) ...family.parentIds,
      }.where((id) => id.trim().isNotEmpty).take(10).toList();
      if (relevantUserIds.length == 1) {
        query = query.where('userId', isEqualTo: relevantUserIds.first);
      } else if (relevantUserIds.length > 1) {
        query = query.where('userId', whereIn: relevantUserIds);
      }
    } else if (!isAllLocations) {
      final effectiveBranch = (activeBranchId != null && activeBranchId.isNotEmpty)
          ? activeBranchId
          : (!user.isOwnerOrSuperAdmin && user.branchId.isNotEmpty ? user.branchId : null);
      if (effectiveBranch != null) {
        query = query.where('branchId', isEqualTo: effectiveBranch);
      }
    }

    void handleSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
      final List<Subscription> subs = [];
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          if (data['expiryDate'] is Timestamp) {
            data['expiryDate'] =
                (data['expiryDate'] as Timestamp).toDate().toIso8601String();
          }
          subs.add(Subscription.fromJson(data));
        } catch (e) {
          debugPrint('Warning: Failed to parse subscription ${doc.id}: $e');
        }
      }

      Future.microtask(() {
        _checkExpirations(subs);
        state = subs;
      });
    }

    _subSubscription = query.snapshots().listen(
      handleSnapshot,
      onError: (Object e) {
        final isPerm = e is FirebaseException &&
            (e.code == 'permission-denied' || e.code == 'unauthenticated');
        if (isParent && isPerm && relevantUserIds.length > 1 && user.id.trim().isNotEmpty) {
          _subSubscription?.cancel();
          _subSubscription = FirebaseFirestore.instance
              .collection('subscriptions')
              .where('userId', isEqualTo: user.id)
              .snapshots()
              .listen(handleSnapshot, onError: (Object fallbackErr) {
            debugPrint('Error listening to self subscriptions: $fallbackErr');
          });
          return;
        }
        debugPrint('Error listening to subscriptions: $e');
      },
    );
  }

  void _checkExpirations(List<Subscription> subs) {
    final user = ref.read(authControllerProvider);
    if (user == null) return;

    final isAdminOrOwner = user.role == UserRole.admin || user.role == UserRole.owner;
    final family = ref.read(familyStreamProvider).value;
    final relevantUserIds = <String>{
      user.id,
      if (family != null) ...family.parentIds,
    };

    final now = DateTime.now();
    for (final sub in subs) {
      if (!isAdminOrOwner && !relevantUserIds.contains(sub.userId)) {
        continue; // Skip checking/updating other clients' subscriptions
      }

      if (sub.isActive && sub.expiryDate != null) {
        if (now.isAfter(sub.expiryDate!)) {
          // Auto deactivate expired subscription
          FirebaseFirestore.instance.collection('subscriptions').doc(sub.id).update({
            'isActive': false,
          }).catchError((e) {
            debugPrint('Failed to auto-deactivate subscription ${sub.id}: $e');
          });
        }
      }

      // Auto-heal overflowed subscriptions (e.g. 13 of 12) back to totalClasses
      if (sub.totalClasses > 0 && sub.remainingClasses > sub.totalClasses) {
        FirebaseFirestore.instance.collection('subscriptions').doc(sub.id).update({
          'remainingClasses': sub.totalClasses,
        }).catchError((e) {
          debugPrint('Failed to auto-heal subscription ${sub.id}: $e');
        });
      }
    }
  }

  List<String> _resolveFamilyUserIds(String userId, List<String>? familyUserIds) {
    if (familyUserIds != null && familyUserIds.isNotEmpty) return familyUserIds;
    try {
      final family = ref.read(familyStreamProvider).value;
      if (family != null && family.parentIds.isNotEmpty) {
        return family.parentIds;
      }
    } catch (_) {}
    return [userId];
  }

  bool hasActiveSubscriptionForOwner(String userId, String ownerName, {List<String>? familyUserIds}) {
    final now = DateTime.now();
    final effectiveFamilyIds = _resolveFamilyUserIds(userId, familyUserIds);
    final cleanOwner = ownerName.replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();

    return state.any((sub) {
      final subOwner = (sub.ownerName ?? '').replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();
      final matchesOwner = subOwner == cleanOwner || (subOwner.isEmpty && sub.userId == userId);
      final isSubActive = sub.isActive &&
          !sub.pendingApproval &&
          sub.remainingClasses > 0 &&
          (sub.expiryDate == null || sub.expiryDate!.isAfter(now));
      if (!isSubActive) return false;

      final isCompatibleUser = effectiveFamilyIds.contains(sub.userId);

      return isCompatibleUser && matchesOwner;
    });
  }

  Subscription? getActiveSubscriptionForOwner(
    String userId,
    String ownerName, {
    bool isSplit = false,
    bool? isIndividual,
    List<String>? familyUserIds,
  }) {
    final now = DateTime.now();
    final effectiveFamilyIds = _resolveFamilyUserIds(userId, familyUserIds);
    final cleanOwner = ownerName.replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();

    try {
      return state.firstWhere((sub) {
        if (sub.pendingApproval) return false;
        if (isSplit && !sub.isSplitSubscription) return false;
        if (!isSplit && sub.isSplitSubscription) return false;
        if (!isSplit && isIndividual != null && sub.isIndividualSubscription != isIndividual) {
          return false;
        }

        final subOwner = (sub.ownerName ?? '').replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();
        final matchesOwner = subOwner == cleanOwner || (subOwner.isEmpty && sub.userId == userId);
        final isSubActive = sub.isActive && sub.remainingClasses > 0 && (sub.expiryDate == null || sub.expiryDate!.isAfter(now));
        if (!isSubActive) return false;

        final isCompatibleUser = effectiveFamilyIds.contains(sub.userId);

        return isCompatibleUser && matchesOwner;
      });
    } catch (_) {
      return null;
    }
  }

  Subscription? getSubscriptionForOwner(
    String userId,
    String ownerName, {
    bool? isAdult,
    bool isSplit = false,
    bool? isIndividual,
    List<String>? familyUserIds,
  }) {
    final effectiveFamilyIds = _resolveFamilyUserIds(userId, familyUserIds);

    final userSubs = state.where((sub) {
      if (!sub.isActive || sub.pendingApproval || sub.remainingClasses <= 0) return false;
      if (isSplit && !sub.isSplitSubscription) return false;
      if (!isSplit && sub.isSplitSubscription) return false;
      if (!isSplit && isIndividual != null && sub.isIndividualSubscription != isIndividual) {
        return false;
      }

      return effectiveFamilyIds.contains(sub.userId);
    }).toList();

    if (userSubs.isEmpty) return null;

    final cleanOwner = ownerName.replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();

    // 1. Direct owner match (checking ALL matching passes for this owner in case one is child/adult incompatible)
    for (final directMatch in userSubs) {
      final subOwner = (directMatch.ownerName ?? '').replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();
      final isDirect = subOwner == cleanOwner || (subOwner.isEmpty && directMatch.userId == userId);
      if (!isDirect) continue;
      if (isAdult != null) {
        if (isAdult && directMatch.isChildOnlySubscription) continue;
        if (!isAdult && directMatch.isAdultOnlySubscription) continue;
      }
      return directMatch;
    }

    // 2. Generic owner matching
    if (isSplit) {
      try {
        return userSubs.firstWhere((sub) => sub.isSplitSubscription);
      } catch (_) {}
    } else {
      try {
        return userSubs.firstWhere((sub) {
          final isGenericOwner = sub.ownerName == null || sub.ownerName!.isEmpty || sub.ownerName == 'Всі';
          if (!isGenericOwner) return false;
          if (isAdult != null) {
            return isAdult ? !sub.isChildOnlySubscription : !sub.isAdultOnlySubscription;
          }
          return true;
        });
      } catch (_) {}
    }

    // 3. If isAdult is specified, try to find compatible unassigned/generic subscription
    if (!isSplit && isAdult != null) {
      try {
        return userSubs.firstWhere((sub) {
          final isEligible = isAdult ? !sub.isChildOnlySubscription : !sub.isAdultOnlySubscription;
          final isGeneric = sub.ownerName == null || sub.ownerName!.isEmpty || sub.ownerName == 'Всі';
          return isEligible && isGeneric;
        });
      } catch (_) {}
    }

    return null;
  }

  Subscription? getAnySubscriptionForOwner(String userId, String ownerName, {List<String>? familyUserIds}) {
    final effectiveFamilyIds = _resolveFamilyUserIds(userId, familyUserIds);

    final userSubs = state.where((sub) {
      return effectiveFamilyIds.contains(sub.userId);
    }).toList();

    if (userSubs.isEmpty) return null;

    final cleanOwner = ownerName.replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();

    // 1. Exact owner match
    try {
      return userSubs.firstWhere((sub) {
        final subOwner = (sub.ownerName ?? '').replaceAll(RegExp(r'\s*\([я|i|me]\)', caseSensitive: false), '').trim().toLowerCase();
        return subOwner == cleanOwner || (subOwner.isEmpty && sub.userId == userId);
      });
    } catch (_) {}

    // 2. Split or generic owner
    try {
      return userSubs.firstWhere((sub) {
        final sName = sub.serviceName?.toLowerCase() ?? '';
        return sName.contains('спліт') || sName.contains('сім') || sub.ownerName == null || sub.ownerName!.isEmpty || sub.ownerName == 'Всі';
      });
    } catch (_) {}

    // 3. Fallback to any user sub
    return userSubs.first;
  }

  List<Subscription> getSubscriptionsForUser(String userId, {List<String>? familyUserIds}) {
    final effectiveFamilyIds = _resolveFamilyUserIds(userId, familyUserIds);

    return state.where((sub) {
      return effectiveFamilyIds.contains(sub.userId);
    }).toList();
  }

  Future<bool> deductClass(String code, {String? targetBranchId}) async {
    final cleanCode = code.trim();
    if (cleanCode.isEmpty) return false;

    // 1. Direct search by userId or sub.id
    int subIndex = state.indexWhere((sub) =>
        (sub.userId == cleanCode || sub.id == cleanCode) &&
        sub.isActive &&
        !sub.pendingApproval &&
        sub.remainingClasses > 0 &&
        (targetBranchId == null || sub.branchId == targetBranchId));

    // 2. Fallback smart lookup by loginId, phone, or child ID
    if (subIndex == -1) {
      try {
        final usersByLogin = await FirebaseFirestore.instance
            .collection('users')
            .where('loginId', isEqualTo: cleanCode)
            .limit(1)
            .get();

        String? resolvedUserId;
        if (usersByLogin.docs.isNotEmpty) {
          resolvedUserId = usersByLogin.docs.first.id;
        } else {
          final usersByPhone = await FirebaseFirestore.instance
              .collection('users')
              .where('phone', isEqualTo: cleanCode)
              .limit(1)
              .get();
          if (usersByPhone.docs.isNotEmpty) {
            resolvedUserId = usersByPhone.docs.first.id;
          } else {
            final childDoc = await FirebaseFirestore.instance
                .collection('children')
                .doc(cleanCode)
                .get();
            if (childDoc.exists) {
              resolvedUserId = childDoc.data()?['parentId'] as String?;
            }
          }
        }

        if (resolvedUserId != null) {
          subIndex = state.indexWhere((sub) =>
              sub.userId == resolvedUserId &&
              sub.isActive &&
              !sub.pendingApproval &&
              sub.remainingClasses > 0 &&
              (targetBranchId == null || sub.branchId == targetBranchId));
        }
      } catch (e) {
        debugPrint('Error looking up client in deductClass: $e');
      }
    }

    if (subIndex == -1) return false;

    final sub = state[subIndex];
    if (sub.pendingApproval || !sub.isActive) return false;
    if (targetBranchId != null && sub.branchId != targetBranchId) {
      return false;
    }

    try {
      final success = await FirebaseFirestore.instance.runTransaction<bool>((transaction) async {
        final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(sub.id);
        final subDoc = await transaction.get(subRef);
        
        if (!subDoc.exists) return false;
        final subData = subDoc.data() ?? const <String, dynamic>{};
        if (subData['pendingApproval'] == true || subData['isActive'] == false) {
          return false;
        }
        
        final currentRemaining = subData['remainingClasses'] as int? ?? 0;
        if (currentRemaining <= 0) return false;
        
        final newRemaining = currentRemaining - 1;
        transaction.update(subRef, {
          'remainingClasses': newRemaining,
          'isActive': newRemaining > 0,
        });
        
        return true;
      });
      return success;
    } catch (e) {
      debugPrint('Error deducting class: $e');
      return false;
    }
  }

  Future<void> deleteSubscription(String subId) async {
    final cleanId = subId.trim();
    if (cleanId.isEmpty) return;

    // 1. Optimistic removal from in-memory state
    final previousState = state;
    state = state.where((s) => s.id != cleanId).toList();

    try {
      // 2. Perform Firestore delete
      await FirebaseFirestore.instance.collection('subscriptions').doc(cleanId).delete();
    } catch (e) {
      debugPrint('Error deleting subscription $cleanId: $e');
      // Rollback optimistic removal on failure
      state = previousState;
      rethrow;
    }
  }

  bool canSubscriptionBeUsedForClass(Subscription sub, GroupClass gClass, {String? clientBranchId}) {
    // 0. Branch isolation & data integrity check (TZ Point 29)
    final integrityResult = BranchDataIntegrityValidator.validateAttendanceDeduction(
      subscription: sub,
      groupClass: gClass,
      clientBranchId: clientBranchId,
    );
    if (!integrityResult.isValid) {
      return false;
    }

    // 1. Split classes: only split subscriptions are valid
    if (gClass.isSplit) {
      return sub.isSplitSubscription;
    }
    // A split subscription cannot be used for standard group or individual classes
    if (sub.isSplitSubscription) {
      return false;
    }

    // 2. Individual classes
    if (gClass.isIndividual) {
      if (!sub.isIndividualSubscription) return false;
    } else {
      // Standard group classes cannot use an individual pass
      if (sub.isIndividualSubscription) return false;
    }

    // 3. Audience checks: adult vs child
    if (gClass.isAdultOnly && sub.isChildOnlySubscription) {
      return false;
    }
    if (gClass.isChildOnly && sub.isAdultOnlySubscription) {
      return false;
    }

    // 4. Age range check if both have explicit age ranges
    final subRange = sub.ageRange;
    final classRange = gClass.ageRange;
    if (subRange != null && classRange != null) {
      if (subRange.$1 > classRange.$2 || subRange.$2 < classRange.$1) {
        return false;
      }
    }

    return true;
  }

  static String _trOrFallback(
    String key,
    Map<String, String> namedArgs,
    String fallback,
  ) {
    try {
      final translated = key.tr(namedArgs: namedArgs);
      if (translated.isEmpty || translated == key || translated.contains('{')) {
        return fallback;
      }
      return translated;
    } catch (_) {
      return fallback;
    }
  }

  Future<QrCheckInResult> processQrCheckIn({
    required String code,
    required GroupClass targetClass,
    String? scanningCoachBranchId,
    List<String>? scanningCoachBranchIds,
  }) async {
    final cleanCode = code.trim();
    if (cleanCode.isEmpty) {
      return QrCheckInResult(
        status: QrCheckInStatus.notFound,
        message: _trOrFallback(
          'qr_checkin.empty_code',
          const {},
          'Порожній QR-код.',
        ),
      );
    }

    // 0. Coach Branch Authorization Check
    if (scanningCoachBranchId != null) {
      final allowedBranches = scanningCoachBranchIds ?? [scanningCoachBranchId];
      if (scanningCoachBranchId != targetClass.branchId && !allowedBranches.contains(targetClass.branchId)) {
        final coachBranchName = scanningCoachBranchId == 'vienna' ? 'CitySwim Vienna 🇦🇹' : 'CitySwim Kyiv 🇺🇦';
        final classBranchName = targetClass.branchId == 'vienna' ? 'CitySwim Vienna 🇦🇹' : 'CitySwim Kyiv 🇺🇦';
        return QrCheckInResult(
          status: QrCheckInStatus.wrongService,
          classTitle: targetClass.title,
          message: _trOrFallback(
            'qr_checkin.coach_branch_denied',
            {'coachBranch': coachBranchName, 'classBranch': classBranchName},
            'Тренер з філії $coachBranchName не має доступу до списання перепусток на занятті $classBranchName.',
          ),
        );
      }
    }

    // 1. Validate date: class MUST be scheduled for today in its branch timezone
    final now = DateTime.now();
    final branchLocalStart = targetClass.branchStartTime;
    final nowInBranch = targetClass.startTime.isUtc
        ? BranchTimezoneHelper.toBranchLocalTime(
            now.toUtc(),
            targetClass.timezone.isNotEmpty ? targetClass.timezone : targetClass.branchId,
          )
        : now;
    final isToday = branchLocalStart.year == nowInBranch.year &&
        branchLocalStart.month == nowInBranch.month &&
        branchLocalStart.day == nowInBranch.day;

    if (!isToday) {
      final classDateStr = DateFormat('dd.MM.yyyy').format(branchLocalStart);
      return QrCheckInResult(
        status: QrCheckInStatus.wrongDate,
        classTitle: targetClass.title,
        message: _trOrFallback(
          'qr_checkin.wrong_date',
          {'date': classDateStr},
          'Заняття призначено на $classDateStr. Списання за QR-кодом можливе лише в день заняття.',
        ),
      );
    }

    // 2. Resolve Subscription (cache-first for fast <0.2s offline poolside scanning)
    final offlineCtrl = ref.read(offlineQrCheckInControllerProvider.notifier);
    final bool canTryNetwork =
        Firebase.apps.isNotEmpty &&
        ref.read(offlineQrCheckInControllerProvider).isOnline;

    Subscription? targetSub;
    String? explicitUserId;

    if (cleanCode.startsWith('SWIM_SUB:')) {
      final parts = cleanCode.split(':');
      if (parts.length >= 2) {
        final subId = parts[1];
        if (parts.length >= 3) {
          explicitUserId = parts[2];
        }

        try {
          targetSub = state.firstWhere((s) => s.id == subId);
        } catch (_) {
          if (canTryNetwork) {
            try {
              final doc = await FirebaseFirestore.instance
                  .collection('subscriptions')
                  .doc(subId)
                  .get()
                  .timeout(const Duration(milliseconds: 1200));
              if (doc.exists) {
                targetSub = Subscription.fromJson({'id': doc.id, ...doc.data()!});
              }
            } catch (e) {
              if (isTransientQrNetworkError(e)) {
                offlineCtrl.markOffline();
              }
            }
          }
        }
      }
    }

    // Fallback if not resolved by SWIM_SUB:
    if (targetSub == null) {
      // Try direct sub ID or user ID
      final matchingSubs = state.where((s) => s.id == cleanCode || s.userId == cleanCode).toList();
      if (matchingSubs.isNotEmpty) {
        // Prioritize compatible active non-pending subscription
        try {
          targetSub = matchingSubs.firstWhere(
            (s) => !s.pendingApproval && s.isActive && s.remainingClasses > 0 && canSubscriptionBeUsedForClass(s, targetClass),
          );
        } catch (_) {
          targetSub = matchingSubs.first;
        }
      } else if (canTryNetwork) {
        // Fallback smart lookup by loginId, phone, or child ID
        try {
          final usersByLogin = await FirebaseFirestore.instance
              .collection('users')
              .where('loginId', isEqualTo: cleanCode)
              .limit(1)
              .get()
              .timeout(const Duration(milliseconds: 1200));

          String? resolvedUserId;
          if (usersByLogin.docs.isNotEmpty) {
            resolvedUserId = usersByLogin.docs.first.id;
          } else {
            final usersByPhone = await FirebaseFirestore.instance
                .collection('users')
                .where('phone', isEqualTo: cleanCode)
                .limit(1)
                .get()
                .timeout(const Duration(milliseconds: 1200));
            if (usersByPhone.docs.isNotEmpty) {
              resolvedUserId = usersByPhone.docs.first.id;
            } else {
              final childDoc = await FirebaseFirestore.instance
                  .collection('children')
                  .doc(cleanCode)
                  .get()
                  .timeout(const Duration(milliseconds: 1200));
              if (childDoc.exists) {
                resolvedUserId = childDoc.data()?['parentId'] as String?;
              }
            }
          }

          if (resolvedUserId != null) {
            explicitUserId = resolvedUserId;
            var userSubs = state.where((s) => s.userId == resolvedUserId).toList();
            if (userSubs.isEmpty) {
              try {
                final fsSubs = await FirebaseFirestore.instance
                    .collection('subscriptions')
                    .where('userId', isEqualTo: resolvedUserId)
                    .get()
                    .timeout(const Duration(milliseconds: 1200));
                userSubs = fsSubs.docs
                    .map((d) => Subscription.fromJson({'id': d.id, ...d.data()}))
                    .toList();
              } catch (e) {
                if (isTransientQrNetworkError(e)) offlineCtrl.markOffline();
              }
            }
            if (userSubs.isNotEmpty) {
              try {
                targetSub = userSubs.firstWhere(
                  (s) => !s.pendingApproval && s.isActive && s.remainingClasses > 0 && canSubscriptionBeUsedForClass(s, targetClass),
                );
              } catch (_) {
                targetSub = userSubs.first;
              }
            }
          }
        } catch (e) {
          if (isTransientQrNetworkError(e)) {
            offlineCtrl.markOffline();
          }
          debugPrint('Error looking up client in processQrCheckIn: $e');
        }
      }
    }

    if (targetSub == null) {
      return QrCheckInResult(
        status: QrCheckInStatus.notFound,
        message: _trOrFallback(
          'qr_checkin.not_found',
          const {},
          'Абонемент або клієнта не знайдено за цим кодом.',
        ),
      );
    }

    final sub = targetSub;

    // 2.5 Tenancy Branch Check (Cross-branch security guard & data integrity)
    final integrityResult = BranchDataIntegrityValidator.validateAttendanceDeduction(
      subscription: sub,
      groupClass: targetClass,
    );
    if (!integrityResult.isValid) {
      return QrCheckInResult(
        status: QrCheckInStatus.wrongService,
        studentName: sub.ownerName,
        classTitle: targetClass.title,
        subServiceName: sub.serviceName,
        remainingClasses: sub.remainingClasses,
        message: integrityResult.errorMessage ??
            _trOrFallback(
              'qr_checkin.cross_branch_blocked',
              const {},
              'Перепустку заблоковано через міжфіліальну ізоляцію.',
            ),
      );
    }

    // 3. Service compatibility check
    if (!canSubscriptionBeUsedForClass(sub, targetClass)) {
      String activeLang = 'uk';
      try {
        final rawLocale = Intl.defaultLocale ??
            ref.read(sharedPrefsProvider).getString('locale') ??
            'uk';
        activeLang = rawLocale.split(RegExp(r'[_-]')).first.toLowerCase();
      } catch (_) {}
      final rawService = sub.serviceName?.trim() ?? '';
      final serviceTitle = rawService.isNotEmpty
          ? SubscriptionPackageCatalog.localizeServiceName(
              rawService,
              activeLang,
            )
          : _trOrFallback('qr_checkin.unknown_service', const {}, 'Невідомий');
      final localizedClassTitle = targetClass.localizedTitle(activeLang);
      return QrCheckInResult(
        status: QrCheckInStatus.wrongService,
        studentName: sub.ownerName,
        classTitle: localizedClassTitle,
        subServiceName: serviceTitle,
        remainingClasses: sub.remainingClasses,
        message: _trOrFallback(
          'qr_checkin.wrong_service',
          {'service': serviceTitle, 'title': localizedClassTitle},
          'Абонемент "$serviceTitle" не відповідає типу заняття "$localizedClassTitle".',
        ),
      );
    }

    // 4. Freeze, remaining classes, and active/expiry check (accounting for pending offline queue)
    if (sub.isCurrentlyFrozen(now)) {
      final frozenDateStr = DateFormat('dd.MM.yyyy').format(sub.frozenUntil!);
      return QrCheckInResult(
        status: QrCheckInStatus.expiredOrEmpty,
        studentName: sub.ownerName,
        classTitle: targetClass.title,
        subServiceName: sub.serviceName,
        remainingClasses: sub.remainingClasses,
        message: _trOrFallback(
          'freeze.qr_frozen_blocked',
          {'date': frozenDateStr},
          'Абонемент заморожено до $frozenDateStr. Списання занять тимчасово призупинено.',
        ),
      );
    }
    final isExpired = sub.expiryDate != null && sub.expiryDate!.isBefore(now);
    final pendingDeductions = offlineCtrl.pendingDeductionsForSub(sub.id);
    final effectiveRemaining = (sub.remainingClasses - pendingDeductions).clamp(
      0,
      sub.totalClasses > 0 ? sub.totalClasses : 9999,
    );
    if (!sub.isActive || sub.pendingApproval || (effectiveRemaining <= 0 && !targetClass.enrolledChildIds.contains(sub.userId)) || isExpired) {
      final expDateStr = sub.expiryDate != null ? DateFormat('dd.MM.yyyy').format(sub.expiryDate!) : '';
      return QrCheckInResult(
        status: QrCheckInStatus.expiredOrEmpty,
        studentName: sub.ownerName,
        classTitle: targetClass.title,
        subServiceName: sub.serviceName,
        remainingClasses: sub.remainingClasses,
        message: sub.pendingApproval
            ? _trOrFallback(
                'qr_checkin.pending_approval',
                const {},
                'Абонемент очікує підтвердження оплати адміністратором.',
              )
            : (isExpired
                ? _trOrFallback(
                    'qr_checkin.expired',
                    {'date': expDateStr},
                    'Термін дії абонемента закінчився ($expDateStr).',
                  )
                : _trOrFallback(
                    'qr_checkin.empty_passes',
                    const {},
                    'На абонементі вичерпано всі заняття (залишок 0).',
                  )),
      );
    }

    // 5. Resolve Attendee ID and Student Name (skip network waits when offline for <0.2s check-in)
    String attendeeId = explicitUserId ?? sub.userId;
    String studentName = (sub.ownerName ?? '').trim();
    final Map<String, String> familyChildrenById = {};
    final bool stillOnline =
        Firebase.apps.isNotEmpty &&
        ref.read(offlineQrCheckInControllerProvider).isOnline;

    if (stillOnline) {
      try {
        final byParentId = await FirebaseFirestore.instance
            .collection('children')
            .where('parentId', isEqualTo: sub.userId)
            .get()
            .timeout(const Duration(milliseconds: 900));
        final byParentIds = await FirebaseFirestore.instance
            .collection('children')
            .where('parentIds', arrayContains: sub.userId)
            .get()
            .timeout(const Duration(milliseconds: 900));

        for (final doc in [...byParentId.docs, ...byParentIds.docs]) {
          final cName = (doc.data()['name'] as String?)?.trim() ??
              _trOrFallback('qr_checkin.default_student', const {}, 'Учень');
          familyChildrenById[doc.id] = cName;
        }

        // Also check family members if the parent belongs to a family
        final Set<String> partnerParentIds = {};
        final famSnap = await FirebaseFirestore.instance
            .collection('families')
            .where('parentIds', arrayContains: sub.userId)
            .limit(1)
            .get()
            .timeout(const Duration(milliseconds: 900));
        if (famSnap.docs.isNotEmpty) {
          final famData = famSnap.docs.first.data();
          partnerParentIds.addAll(List<String>.from((famData['parentIds'] as List?) ?? []));
          partnerParentIds.addAll(List<String>.from((famData['memberIds'] as List?) ?? []));
        } else {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(sub.userId)
              .get()
              .timeout(const Duration(milliseconds: 900));
          final familyId = userDoc.data()?['familyId'] as String?;
          if (familyId != null && familyId.isNotEmpty) {
            final famDoc = await FirebaseFirestore.instance
                .collection('families')
                .doc(familyId)
                .get()
                .timeout(const Duration(milliseconds: 900));
            final famData = famDoc.data() ?? {};
            partnerParentIds.addAll(List<String>.from((famData['parentIds'] as List?) ?? []));
            partnerParentIds.addAll(List<String>.from((famData['memberIds'] as List?) ?? []));
          }
        }

        for (final memberId in partnerParentIds) {
          if (memberId == sub.userId) continue;
          final partnerChildren = await FirebaseFirestore.instance
              .collection('children')
              .where('parentId', isEqualTo: memberId)
              .get()
              .timeout(const Duration(milliseconds: 900));
          for (final doc in partnerChildren.docs) {
            final cName = (doc.data()['name'] as String?)?.trim() ??
                _trOrFallback('qr_checkin.default_student', const {}, 'Учень');
            familyChildrenById[doc.id] = cName;
          }
        }

        final normalizedStudent = studentName.toLowerCase();
        final isGenericOwner = normalizedStudent.isEmpty ||
            normalizedStudent == 'всі' ||
            normalizedStudent == 'all' ||
            normalizedStudent == 'alle';

        if (!isGenericOwner) {
          final splitParts = normalizedStudent
              .split(RegExp(r'[\+,&/]'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();

          for (final entry in familyChildrenById.entries) {
            final cNameLower = entry.value.toLowerCase();
            if (cNameLower == normalizedStudent || splitParts.contains(cNameLower)) {
              attendeeId = entry.key;
              studentName = entry.value;
              break;
            }
          }
        } else if (familyChildrenById.length == 1) {
          attendeeId = familyChildrenById.keys.first;
          studentName = familyChildrenById.values.first;
        }
      } catch (e) {
        if (isTransientQrNetworkError(e)) {
          offlineCtrl.markOffline();
        }
        debugPrint('Error finding child for subscription: $e');
      }
    }

    if (studentName.isEmpty || studentName.toLowerCase() == 'всі') {
      final defaultClientLabel =
          _trOrFallback('auth.default_client', const {}, 'Клієнт');
      if (Firebase.apps.isNotEmpty &&
          ref.read(offlineQrCheckInControllerProvider).isOnline) {
        try {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(sub.userId)
              .get()
              .timeout(const Duration(milliseconds: 900));
          studentName =
              (userDoc.data()?['name'] as String?)?.trim() ?? defaultClientLabel;
        } catch (_) {
          studentName = defaultClientLabel;
        }
      } else {
        studentName = defaultClientLabel;
      }
    }

    QrCheckInResult runOfflineFallback() {
      final eval = offlineCtrl.evaluateAndEnqueueOffline(
        sub: sub,
        targetClass: targetClass,
        initialAttendeeId: attendeeId,
        initialStudentName: studentName,
        code: cleanCode,
        familyChildrenById: familyChildrenById,
      );
      if (eval.result.status == QrCheckInStatus.success &&
          eval.shouldUpdateSubscription) {
        state = state.map((s) {
          if (s.id == sub.id) {
            final newRem = eval.updatedRemainingClasses;
            return s.copyWith(remainingClasses: newRem, isActive: newRem > 0);
          }
          return s;
        }).toList();
      }
      return eval.result;
    }

    // 6. Fast offline fallback when disconnected, else Atomic Firestore Transaction
    if (Firebase.apps.isEmpty ||
        !ref.read(offlineQrCheckInControllerProvider).isOnline) {
      return runOfflineFallback();
    }

    try {
      final classRef = FirebaseFirestore.instance.collection('classes').doc(targetClass.id);
      final subRef = FirebaseFirestore.instance.collection('subscriptions').doc(sub.id);

      QrCheckInResult? transactionResult;

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final classSnapshot = await transaction.get(classRef);
        final subSnapshot = await transaction.get(subRef);

        if (!classSnapshot.exists) {
          transactionResult = QrCheckInResult(
            status: QrCheckInStatus.notFound,
            studentName: studentName,
            classTitle: targetClass.title,
            message: _trOrFallback(
              'qr_checkin.class_not_found',
              const {},
              'Заняття не знайдено в системі.',
            ),
          );
          return;
        }

        final classData = Map<String, dynamic>.from(classSnapshot.data() ?? {});
        final liveAttended = List<String>.from((classData['attendedChildIds'] as List?) ?? []);
        final liveEnrolled = List<String>.from((classData['enrolledChildIds'] as List?) ?? []);
        final rawBookedMap = (classData['bookedSubscriptions'] as Map?) ?? {};
        final bookedMap = <String, String>{
          for (final entry in rawBookedMap.entries)
            entry.key.toString(): entry.value.toString(),
        };

        final isPreBookedCandidate = liveEnrolled.any((id) =>
            bookedMap[id] == sub.id ||
            familyChildrenById.containsKey(id) ||
            id == attendeeId ||
            id == sub.userId);

        if (!isPreBookedCandidate && !subSnapshot.exists) {
          transactionResult = QrCheckInResult(
            status: QrCheckInStatus.notFound,
            studentName: studentName,
            classTitle: targetClass.title,
            message: _trOrFallback(
              'qr_checkin.sub_not_found_db',
              const {},
              'Абонемент не знайдено у базі даних.',
            ),
          );
          return;
        }

        final subData = subSnapshot.exists
            ? Map<String, dynamic>.from(subSnapshot.data() ?? {})
            : <String, dynamic>{};
        final liveRemaining = subSnapshot.exists
            ? (subData['remainingClasses'] as int? ?? sub.remainingClasses)
            : sub.remainingClasses;
        final liveIsActive = subSnapshot.exists
            ? (subData['isActive'] as bool? ?? sub.isActive)
            : sub.isActive;
        final livePendingApproval = subSnapshot.exists
            ? (subData['pendingApproval'] as bool? ?? sub.pendingApproval)
            : sub.pendingApproval;
        final effectiveServiceName =
            (subData['serviceName'] as String?) ?? sub.serviceName;

        final evaluation = ScheduleDomainEngine.evaluateQrCheckIn(
          targetClass: targetClass,
          subscription: sub.copyWith(
            serviceName: effectiveServiceName,
            pendingApproval: livePendingApproval,
          ),
          liveRemainingClasses: liveRemaining,
          liveIsSubActive: liveIsActive && !livePendingApproval,
          initialAttendeeId: attendeeId,
          initialStudentName: studentName,
          liveEnrolledChildIds: liveEnrolled,
          liveAttendedChildIds: liveAttended,
          liveBookedSubscriptions: bookedMap,
          familyChildrenById: familyChildrenById,
          maxCapacityOverride: (classData['maxCapacity'] as int?) ?? targetClass.maxCapacity,
          livePendingApproval: livePendingApproval,
        );

        transactionResult = evaluation.result;
        if (evaluation.shouldUpdateSubscription) {
          transaction.update(subRef, {
            'remainingClasses': evaluation.updatedRemainingClasses,
            'isActive': evaluation.updatedIsSubActive,
          });
        }
        if (evaluation.shouldUpdateClass) {
          transaction.update(classRef, {
            'enrolledChildIds': evaluation.updatedEnrolledChildIds,
            'attendedChildIds': evaluation.updatedAttendedChildIds,
            'bookedSubscriptions': evaluation.updatedBookedSubscriptions,
          });
        }
      }).timeout(const Duration(milliseconds: 1500));

      if (transactionResult != null) {
        if (transactionResult!.status == QrCheckInStatus.success) {
          // Sync in-memory state cleanly
          state = state.map((s) {
            if (s.id == sub.id) {
              final newRem = transactionResult!.remainingClasses ?? 0;
              return s.copyWith(remainingClasses: newRem, isActive: newRem > 0);
            }
            return s;
          }).toList();
        }
        return transactionResult!;
      }

      return QrCheckInResult(
        status: QrCheckInStatus.notFound,
        studentName: studentName,
        classTitle: targetClass.title,
        message: _trOrFallback(
          'qr_checkin.checkin_failed',
          const {},
          'Не вдалося виконати операцію чек-іну.',
        ),
      );
    } catch (e) {
      debugPrint('Error in atomic QR check-in: $e');
      if (isTransientQrNetworkError(e)) {
        offlineCtrl.markOffline();
        return runOfflineFallback();
      }
      return QrCheckInResult(
        status: QrCheckInStatus.notFound,
        studentName: studentName,
        classTitle: targetClass.title,
        message: _trOrFallback(
          'qr_checkin.checkin_failed',
          const {},
          'Не вдалося виконати операцію чек-іну.',
        ),
      );
    }
  }
}
