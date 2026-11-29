import 'dart:async';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';

final familyStreamProvider = StreamProvider<Family?>((ref) {
  final user = ref.watch(authControllerProvider);
  if (user == null) return Stream.value(null);
  return ref.watch(familyControllerProvider).streamCurrentUserFamily(user);
});

final familyControllerProvider = Provider<FamilyController>((ref) {
  return FamilyController(ref);
});

class FamilyController {
  final Ref _ref;
  final FirebaseFirestore? _injectedFirestore;

  Future<Family>? _inFlightGetOrCreate;
  String? _inFlightUserId;
  Family? _cachedFamily;
  String? _cachedFamilyUserId;

  FamilyController(this._ref, {FirebaseFirestore? firestore})
    : _injectedFirestore = firestore;

  bool get _hasFirestoreBackend =>
      _injectedFirestore != null || Firebase.apps.isNotEmpty;

  FirebaseFirestore get _db => _injectedFirestore ?? FirebaseFirestore.instance;

  Family? get cachedFamily {
    final user = _ref.read(authControllerProvider);
    if (user == null || _cachedFamily == null) return null;
    final canonical = resolveCanonicalParentId(user);
    if (_cachedFamilyUserId == canonical || _cachedFamilyUserId == user.id) {
      return _cachedFamily;
    }
    return null;
  }

  void _cacheFamilyForUser(AppUser user, Family? family) {
    final canonical = resolveCanonicalParentId(user);
    _cachedFamily = family;
    _cachedFamilyUserId = family == null
        ? null
        : (canonical.isNotEmpty ? canonical : user.id);
  }

  static String generateInviteCode() {
    final random = Random();
    final number = 100000 + random.nextInt(900000);
    return 'FAM-$number';
  }

  static String normalizeInviteCode(String rawCode) {
    var cleanCode = rawCode.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (cleanCode.isEmpty) return '';
    if (!cleanCode.startsWith('FAM-')) {
      if (cleanCode.startsWith('FAM')) {
        final suffix = cleanCode.substring(3).replaceAll('-', '');
        if (suffix.isEmpty) return '';
        cleanCode = 'FAM-$suffix';
      } else {
        cleanCode = 'FAM-$cleanCode';
      }
    }
    return cleanCode.length > 4 ? cleanCode : '';
  }

  /// Resolves the canonical write parent ID matching `request.auth.uid` / `appUserId`.
  String resolveCanonicalParentId(AppUser user) {
    if (Firebase.apps.isNotEmpty) {
      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser != null && !fbUser.isAnonymous && fbUser.uid.trim().isNotEmpty) {
        return fbUser.uid.trim();
      }
    }
    return user.id.trim();
  }

  List<String> resolveCandidateParentIds(AppUser user) {
    final canonical = resolveCanonicalParentId(user);
    final set = <String>{
      if (canonical.isNotEmpty) canonical,
      if (user.id.trim().isNotEmpty) user.id.trim(),
    };
    return set.toList();
  }

  Future<bool> _refreshAuthTokenBestEffort() async {
    if (Firebase.apps.isEmpty) return false;
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current == null) return false;
      await current.getIdToken(true).timeout(const Duration(seconds: 4));
      return true;
    } catch (_) {
      return false;
    }
  }

  bool get _canUseAuthGateway {
    if (AuthGatewayClient.debugTransportOverride != null) return true;
    if (Firebase.apps.isEmpty) return false;
    final current = FirebaseAuth.instance.currentUser;
    return current != null && !current.isAnonymous;
  }

  Stream<Family?> streamCurrentUserFamily(
    AppUser user, {
    Duration initialEmptyFallbackTimeout = const Duration(milliseconds: 2000),
  }) {
    if (!_hasFirestoreBackend) {
      return Stream.value(cachedFamily);
    }
    final candidateIds = resolveCandidateParentIds(user);
    if (candidateIds.isEmpty) return Stream.value(null);

    final Query<Map<String, dynamic>> query = candidateIds.length == 1
        ? _db
              .collection('families')
              .where('parentIds', arrayContains: candidateIds.first)
        : _db
              .collection('families')
              .where('parentIds', arrayContainsAny: candidateIds);

    Family? parseSnapshot(QuerySnapshot<Map<String, dynamic>> snap) {
      if (snap.docs.isEmpty) return null;
      // Prefer paired family if a solitary draft also existed
      QueryDocumentSnapshot<Map<String, dynamic>> chosen = snap.docs.first;
      for (final d in snap.docs) {
        final p = d.data()['parentIds'];
        if (p is List && p.length > 1) {
          chosen = d;
          break;
        }
      }
      try {
        final family = Family.fromJson({'id': chosen.id, ...chosen.data()});
        final hasMissingNames = family.parentIds.any(
          (id) =>
              !family.parentNames.containsKey(id) ||
              family.parentNames[id]!.trim().isEmpty,
        );
        if (hasMissingNames) {
          Future.microtask(() => syncFamilyParentNames(family));
        }
        return family;
      } catch (e) {
        debugPrint('Error parsing family document: $e');
        return null;
      }
    }

    late final StreamController<Family?> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    Timer? initialTimer;
    bool hasSettledInitial = false;
    bool hasRetriedPerm = false;

    void attachSubscription() {
      sub?.cancel();
      sub = query.snapshots().listen(
        (snap) {
          hasSettledInitial = true;
          initialTimer?.cancel();
          if (!controller.isClosed) {
            controller.add(parseSnapshot(snap));
          }
        },
        onError: (Object error, StackTrace stack) async {
          final isPerm =
              error is FirebaseException &&
              (error.code == 'permission-denied' ||
                  error.code == 'unauthenticated');
          if (isPerm && !hasRetriedPerm) {
            hasRetriedPerm = true;
            final refreshed = await _refreshAuthTokenBestEffort();
            if (refreshed && !controller.isClosed) {
              attachSubscription();
              return;
            }
          }
          hasSettledInitial = true;
          initialTimer?.cancel();
          if (!controller.isClosed) {
            controller.addError(error, stack);
          }
        },
      );
    }

    controller = StreamController<Family?>(
      onListen: () {
        query.get(const GetOptions(source: Source.cache)).then((cachedSnap) {
          if (!hasSettledInitial &&
              !controller.isClosed &&
              cachedSnap.docs.isNotEmpty) {
            hasSettledInitial = true;
            initialTimer?.cancel();
            controller.add(parseSnapshot(cachedSnap));
          }
        }).catchError((_) {});

        initialTimer = Timer(initialEmptyFallbackTimeout, () {
          if (!hasSettledInitial && !controller.isClosed) {
            hasSettledInitial = true;
            controller.add(null);
          }
        });

        attachSubscription();
      },
      onCancel: () async {
        initialTimer?.cancel();
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  String _generateInviteCode() => generateInviteCode();

  Future<void> syncFamilyParentNames(Family family) async {
    bool needsUpdate = false;
    final updatedNames = Map<String, String>.from(family.parentNames);
    final updatedPhones = Map<String, String>.from(family.parentPhones);

    for (final id in family.parentIds) {
      if (!updatedNames.containsKey(id) || updatedNames[id]!.trim().isEmpty) {
        try {
          final uDoc = await _db.collection('users').doc(id).get();
          if (uDoc.exists && uDoc.data() != null) {
            final n = uDoc.data()!['name'] as String? ?? '';
            final p = uDoc.data()!['phone'] as String? ?? '';
            if (n.trim().isNotEmpty) {
              updatedNames[id] = n.trim();
              needsUpdate = true;
            }
            if (p.trim().isNotEmpty && (!updatedPhones.containsKey(id) || updatedPhones[id]!.isEmpty)) {
              updatedPhones[id] = p.trim();
              needsUpdate = true;
            }
          }
        } catch (e) {
          debugPrint('Error fetching user info for family sync ($id): $e');
        }
      }
    }

    if (needsUpdate) {
      try {
        await _db.collection('families').doc(family.id).update({
          'parentNames': updatedNames,
          'parentPhones': updatedPhones,
        });
      } catch (e) {
        debugPrint('Error syncing family parent names: $e');
      }
    }
  }

  Future<Family?> getCurrentFamily() async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return null;
    if (!_hasFirestoreBackend) return cachedFamily;

    final candidateIds = resolveCandidateParentIds(user);
    if (candidateIds.isEmpty) return null;

    try {
      final Query<Map<String, dynamic>> query = candidateIds.length == 1
          ? _db
                .collection('families')
                .where('parentIds', arrayContains: candidateIds.first)
                .limit(2)
          : _db
                .collection('families')
                .where('parentIds', arrayContainsAny: candidateIds)
                .limit(3);
      final snap = await query.get().timeout(const Duration(seconds: 10));

      if (snap.docs.isEmpty) return null;
      var chosen = snap.docs.first;
      for (final d in snap.docs) {
        final p = d.data()['parentIds'];
        if (p is List && p.length > 1) {
          chosen = d;
          break;
        }
      }
      var family = Family.fromJson({'id': chosen.id, ...chosen.data()});
      if (family.inviteCode.trim().isEmpty) {
        final repairedCode = _generateInviteCode();
        await _db
            .collection('families')
            .doc(family.id)
            .set({'inviteCode': repairedCode}, SetOptions(merge: true))
            .catchError((_) {});
        family = Family(
          id: family.id,
          primaryParentId: family.primaryParentId,
          parentIds: family.parentIds,
          parentNames: family.parentNames,
          parentPhones: family.parentPhones,
          inviteCode: repairedCode,
          createdAt: family.createdAt,
          organizationId: family.organizationId,
          branchId: family.branchId,
        );
      }
      await syncFamilyParentNames(family);
      _cacheFamilyForUser(user, family);
      return family;
    } catch (e) {
      debugPrint('Error getting current family: $e');
      return null;
    }
  }

  Future<Family> getOrCreateFamily() {
    final user = _ref.read(authControllerProvider);
    if (user == null) {
      return Future<Family>.error(
        Exception('family.user_not_authorized_err'.tr()),
      );
    }
    final canonicalId = resolveCanonicalParentId(user);
    if (_inFlightGetOrCreate != null && _inFlightUserId == canonicalId) {
      return _inFlightGetOrCreate!;
    }

    final future = _getOrCreateFamilyInternal(user, canonicalId);
    _inFlightUserId = canonicalId;
    _inFlightGetOrCreate = future.whenComplete(() {
      if (_inFlightUserId == canonicalId) {
        _inFlightGetOrCreate = null;
        _inFlightUserId = null;
      }
    });
    return _inFlightGetOrCreate!;
  }

  Future<Family> _getOrCreateFamilyInternal(
    AppUser user,
    String canonicalId,
  ) async {
    final existing = await getCurrentFamily();
    if (existing != null && existing.inviteCode.trim().isNotEmpty) {
      return existing;
    }

    final userName = user.name.trim().isNotEmpty
        ? user.name.trim()
        : 'parent.client_fallback'.tr();
    final userPhone = user.phone?.trim();
    final orgId = user.organizationId.trim().isNotEmpty
        ? user.organizationId.trim()
        : 'cityswim';
    final branchId = user.branchId.trim().isNotEmpty
        ? user.branchId.trim()
        : 'kyiv';

    // 1. Prefer server-backed atomic getOrCreateFamily when available
    if (_canUseAuthGateway) {
      try {
        final gatewayFamilyMap = await AuthGatewayClient.getOrCreateFamily(
          userName: userName,
          userPhone: userPhone,
          organizationId: orgId,
          branchId: branchId,
        );
        if (gatewayFamilyMap != null) {
          final parsed = Family.fromJson(gatewayFamilyMap);
          if (parsed.inviteCode.trim().isNotEmpty) {
            _cacheFamilyForUser(user, parsed);
            return parsed;
          }
        }
      } catch (e) {
        debugPrint(
          'AuthGateway.getOrCreateFamily unavailable or failed, falling back to Firestore: $e',
        );
        if (!_hasFirestoreBackend) {
          rethrow;
        }
      }
    }

    // 2. Direct Zero-Trust Firestore fallback using canonical auth UID (`fam_{canonicalId}`)
    final effectiveParentId = canonicalId.isNotEmpty ? canonicalId : user.id;
    final deterministicId = 'fam_$effectiveParentId';
    final docRef = _db.collection('families').doc(deterministicId);
    final inviteCode = _generateInviteCode();

    final parentNames = <String, String>{effectiveParentId: userName};
    final parentPhones = <String, String>{
      if (userPhone != null && userPhone.isNotEmpty)
        effectiveParentId: userPhone,
    };

    final newFamily = Family(
      id: deterministicId,
      primaryParentId: effectiveParentId,
      parentIds: [effectiveParentId],
      parentNames: parentNames,
      parentPhones: parentPhones,
      inviteCode: inviteCode,
      createdAt: DateTime.now(),
      organizationId: orgId,
      branchId: branchId,
    );

    Future<void> writeFamilyDoc() async {
      await docRef
          .set(newFamily.toJson(), SetOptions(merge: true))
          .timeout(const Duration(seconds: 12));
      await _db
          .collection('users')
          .doc(effectiveParentId)
          .set({'familyId': deterministicId}, SetOptions(merge: true))
          .catchError((_) {});
    }

    try {
      await writeFamilyDoc();
    } on FirebaseException catch (err) {
      if (err.code == 'permission-denied' || err.code == 'unauthenticated') {
        final refreshed = await _refreshAuthTokenBestEffort();
        if (refreshed) {
          await writeFamilyDoc();
          _cacheFamilyForUser(user, newFamily);
          return newFamily;
        }
      }
      rethrow;
    }

    _cacheFamilyForUser(user, newFamily);
    return newFamily;
  }

  String _mapGatewayJoinError(String? errorCode, String? fallbackMessage) {
    switch (errorCode) {
      case 'empty_code':
        return 'family.enter_family_code_err'.tr();
      case 'code_not_found':
        return 'family.code_not_found_err'.tr();
      case 'already_in_this_family':
        return 'family.already_in_this_family_err'.tr();
      case 'already_2_parents':
        return 'family.already_2_parents_err'.tr();
      case 'already_in_another_family':
        return 'family.already_in_another_family_err'.tr();
      default:
        return (fallbackMessage != null && fallbackMessage.isNotEmpty)
            ? fallbackMessage
            : 'family.join_error'.tr(args: ['']);
    }
  }

  Future<String?> joinFamily(String rawCode) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return 'family.auth_required_err'.tr();

    final cleanCode = normalizeInviteCode(rawCode);
    if (cleanCode.isEmpty) return 'family.enter_family_code_err'.tr();

    final myName = user.name.trim().isNotEmpty
        ? user.name.trim()
        : 'parent.partner'.tr();
    final myPhone = user.phone?.trim();

    // 1. Prefer server-side atomic joinFamilyByCode (links both parents' `/users.familyId` + `/children` via Admin SDK)
    if (_canUseAuthGateway) {
      try {
        final gatewayRes = await AuthGatewayClient.joinFamilyByCode(
          inviteCode: cleanCode,
          userName: myName,
          userPhone: myPhone,
        );
        if (!gatewayRes.unknownAction) {
          if (gatewayRes.errorCode == null && gatewayRes.errorMessage == null) {
            if (gatewayRes.family != null) {
              _cacheFamilyForUser(user, Family.fromJson(gatewayRes.family!));
            }
            return null; // Success!
          }
          return _mapGatewayJoinError(
            gatewayRes.errorCode,
            gatewayRes.errorMessage,
          );
        }
      } catch (e) {
        debugPrint(
          'AuthGateway.joinFamilyByCode unavailable, falling back to Firestore: $e',
        );
        if (!_hasFirestoreBackend) {
          return 'family.join_error'.tr(args: [e.toString()]);
        }
      }
    }

    // 2. Two-phase Zero-Trust Firestore fallback
    try {
      final canonicalId = resolveCanonicalParentId(user);
      final effectiveMyId = canonicalId.isNotEmpty ? canonicalId : user.id;

      final snap = await _db
          .collection('families')
          .where('inviteCode', isEqualTo: cleanCode)
          .limit(1)
          .get();

      if (snap.docs.isEmpty) {
        return 'family.code_not_found_err'.tr();
      }

      final doc = snap.docs.first;
      final family = Family.fromJson({'id': doc.id, ...doc.data()});

      if (family.parentIds.contains(effectiveMyId) ||
          family.parentIds.contains(user.id)) {
        return 'family.already_in_this_family_err'.tr();
      }

      if (family.parentIds.length >= 2) {
        return 'family.already_2_parents_err'.tr();
      }

      final batch = _db.batch();

      // Check if current user is already in another family
      final myExistingFamily = await getCurrentFamily();
      if (myExistingFamily != null && myExistingFamily.id != family.id) {
        if (myExistingFamily.parentIds.length > 1) {
          return 'family.already_in_another_family_err'.tr();
        } else {
          batch.delete(_db.collection('families').doc(myExistingFamily.id));
        }
      }

      final updatedParentIds = <String>{
        ...family.parentIds,
        effectiveMyId,
      }.toList();
      final updatedParentNames = Map<String, String>.from(family.parentNames);
      final updatedParentPhones = Map<String, String>.from(family.parentPhones);

      updatedParentNames[effectiveMyId] = myName;
      if (myPhone != null && myPhone.isNotEmpty) {
        updatedParentPhones[effectiveMyId] = myPhone;
      }

      batch.update(_db.collection('families').doc(family.id), {
        'parentIds': updatedParentIds,
        'parentNames': updatedParentNames,
        'parentPhones': updatedParentPhones,
      });
      batch.set(
        _db.collection('users').doc(effectiveMyId),
        {'familyId': family.id},
        SetOptions(merge: true),
      );

      // Phase A: Commit family & own user.familyId first (always permitted by Zero-Trust rules)
      await batch.commit();

      _cacheFamilyForUser(
        user,
        Family(
          id: family.id,
          primaryParentId: family.primaryParentId,
          parentIds: updatedParentIds,
          parentNames: updatedParentNames,
          parentPhones: updatedParentPhones,
          inviteCode: family.inviteCode,
          createdAt: family.createdAt,
          organizationId: family.organizationId,
          branchId: family.branchId,
        ),
      );

      // Phase B: Sync own children (and best-effort partner children now that familyId is linked)
      for (final pId in updatedParentIds) {
        try {
          final cSnap = await _db
              .collection('children')
              .where('parentId', isEqualTo: pId)
              .get();
          if (cSnap.docs.isNotEmpty) {
            final childBatch = _db.batch();
            for (final childDoc in cSnap.docs) {
              childBatch.update(childDoc.reference, {
                'parentIds': updatedParentIds,
                'familyId': family.id,
              });
            }
            await childBatch.commit();
          }
        } catch (childErr) {
          debugPrint('Best-effort child sync skipped for $pId: $childErr');
        }
      }

      return null; // Success
    } catch (e) {
      debugPrint('Error joining family: $e');
      return 'family.join_error'.tr(args: [e.toString()]);
    }
  }

  Future<void> leaveOrUnlinkFamily({String? targetParentId}) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return;
    _cacheFamilyForUser(user, null);

    if (_canUseAuthGateway) {
      try {
        final handled = await AuthGatewayClient.leaveFamily(
          targetParentId: targetParentId,
        );
        if (handled) return;
      } catch (e) {
        debugPrint(
          'AuthGateway.leaveFamily unavailable, falling back to Firestore: $e',
        );
        if (!_hasFirestoreBackend) return;
      }
    }

    final family = await getCurrentFamily();
    if (family == null) return;

    final canonicalId = resolveCanonicalParentId(user);
    final effectiveMyId = canonicalId.isNotEmpty ? canonicalId : user.id;
    final idToRemove = targetParentId ?? effectiveMyId;

    final updatedParentIds = family.parentIds
        .where((id) => id != idToRemove)
        .toList();
    final updatedParentNames = Map<String, String>.from(family.parentNames)
      ..remove(idToRemove);
    final updatedParentPhones = Map<String, String>.from(family.parentPhones)
      ..remove(idToRemove);

    final batch = _db.batch();

    if (updatedParentIds.isEmpty) {
      batch.delete(_db.collection('families').doc(family.id));
    } else {
      batch.update(_db.collection('families').doc(family.id), {
        'primaryParentId': updatedParentIds.first,
        'parentIds': updatedParentIds,
        'parentNames': updatedParentNames,
        'parentPhones': updatedParentPhones,
      });
    }
    if (idToRemove == effectiveMyId || idToRemove == user.id) {
      batch.set(
        _db.collection('users').doc(effectiveMyId),
        {'familyId': FieldValue.delete()},
        SetOptions(merge: true),
      );
    }

    await batch.commit();

    // Clean up accessible children records via parentIds constraint (provably permitted by Zero-Trust rules)
    try {
      final childrenSnap = await _db
          .collection('children')
          .where('parentIds', arrayContains: effectiveMyId)
          .get();

      if (childrenSnap.docs.isNotEmpty) {
        final childBatch = _db.batch();
        for (final childDoc in childrenSnap.docs) {
          final childData = childDoc.data();
          final childParentIds = List<String>.from(
            childData['parentIds'] ?? [],
          );
          childParentIds.remove(idToRemove);
          final isOwnedByLeavingParent = childData['parentId'] == idToRemove;
          final childUpdates = <String, dynamic>{
            'parentIds': isOwnedByLeavingParent
                ? [idToRemove]
                : (childParentIds.isNotEmpty
                      ? childParentIds
                      : [if (childData['parentId'] != null) childData['parentId']]),
          };
          if (updatedParentIds.isEmpty || isOwnedByLeavingParent) {
            childUpdates['familyId'] = FieldValue.delete();
          }
          childBatch.update(childDoc.reference, childUpdates);
        }
        await childBatch.commit();
      }
    } catch (e) {
      debugPrint('Best-effort child unlink cleanup skipped: $e');
    }
  }

  Future<({String? error, String? targetUserName})> invitePartnerByPhone(String rawPhone) async {
    final user = _ref.read(authControllerProvider);
    if (user == null) return (error: 'family.auth_required_err'.tr(), targetUserName: null);

    final cleanDigits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.length < 9) {
      return (error: 'family.invalid_phone_err'.tr(), targetUserName: null);
    }

    try {
      // 1. Ensure current user has a family code to invite to
      final myFamily = await getOrCreateFamily();
      if (myFamily.isPaired) {
        return (error: 'family.already_linked_err'.tr(), targetUserName: null);
      }

      // 2. Invite partner via Zero-Trust server lookup (no client-side `/users` dump)
      return await AuthGatewayClient.inviteFamilyPartner(
        rawPhone: rawPhone,
        inviteCode: myFamily.inviteCode,
        senderName: user.name,
        title: 'family.invite_notif_title'.tr(),
        message: 'family.invite_notif_msg'.tr(args: [user.name]),
      );
    } catch (e) {
      debugPrint('Error inviting partner by phone: $e');
      return (error: 'family.send_invite_error'.tr(args: [e.toString()]), targetUserName: null);
    }
  }

  Future<String?> respondToInvite(String notificationId, String inviteCode, bool accept) async {
    try {
      if (accept) {
        final error = await joinFamily(inviteCode);
        if (error != null) return error;

        await FirebaseFirestore.instance.collection('notifications').doc(notificationId).update({
          'status': 'accepted',
        });
        return null;
      } else {
        await FirebaseFirestore.instance.collection('notifications').doc(notificationId).update({
          'status': 'declined',
        });
        return null;
      }
    } catch (e) {
      debugPrint('Error responding to invite: $e');
      return 'family.respond_invite_error'.tr(args: [e.toString()]);
    }
  }

  Future<String?> adminLinkParents(String parentAId, String parentBId) async {
    if (parentAId == parentBId) return 'family.cannot_link_same_account_err'.tr();

    try {
      final db = FirebaseFirestore.instance;
      // 1. Fetch both users
      final userADoc = await db.collection('users').doc(parentAId).get();
      final userBDoc = await db.collection('users').doc(parentBId).get();
      if (!userADoc.exists || !userBDoc.exists) return 'family.client_not_found_err'.tr();

      final userA = userADoc.data()!;
      final userB = userBDoc.data()!;
      final nameA = userA['name'] as String? ?? 'Parent A';
      final nameB = userB['name'] as String? ?? 'Parent B';
      final phoneA = userA['phone'] as String? ?? '';
      final phoneB = userB['phone'] as String? ?? '';

      // 2. Remove solitary families if any
      final existingFamiliesSnap = await db
          .collection('families')
          .where('parentIds', arrayContainsAny: [parentAId, parentBId])
          .get();

      String? targetFamilyId;
      final batch = db.batch();

      for (final doc in existingFamiliesSnap.docs) {
        final data = doc.data();
        final pIds = List<String>.from(data['parentIds'] ?? []);
        if (pIds.length > 1 && (!pIds.contains(parentAId) || !pIds.contains(parentBId))) {
          // If already paired with someone else, error
          if ((pIds.contains(parentAId) && !pIds.contains(parentBId)) ||
              (pIds.contains(parentBId) && !pIds.contains(parentAId))) {
            return 'family.one_client_already_in_family_err'.tr();
          }
        }
        if (targetFamilyId == null) {
          targetFamilyId = doc.id;
        } else {
          batch.delete(doc.reference);
        }
      }

      final docRef = targetFamilyId != null
          ? db.collection('families').doc(targetFamilyId)
          : db.collection('families').doc();

      final code = targetFamilyId != null && existingFamiliesSnap.docs.isNotEmpty
          ? (existingFamiliesSnap.docs.first.data()['inviteCode'] as String? ?? _generateInviteCode())
          : _generateInviteCode();

      final parentIds = [parentAId, parentBId];
      final parentNames = {parentAId: nameA, parentBId: nameB};
      final parentPhones = <String, String>{};
      if (phoneA.isNotEmpty) parentPhones[parentAId] = phoneA;
      if (phoneB.isNotEmpty) parentPhones[parentBId] = phoneB;

      final branchA = (userA['branchId'] as String?)?.trim() ?? '';
      final branchB = (userB['branchId'] as String?)?.trim() ?? '';
      final resolvedBranchId = branchA.isNotEmpty
          ? branchA
          : (branchB.isNotEmpty ? branchB : 'kyiv');
      final orgA = (userA['organizationId'] as String?)?.trim() ?? '';
      final orgB = (userB['organizationId'] as String?)?.trim() ?? '';
      final resolvedOrgId = orgA.isNotEmpty
          ? orgA
          : (orgB.isNotEmpty ? orgB : 'cityswim');

      final family = Family(
        id: docRef.id,
        primaryParentId: parentAId,
        parentIds: parentIds,
        parentNames: parentNames,
        parentPhones: parentPhones,
        inviteCode: code,
        createdAt: DateTime.now(),
        organizationId: resolvedOrgId,
        branchId: resolvedBranchId,
      );

      batch.set(docRef, family.toJson());
      batch.set(
        db.collection('users').doc(parentAId),
        {'familyId': docRef.id},
        SetOptions(merge: true),
      );
      batch.set(
        db.collection('users').doc(parentBId),
        {'familyId': docRef.id},
        SetOptions(merge: true),
      );

      // 3. Update all children of both parents
      final childrenSnap = await db
          .collection('children')
          .where('parentId', whereIn: parentIds)
          .get();

      for (final cDoc in childrenSnap.docs) {
        final cData = cDoc.data();
        final existingChildBranch = (cData['branchId'] as String?)?.trim() ?? '';
        batch.update(cDoc.reference, {
          'parentIds': parentIds,
          'familyId': docRef.id,
          if (existingChildBranch.isEmpty) 'branchId': resolvedBranchId,
          if ((cData['organizationId'] as String?)?.trim().isEmpty ?? true)
            'organizationId': resolvedOrgId,
        });
      }

      await batch.commit();

      return null;
    } catch (e) {
      debugPrint('Error linking parents: $e');
      return 'family.link_error'.tr(args: [e.toString()]);
    }
  }

  Future<void> adminUnlinkFamily(String familyId) async {
    try {
      final db = FirebaseFirestore.instance;
      final familySnap = await db.collection('families').doc(familyId).get();
      final familyParentIds = familySnap.exists
          ? List<String>.from(familySnap.data()?['parentIds'] ?? const [])
          : const <String>[];

      final batch = db.batch();

      for (final pId in familyParentIds) {
        if (pId.trim().isNotEmpty) {
          batch.set(
            db.collection('users').doc(pId),
            {'familyId': FieldValue.delete()},
            SetOptions(merge: true),
          );
        }
      }

      final childrenSnap = await db
          .collection('children')
          .where('familyId', isEqualTo: familyId)
          .get();

      for (final cDoc in childrenSnap.docs) {
        final childData = cDoc.data();
        final originalParentId = childData['parentId'] as String?;
        batch.update(cDoc.reference, {
          if (originalParentId != null && originalParentId.isNotEmpty)
            'parentIds': [originalParentId],
          'familyId': FieldValue.delete(),
        });
      }

      batch.delete(db.collection('families').doc(familyId));
      await batch.commit();
    } catch (e) {
      debugPrint('Error unlinking family: $e');
    }
  }

  /// Automatically purges families whose parents no longer exist in the `users` collection.
  Future<int> cleanupOrphanedFamilies() async {
    try {
      final db = FirebaseFirestore.instance;
      final familiesSnap = await db.collection('families').get();
      int cleanedCount = 0;
      for (final doc in familiesSnap.docs) {
        final data = doc.data();
        final parentIds = List<String>.from(data['parentIds'] ?? []);

        bool hasActiveParent = false;
        for (final pId in parentIds) {
          final uDoc = await db.collection('users').doc(pId).get();
          if (uDoc.exists) {
            hasActiveParent = true;
            break;
          }
        }

        if (!hasActiveParent) {
          final batch = db.batch();
          // No living parents exist in `users` collection!
          batch.delete(doc.reference);
          cleanedCount++;

          // Clean up any remaining children for this orphaned family
          final childrenSnap = await db
              .collection('children')
              .where('familyId', isEqualTo: doc.id)
              .get();
          for (final cDoc in childrenSnap.docs) {
            batch.delete(cDoc.reference);
          }
          await batch.commit();
        }
      }
      if (cleanedCount > 0) {
        debugPrint('[FamilyController] Cleaned up $cleanedCount orphaned families');
      }
      return cleanedCount;
    } catch (e) {
      debugPrint('Error cleaning up orphaned families: $e');
      return 0;
    }
  }
}
