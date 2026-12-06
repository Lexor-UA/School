import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/auth/services/auth_account_linking_service.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/auth/services/auth_staff_lookup_service.dart';
import 'package:swimming_school_app/features/auth/services/avatar_storage_service.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/shared/utils/totp_security_helper.dart';

export 'package:swimming_school_app/features/auth/services/auth_demo_seed_service.dart';

part 'auth_controller.g.dart';

@Riverpod(keepAlive: true)
class AuthController extends _$AuthController {
  bool _isLoggingIn = false;
  bool _isLoggingOut = false;
  StreamSubscription<User?>? _authSub;

  Branch _getEffectiveBranchSync() {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      final branchId = prefs.getString('userBranchId') ??
          prefs.getString('selected_branch_id');
      if (branchId != null) {
        final found =
            Branch.defaultBranches.firstWhereOrNull((b) => b.id == branchId);
        if (found != null) return found;
      }
    } catch (_) {}
    return Branch.kyiv;
  }

  static UserRole _parseVerifiedRole(String? rawRole) {
    switch ((rawRole ?? '').trim()) {
      case 'superAdmin':
      case 'superadmin':
        return UserRole.superAdmin;
      case 'owner':
        return UserRole.owner;
      case 'admin':
        return UserRole.admin;
      case 'coach':
        return UserRole.coach;
      case 'parent':
      default:
        return UserRole.parent;
    }
  }

  @override
  AppUser? build() {
    _authSub?.cancel();
    ref.onDispose(() {
      _authSub?.cancel();
      _authSub = null;
    });

    if (Firebase.apps.isEmpty) {
      return null;
    }

    // Zero-Trust initial state: ONLY restore cached UI profile if Firebase Auth
    // already holds a real non-anonymous session matching that user.
    AppUser? initialUser;
    try {
      final currentFbUser = FirebaseAuth.instance.currentUser;
      final isRetiredSyntheticSession = (currentFbUser?.email ?? '')
          .trim()
          .toLowerCase()
          .endsWith('@cityswim.app');
      final isRecoveryGuestUid = (currentFbUser?.uid ?? '').startsWith('rec_');
      if (currentFbUser != null &&
          !currentFbUser.isAnonymous &&
          !isRecoveryGuestUid &&
          !isRetiredSyntheticSession) {
        final prefs = ref.read(sharedPrefsProvider);
        final unfinishedOnboarding = prefs.getBool('needsOnboarding') == true;
        final cachedJsonStr = prefs.getString('cachedUserJson');
        if (!unfinishedOnboarding &&
            cachedJsonStr != null &&
            cachedJsonStr.isNotEmpty) {
          final json = jsonDecode(cachedJsonStr) as Map<String, dynamic>;
          final cached = AppUser.fromJson(json);
          final isUnfinishedParent = cached.role == UserRole.parent &&
              prefs.getBool('needsOnboarding') == null &&
              (cached.phone == null || cached.phone!.trim().isEmpty);
          if (cached.id == currentFbUser.uid && !isUnfinishedParent) {
            initialUser = cached;
          }
        }
      }
    } catch (e) {
      debugPrint('Error restoring initial user in build(): $e');
    }

    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (_isLoggingOut || _isLoggingIn) return;

      // Never auto-authenticate or elevate privileges from SharedPreferences / localStorage.
      // Anonymous & recovery_guest sessions are used strictly for isolated password-recovery chat threads.
      if (user == null || user.isAnonymous || user.uid.startsWith('rec_')) {
        state = null;
        await _syncRoleToPrefs(null);
        return;
      }

      Map<String, dynamic> claims = const {};
      try {
        final tokenResult = await user.getIdTokenResult();
        claims = tokenResult.claims ?? const {};
      } catch (_) {}

      if (claims['recoveryOnly'] == true ||
          (claims['role'] as String?)?.trim() == 'recovery_guest') {
        state = null;
        await _syncRoleToPrefs(null);
        return;
      }

      final claimAppUserId = (claims['appUserId'] as String?)?.trim();
      final userEmailLower = (user.email ?? '').trim().toLowerCase();
      if (userEmailLower.endsWith('@cityswim.app') &&
          (claimAppUserId == null || claimAppUserId.isEmpty)) {
        // Retire pre-Zero-Trust synthetic iOS Keychain sessions so the user re-authenticates cleanly
        await _rollbackFailedFirebaseSignIn();
        return;
      }
      final effectiveId =
          (claimAppUserId != null && claimAppUserId.isNotEmpty)
              ? claimAppUserId
              : user.uid;
      final claimRole = _parseVerifiedRole(claims['role'] as String?);

      final prefs = await SharedPreferences.getInstance();
      final hasUnfinishedParentOnboarding =
          claimRole == UserRole.parent && prefs.getBool('needsOnboarding') == true;

      bool hasCachedState = state != null && state!.id == effectiveId;
      if (!hasCachedState && !hasUnfinishedParentOnboarding && claimRole != UserRole.parent) {
        final effectiveName =
            (user.displayName != null && user.displayName!.trim().isNotEmpty)
                ? user.displayName!.trim()
                : (prefs.getString('userName') ??
                    AuthErrorLocalizer.trKey('auth.default_user'));
        final effectivePhoto = user.photoURL ??
            'https://ui-avatars.com/api/?name=${Uri.encodeComponent(effectiveName)}&background=0284c7&color=ffffff';
        final effectiveBranch = _getEffectiveBranchSync();
        final branchId = (claims['branchId'] as String?)?.trim().isNotEmpty == true
            ? (claims['branchId'] as String).trim()
            : (prefs.getString('userBranchId') ?? effectiveBranch.id);

        state = AppUser(
          id: effectiveId,
          name: effectiveName,
          role: claimRole,
          avatarUrl: effectivePhoto,
          branchId: branchId,
          branchIds: [branchId],
          organizationId: effectiveBranch.organizationId,
        );
        hasCachedState = true;
      }

      await _fetchUserFromFirestore(
        effectiveId,
        claimRole: claimRole,
        hasCachedState: hasCachedState,
      );
      if (state != null) {
        await _syncRoleToPrefs(state);
      }
    });

    return initialUser;
  }

  Future<void> syncCurrentAuthUserDoc() async {
    await _syncAuthUserDoc(state);
  }

  Future<void> _syncRoleToPrefs(AppUser? user) async {
    final prefs = await SharedPreferences.getInstance();
    if (user != null) {
      await prefs.setString('userRole', user.role.name);
      await prefs.setString('clientId', user.id);
      await prefs.setString('userName', user.name);
      await prefs.setString('userBranchId', user.branchId);
      await prefs.setString('userOrgId', user.organizationId);
      try {
        await prefs.setString('cachedUserJson', jsonEncode(user.toJson()));
      } catch (e) {
        debugPrint('Error caching user json: $e');
      }
      if (!kIsWeb && Firebase.apps.isNotEmpty) {
        try {
          FirebaseCrashlytics.instance.setUserIdentifier(user.id);
          FirebaseCrashlytics.instance.setCustomKey('role', user.role.name);
          FirebaseCrashlytics.instance.setCustomKey('branchId', user.branchId);
          FirebaseCrashlytics.instance.setCustomKey('userName', user.name);
        } catch (_) {}
      }
    } else {
      await prefs.remove('userRole');
      await prefs.remove('clientId');
      await prefs.remove('mockUserId');
      await prefs.remove('userName');
      await prefs.remove('userBranchId');
      await prefs.remove('userOrgId');
      await prefs.remove('cachedUserJson');
      if (!kIsWeb && Firebase.apps.isNotEmpty) {
        try {
          FirebaseCrashlytics.instance.setUserIdentifier('guest');
          FirebaseCrashlytics.instance.setCustomKey('role', 'none');
          FirebaseCrashlytics.instance.setCustomKey('branchId', 'none');
          FirebaseCrashlytics.instance.setCustomKey('userName', 'guest');
        } catch (_) {}
      }
    }
  }

  Future<void> _syncAuthUserDoc(AppUser? user) async {
    if (user == null || Firebase.apps.isEmpty) return;
    try {
      final fbUser = FirebaseAuth.instance.currentUser;
      if (fbUser == null || fbUser.isAnonymous || fbUser.uid != user.id) {
        return;
      }
      if (user.role != UserRole.parent) {
        return;
      }
      final branch = user.branchId.isNotEmpty ? user.branchId : 'kyiv';
      final branchList = user.branchIds.isNotEmpty ? user.branchIds : [branch];
      await FirebaseFirestore.instance
          .collection('users')
          .doc(fbUser.uid)
          .set({
            'id': fbUser.uid,
            'name': user.name,
            'branchId': branch,
            'branchIds': branchList,
            if (user.phone != null && user.phone!.isNotEmpty)
              'phone': user.phone,
            if (fbUser.email != null) 'email': fbUser.email,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .catchError((e) {
            debugPrint('Error syncing auth user doc: $e');
          });
    } catch (e) {
      debugPrint('Exception in _syncAuthUserDoc: $e');
    }
  }

  Future<void> _rollbackFailedFirebaseSignIn({
    bool deleteNewlyCreatedAuthUser = false,
  }) async {
    state = null;
    await _syncRoleToPrefs(null);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('needsOnboarding');
    } catch (_) {}

    if (Firebase.apps.isEmpty) return;
    try {
      if (deleteNewlyCreatedAuthUser) {
        await FirebaseAuth.instance.currentUser?.delete().catchError((_) {});
      }
    } catch (_) {}
    try {
      await FirebaseAuth.instance
          .signOut()
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
    try {
      await GoogleSignIn.instance
          .signOut()
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> _fetchUserFromFirestore(
    String uid, {
    UserRole claimRole = UserRole.parent,
    bool hasCachedState = false,
  }) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get(const GetOptions(source: Source.serverAndCache));

      if (doc.exists && doc.data() != null) {
        final rawData = Map<String, dynamic>.from(doc.data()!);
        rawData.remove('password');
        rawData.remove('totpSecret');
        // Always enforce canonical Firestore doc.id (`uid` / `effectiveAuthUserId`)
        // so `AppUser.id` never drifts from `request.auth.uid` / `appUserId` due to stale inner fields.
        rawData['id'] = doc.id;

        final fetchedUser = AppUser.fromJson(rawData);
        if (fetchedUser.role == UserRole.parent) {
          final hasOnboardingFlag = rawData['onboardingCompleted'] == true;
          final hasPhone =
              (rawData['phone'] as String?)?.trim().isNotEmpty == true;
          bool isCompleted = hasOnboardingFlag || hasPhone;
          if (!isCompleted) {
            try {
              final subsSnap = await FirebaseFirestore.instance
                  .collection('subscriptions')
                  .where('userId', isEqualTo: uid)
                  .limit(1)
                  .get();
              if (subsSnap.docs.isNotEmpty) {
                isCompleted = true;
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .set({'onboardingCompleted': true}, SetOptions(merge: true));
              }
            } catch (_) {}
          }
          final prefs = await SharedPreferences.getInstance();
          final isActiveOnboardingSession =
              state != null &&
              state!.id == uid &&
              prefs.getBool('needsOnboarding') == true;
          if (!isCompleted && !_isLoggingIn && !isActiveOnboardingSession) {
            // Unfinished registration draft on cold start — sign out cleanly so Login screen opens.
            await _rollbackFailedFirebaseSignIn();
            return;
          }
          state = fetchedUser;
          await prefs.setBool('needsOnboarding', !isCompleted);
        } else {
          state = fetchedUser;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('needsOnboarding', false);
        }
        await _syncRoleToPrefs(state);
      } else {
        final prefsForDraft = await SharedPreferences.getInstance();
        final isActiveOnboardingDraft =
            state != null &&
            state!.id == uid &&
            prefsForDraft.getBool('needsOnboarding') == true;
        if (claimRole == UserRole.parent &&
            !_isLoggingIn &&
            !isActiveOnboardingDraft) {
          // No completed profile in `/users` on passive startup — sign out cleanly.
          await _rollbackFailedFirebaseSignIn();
          return;
        }

        final currentAuthUser = FirebaseAuth.instance.currentUser;
        if (currentAuthUser != null &&
            !currentAuthUser.isAnonymous &&
            currentAuthUser.uid == uid) {
          final prefs = await SharedPreferences.getInstance();
          final effectiveBranch = _getEffectiveBranchSync();
          final branchId =
              prefs.getString('userBranchId') ?? effectiveBranch.id;
          final name = (currentAuthUser.displayName != null &&
                  currentAuthUser.displayName!.trim().isNotEmpty)
              ? currentAuthUser.displayName!.trim()
              : (prefs.getString('userName') ??
                  AuthErrorLocalizer.trKey('auth.default_user'));
          final avatar = currentAuthUser.photoURL ??
              'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=0284c7&color=ffffff';

          // Never infer staff privileges from unverified email substrings.
          state = AppUser(
            id: uid,
            name: name,
            role: claimRole,
            avatarUrl: avatar,
            branchId: branchId,
            branchIds: [branchId],
            organizationId: effectiveBranch.organizationId,
          );
          await _syncRoleToPrefs(state);
          return;
        }

        if (!_isLoggingIn && !hasCachedState) {
          await _rollbackFailedFirebaseSignIn();
        }
      }
    } catch (e) {
      debugPrint('Error fetching user data: $e');
      if (state == null && !hasCachedState) {
        await _rollbackFailedFirebaseSignIn();
      }
    }
  }

  static bool canAutoMergeByUnverifiedPhone(
    Map<String, dynamic> candidateData, {
    String? currentUserEmail,
  }) =>
      AuthAccountLinkingService.canAutoMergeByUnverifiedPhone(
        candidateData,
        currentUserEmail: currentUserEmail,
      );

  static bool canAutoMergeByEmail(
    Map<String, dynamic> candidateData, {
    required bool emailVerified,
    Iterable<String> providerIds = const <String>[],
  }) =>
      AuthAccountLinkingService.canAutoMergeByEmail(
        candidateData,
        emailVerified: emailVerified,
        providerIds: providerIds,
      );

  Future<void> signInWithGoogle() async {
    try {
      _isLoggingIn = true;
      String? clientId;
      if (kIsWeb) {
        clientId =
            '720928546774-fm9fipmt88b2uqp2n5cbogq6r0gg1l1u.apps.googleusercontent.com';
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        clientId =
            '720928546774-5q4bbigk2gjgh90qblrbk2gp2smecifp.apps.googleusercontent.com';
      }
      await GoogleSignIn.instance.initialize(
        clientId: clientId,
        serverClientId: kIsWeb
            ? null
            : '720928546774-fm9fipmt88b2uqp2n5cbogq6r0gg1l1u.apps.googleusercontent.com',
      );

      GoogleSignInAccount? googleUser;
      try {
        googleUser = await GoogleSignIn.instance.authenticate();
      } catch (authErr) {
        final errStr = authErr.toString();
        if (errStr.contains('canceled') ||
            errStr.contains('cancelled') ||
            errStr.contains('sign_in_canceled') ||
            errStr.contains('GetCredentialCancellationException') ||
            errStr.contains('The user canceled') ||
            errStr.contains('popup_closed_by_user') ||
            (errStr.contains('16') && errStr.contains('cancel'))) {
          return;
        }
        final isNetworkOrTokenErr = errStr.contains('-1017') ||
            errStr.contains('org.openid.appauth.general') ||
            errStr.contains('Connection error') ||
            errStr.contains('Network') ||
            errStr.contains('network_error') ||
            errStr.contains('kCFErrorDomainCFNetwork');
        if (isNetworkOrTokenErr) {
          debugPrint(
            'Retrying Google Sign In after network token error: $authErr',
          );
          await GoogleSignIn.instance.signOut().catchError((_) {});
          await Future.delayed(const Duration(milliseconds: 1000));
          await GoogleSignIn.instance.initialize(
            clientId: clientId,
            serverClientId: kIsWeb
                ? null
                : '720928546774-fm9fipmt88b2uqp2n5cbogq6r0gg1l1u.apps.googleusercontent.com',
          );
          googleUser = await GoogleSignIn.instance.authenticate();
        } else {
          rethrow;
        }
      }

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final fbUser = userCredential.user;
      if (fbUser != null) {
        final prefs = await SharedPreferences.getInstance();
        final effectiveBranch = _getEffectiveBranchSync();
        final assignedBranchId =
            prefs.getString('userBranchId') ?? effectiveBranch.id;

        final googleName = (fbUser.displayName != null &&
                fbUser.displayName!.trim().isNotEmpty)
            ? fbUser.displayName!.trim()
            : (googleUser.displayName != null &&
                    googleUser.displayName!.trim().isNotEmpty
                ? googleUser.displayName!.trim()
                : AuthErrorLocalizer.trKey('auth.default_user'));
        final googlePhoto = fbUser.photoURL ?? googleUser.photoUrl;
        final googleEmail = fbUser.email ?? googleUser.email;
        final defaultAvatar =
            (googlePhoto != null && googlePhoto.isNotEmpty) ? googlePhoto : '';

        final finalUserData =
            await AuthAccountLinkingService.findOrMergeExistingClient(
          newUid: fbUser.uid,
          email: googleEmail,
          phone: fbUser.phoneNumber,
          name: googleName,
          avatarUrl: defaultAvatar,
          assignedBranchId: assignedBranchId,
          organizationId: effectiveBranch.organizationId,
        );

        state = AppUser.fromJson(finalUserData);
        await _syncRoleToPrefs(state);
      }
    } catch (e) {
      debugPrint('Error during Google Sign In: $e');
      await _rollbackFailedFirebaseSignIn();
      rethrow;
    } finally {
      _isLoggingIn = false;
    }
  }

  Future<void> signInWithApple() async {
    try {
      _isLoggingIn = true;

      final AuthorizationCredentialAppleID appleCredential =
          await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        webAuthenticationOptions: WebAuthenticationOptions(
          clientId: 'city.swim.school.signin',
          redirectUri:
              Uri.parse('https://city-swim.firebaseapp.com/__/auth/handler'),
        ),
      );

      final OAuthCredential credential = OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        accessToken: appleCredential.authorizationCode,
      );

      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final fbUser = userCredential.user;

      if (fbUser != null) {
        final prefs = await SharedPreferences.getInstance();
        final effectiveBranch = _getEffectiveBranchSync();
        final assignedBranchId =
            prefs.getString('userBranchId') ?? effectiveBranch.id;

        final appleName = (fbUser.displayName != null &&
                fbUser.displayName!.trim().isNotEmpty)
            ? fbUser.displayName!.trim()
            : (appleCredential.givenName != null
                ? '${appleCredential.givenName} ${appleCredential.familyName ?? ''}'
                    .trim()
                : AuthErrorLocalizer.trKey('auth.default_apple_user'));

        final appleEmail = fbUser.email ?? appleCredential.email;
        final defaultAvatar =
            'https://ui-avatars.com/api/?name=${Uri.encodeComponent(appleName)}&background=000000&color=ffffff';

        final finalUserData =
            await AuthAccountLinkingService.findOrMergeExistingClient(
          newUid: fbUser.uid,
          email: appleEmail,
          phone: fbUser.phoneNumber,
          name: appleName,
          avatarUrl: defaultAvatar,
          assignedBranchId: assignedBranchId,
          organizationId: effectiveBranch.organizationId,
        );

        state = AppUser.fromJson(finalUserData);
        await _syncRoleToPrefs(state);
      }
    } catch (e) {
      debugPrint('Error during Apple Sign In: $e');
      await _rollbackFailedFirebaseSignIn();
      rethrow;
    } finally {
      _isLoggingIn = false;
    }
  }

  bool isStaffLoginIdentifier(String rawLogin) =>
      AuthStaffLookupService.isStaffLoginIdentifier(rawLogin);

  static String _resolveCanonicalGatewayUserId(AuthGatewaySignInResult res, {String fallback = ''}) {
    final claimId = (res.claims['appUserId'] as String?)?.trim();
    if (claimId != null && claimId.isNotEmpty) return claimId;
    if (Firebase.apps.isNotEmpty) {
      final authUid = FirebaseAuth.instance.currentUser?.uid.trim();
      if (authUid != null && authUid.isNotEmpty) return authUid;
    }
    final payloadId = (res.user['id'] as String?)?.trim();
    if (payloadId != null && payloadId.isNotEmpty) return payloadId;
    return fallback;
  }

  Future<void> _applyVerifiedStaffSignIn(AuthGatewaySignInResult res) async {
    final userMap = Map<String, dynamic>.from(res.user);
    final docId = _resolveCanonicalGatewayUserId(res, fallback: 'staff');
    userMap['id'] = docId;

    final role = _parseVerifiedRole(
      (res.claims['role'] as String?) ?? (userMap['role'] as String?),
    );
    userMap['role'] = role.name;

    final branchId = (userMap['branchId'] as String?)?.trim().isNotEmpty == true
        ? (userMap['branchId'] as String).trim()
        : ((res.claims['branchId'] as String?)?.trim() ?? 'kyiv');
    userMap['branchId'] = branchId;
    if (userMap['branchIds'] is! List || (userMap['branchIds'] as List).isEmpty) {
      userMap['branchIds'] = [branchId];
    }

    state = AppUser.fromJson(userMap);
    await _syncRoleToPrefs(state);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('needsOnboarding', false);
    if (role == UserRole.admin || role == UserRole.coach) {
      await prefs.setString('userBranchId', branchId);
      await prefs.setString('selected_branch_id', branchId);
    }
  }

  /// Авторизує співробітника (Owner, Admin, Coach) за допомогою активованого 6-значного TOTP-коду.
  Future<void> signInStaffWithTotp({
    required String login,
    required String totpCode,
  }) async {
    final cleanLogin = login.trim();
    final cleanCode = totpCode.replaceAll(RegExp(r'\D'), '');
    if (cleanLogin.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_enter_staff_login'));
    }
    if (cleanCode.length != 6) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_enter_totp_code'));
    }

    _isLoggingIn = true;
    try {
      final result = await AuthGatewayClient.signInStaffWithTotp(
        login: cleanLogin,
        totpCode: cleanCode,
      );
      await _applyVerifiedStaffSignIn(result);
    } finally {
      _isLoggingIn = false;
    }
  }

  /// Скидає прив'язку Google Authenticator для співробітника через серверний `authGateway`.
  Future<StaffTotpStatus> resetStaffTotp(
    String staffId, {
    required String loginId,
    required String displayName,
    required String role,
  }) {
    return AuthGatewayClient.manageStaffTotp(
      staffId: staffId,
      subAction: 'reset',
      loginId: loginId,
      displayName: displayName,
      role: role,
    );
  }

  /// Авторизує службовий персонал (Owner, Admin будь-якої філії, Coach) через серверний `authGateway`.
  Future<void> signInStaffWithPassword({
    required String login,
    required String password,
  }) async {
    final cleanLogin = login.trim();
    final cleanPassword = password.trim();
    if (cleanLogin.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_enter_staff_login'));
    }
    if (cleanPassword.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_enter_password'));
    }

    _isLoggingIn = true;
    try {
      final result = await AuthGatewayClient.signInStaffWithPassword(
        login: cleanLogin,
        password: cleanPassword,
      );
      await _applyVerifiedStaffSignIn(result);
    } finally {
      _isLoggingIn = false;
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    _isLoggingIn = true;
    try {
      final cleanInput = email.trim();
      final login = cleanInput.toLowerCase();

      if (isStaffLoginIdentifier(login)) {
        await signInStaffWithPassword(login: cleanInput, password: password);
        return;
      }

      if (!login.contains('@') || login.startsWith('client')) {
        final result = await AuthGatewayClient.signInClientWithLogin(
          login: cleanInput,
          password: password,
        );
        final userMap = Map<String, dynamic>.from(result.user);
        final canonicalId = _resolveCanonicalGatewayUserId(result);
        if (canonicalId.isNotEmpty) {
          userMap['id'] = canonicalId;
        }
        state = AppUser.fromJson(userMap);
        await _syncRoleToPrefs(state);
        final prefs = await SharedPreferences.getInstance();
        final hasPhone =
            (userMap['phone'] as String?)?.trim().isNotEmpty == true;
        final isCompleted = userMap['onboardingCompleted'] == true || hasPhone;
        await prefs.setBool('needsOnboarding', !isCompleted);
        return;
      }

      UserCredential? fbAuthCred;
      FirebaseAuthException? primaryAuthEx;
      try {
        fbAuthCred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: cleanInput,
          password: password.trim(),
        );
      } on FirebaseAuthException catch (authEx) {
        primaryAuthEx = authEx;
      }

      if (fbAuthCred?.user != null) {
        final fbUser = fbAuthCred!.user!;
        try {
          final effectiveBranch = _getEffectiveBranchSync();
          final prefs = await SharedPreferences.getInstance();
          final assignedBranchId =
              prefs.getString('userBranchId') ?? effectiveBranch.id;
          final defaultName = (fbUser.displayName != null &&
                  fbUser.displayName!.trim().isNotEmpty)
              ? fbUser.displayName!.trim()
              : AuthErrorLocalizer.trKey('auth.default_client');
          final avatarUrl = fbUser.photoURL ??
              'https://ui-avatars.com/api/?name=${Uri.encodeComponent(defaultName)}&background=0284c7&color=ffffff';

          final syncedData =
              await AuthAccountLinkingService.findOrMergeExistingClient(
            newUid: fbUser.uid,
            email: fbUser.email ?? login,
            phone: fbUser.phoneNumber,
            name: defaultName,
            avatarUrl: avatarUrl,
            assignedBranchId: assignedBranchId,
            organizationId: effectiveBranch.organizationId,
          );
          state = AppUser.fromJson(syncedData);
          await _syncRoleToPrefs(state);
          return;
        } catch (syncErr) {
          await _rollbackFailedFirebaseSignIn();
          rethrow;
        }
      }

      // Fallback for admin-provisioned client accounts whose loginId/email is stored in `/user_secrets`
      try {
        final fallbackResult = await AuthGatewayClient.signInClientWithLogin(
          login: cleanInput,
          password: password,
        );
        final fallbackMap = Map<String, dynamic>.from(fallbackResult.user);
        final canonicalId = _resolveCanonicalGatewayUserId(fallbackResult);
        if (canonicalId.isNotEmpty) {
          fallbackMap['id'] = canonicalId;
        }
        state = AppUser.fromJson(fallbackMap);
        await _syncRoleToPrefs(state);
        return;
      } catch (_) {}

      if (primaryAuthEx != null) {
        if (primaryAuthEx.code == 'wrong-password' ||
            primaryAuthEx.code == 'invalid-credential') {
          throw Exception(
            AuthErrorLocalizer.trKey('auth.err_invalid_credentials'),
          );
        } else if (primaryAuthEx.code == 'user-not-found') {
          throw Exception(AuthErrorLocalizer.trKey('auth.err_user_not_found'));
        } else if (primaryAuthEx.code == 'user-disabled') {
          throw Exception(
            AuthErrorLocalizer.trKey('auth.err_account_disabled'),
          );
        } else if (primaryAuthEx.code == 'too-many-requests') {
          throw Exception(
            AuthErrorLocalizer.trKey('auth.err_too_many_attempts'),
          );
        }
      }
      throw Exception(AuthErrorLocalizer.trKey('auth.err_invalid_credentials'));
    } catch (e) {
      debugPrint('Error during Sign In: $e');
      rethrow;
    } finally {
      _isLoggingIn = false;
    }
  }

  Future<AppUser> registerParentWithPhoneOrEmail({
    required String name,
    required String phone,
    required String password,
    String? email,
    String? branchId,
  }) async {
    _isLoggingIn = true;
    bool createdFirebaseUser = false;
    try {
      final userEmail = (email ?? phone).trim().toLowerCase();
      if (userEmail.isEmpty ||
          !userEmail.contains('@') ||
          !userEmail.contains('.')) {
        throw Exception(AuthErrorLocalizer.trKey('auth.enter_valid_email'));
      }
      if (userEmail.endsWith('@cityswim.app')) {
        throw Exception(AuthErrorLocalizer.trKey('auth.err_reserved_domain'));
      }
      if (password.trim().length < 6) {
        throw Exception(AuthErrorLocalizer.trKey('auth.password_min_length'));
      }

      UserCredential authCredential;
      try {
        authCredential =
            await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: userEmail,
          password: password.trim(),
        );
        createdFirebaseUser = authCredential.user != null;
      } on FirebaseAuthException catch (authEx) {
        if (authEx.code == 'email-already-in-use') {
          // If the user started registration previously, got interrupted before finishing
          // onboarding, and re-submits the exact same Email + Password, seamlessly resume!
          try {
            authCredential =
                await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: userEmail,
              password: password.trim(),
            );
          } catch (_) {
            throw Exception(
              AuthErrorLocalizer.trKey('auth.err_email_already_in_use'),
            );
          }
        } else if (authEx.code == 'weak-password') {
          throw Exception(AuthErrorLocalizer.trKey('auth.password_min_length'));
        } else if (authEx.code == 'invalid-email') {
          throw Exception(AuthErrorLocalizer.trKey('auth.enter_valid_email'));
        } else {
          debugPrint('FirebaseAuth createUser error: $authEx');
          throw Exception(AuthErrorLocalizer.localize(authEx));
        }
      }

      final fbUser = authCredential.user;
      if (fbUser == null) {
        throw Exception(
          AuthErrorLocalizer.trKey('auth.err_profile_not_resolved'),
        );
      }

      try {
        await fbUser.updateDisplayName(name.trim());
        if (createdFirebaseUser) {
          await fbUser.sendEmailVerification();
        }
      } catch (_) {}

      final parts = name.trim().split(' ').where((s) => s.isNotEmpty).toList();
      final avatarInitials = parts.isNotEmpty
          ? (parts.length > 1 ? '${parts[0][0]}+${parts[1][0]}' : parts[0][0])
          : 'Client';
      final avatarUrl =
          'https://ui-avatars.com/api/?name=$avatarInitials&background=0284c7&color=ffffff';

      final effectiveBranch = _getEffectiveBranchSync();
      final effectiveBranchId = branchId ?? effectiveBranch.id;

      // Sync profile & mint verified `parent` Custom Claims on server (no unverified email merge!)
      final rawSyncedData = await AuthGatewayClient.syncAuthenticatedSession(
        email: userEmail,
        name: name.trim(),
        avatarUrl: avatarUrl,
        branchId: effectiveBranchId,
        organizationId: effectiveBranch.organizationId,
        onboardingCompleted: false,
      );
      final syncedData = Map<String, dynamic>.from(rawSyncedData)
        ..remove('__childrenSaved')
        ..remove('__claimableProfileFound');

      final newUser = AppUser.fromJson({
        'name': name.trim(),
        'role': 'parent',
        'loginId': userEmail,
        'email': userEmail,
        'avatarUrl': avatarUrl,
        'branchId': effectiveBranchId,
        'branchIds': [effectiveBranchId],
        'organizationId': effectiveBranch.organizationId,
        ...syncedData,
        'id': fbUser.uid,
      });

      final isAlreadyCompleted = syncedData['onboardingCompleted'] == true ||
          ((syncedData['phone'] as String?)?.trim().isNotEmpty == true);

      state = newUser;
      await _syncRoleToPrefs(state);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('needsOnboarding', !isAlreadyCompleted);

      return newUser;
    } catch (e) {
      debugPrint('Registration error: $e');
      if (createdFirebaseUser) {
        await _rollbackFailedFirebaseSignIn(deleteNewlyCreatedAuthUser: true);
      }
      rethrow;
    } finally {
      _isLoggingIn = false;
    }
  }

  Future<void> logout() async {
    _isLoggingOut = true;
    try {
      final outgoingUserId = state?.id;
      final outgoingAuthUid = Firebase.apps.isNotEmpty
          ? FirebaseAuth.instance.currentUser?.uid
          : null;

      if (Firebase.apps.isNotEmpty) {
        final targetIds = <String>{
          if (outgoingUserId != null && outgoingUserId.trim().isNotEmpty)
            outgoingUserId.trim(),
          if (outgoingAuthUid != null && outgoingAuthUid.trim().isNotEmpty)
            outgoingAuthUid.trim(),
        };
        String? deviceToken;
        try {
          deviceToken = ref.read(sharedPrefsProvider).getString('last_fcm_device_token');
          await ref.read(sharedPrefsProvider).remove('last_fcm_device_token');
        } catch (_) {}
        if (!kIsWeb && (deviceToken == null || deviceToken.trim().isEmpty)) {
          try {
            deviceToken = await FirebaseMessaging.instance
                .getToken()
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
        for (final docId in targetIds) {
          try {
            final tokenClean = deviceToken?.trim() ?? '';
            final updates = <String, dynamic>{
              if (tokenClean.isNotEmpty)
                'fcmTokens': FieldValue.arrayRemove([tokenClean])
              else
                'fcmToken': FieldValue.delete(),
            };
            await FirebaseFirestore.instance
                .collection('users')
                .doc(docId)
                .update(updates)
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
        if (!kIsWeb) {
          try {
            await FirebaseMessaging.instance
                .deleteToken()
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
      }

      state = null;
      await _syncRoleToPrefs(null);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mockUserId');
      await prefs.remove('clientId');
      await prefs.remove('userName');
      await prefs.remove('cachedUserJson');
      await prefs.remove('needsOnboarding');
      await prefs.remove('userRole');

      if (Firebase.apps.isNotEmpty) {
        try {
          await FirebaseAuth.instance
              .signOut()
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
        try {
          await GoogleSignIn.instance
              .signOut()
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
    } finally {
      _isLoggingOut = false;
    }
  }

  /// Permanently deletes the signed-in client (`parent`) account via `authGateway`
  /// (Apple App Store Guideline 5.1.1(v) & Google Play Account Deletion compliance).
  Future<void> deleteOwnAccount() async {
    final currentUser = state;
    if (currentUser != null && currentUser.role != UserRole.parent) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_permission_denied'));
    }

    _isLoggingOut = true;
    try {
      final canCallGateway = AuthGatewayClient.debugTransportOverride != null ||
          (Firebase.apps.isNotEmpty &&
              FirebaseAuth.instance.currentUser != null &&
              !FirebaseAuth.instance.currentUser!.isAnonymous);

      bool handledByServer = false;
      if (canCallGateway) {
        handledByServer = await AuthGatewayClient.deleteOwnAccount();
      }

      if (!handledByServer && Firebase.apps.isNotEmpty) {
        final fbUser = FirebaseAuth.instance.currentUser;
        final targetId = currentUser?.id ?? fbUser?.uid;
        if (targetId != null && targetId.trim().isNotEmpty) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(targetId.trim())
                .delete();
          } catch (_) {}
        }
        try {
          await fbUser?.delete();
        } catch (_) {}
      }

      state = null;
      await _syncRoleToPrefs(null);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mockUserId');
      await prefs.remove('clientId');
      await prefs.remove('userName');
      await prefs.remove('cachedUserJson');
      await prefs.remove('needsOnboarding');
      await prefs.remove('userRole');
      await prefs.remove('last_fcm_device_token');

      if (Firebase.apps.isNotEmpty) {
        try {
          await FirebaseMessaging.instance
              .deleteToken()
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
        try {
          await FirebaseAuth.instance
              .signOut()
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
        try {
          await GoogleSignIn.instance
              .signOut()
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
    } finally {
      _isLoggingOut = false;
    }
  }

  Future<void> updateAvatar(
    Uint8List bytes, {
    VoidCallback? onSuccess,
    void Function(String)? onError,
  }) async {
    final currentAuthUser = FirebaseAuth.instance.currentUser;
    final effectiveId = state?.id ?? currentAuthUser?.uid;
    if (effectiveId == null) {
      if (onError != null) {
        onError(AuthErrorLocalizer.trKey('auth.err_profile_not_resolved'));
      }
      return;
    }

    final user = state;
    final previousAvatarUrl = user?.avatarUrl;
    try {
      if (user != null) {
        state = user.copyWith(avatarBytes: bytes);
      }

      final newUrl = await AvatarStorageService.uploadAvatarWithFallback(
        userId: effectiveId,
        bytes: bytes,
      );

      await AvatarStorageService.syncAvatarUrlToFirestore(
        userId: effectiveId,
        avatarUrl: newUrl,
        isCoach: user?.role == UserRole.coach,
      );

      AvatarStorageService.deletePreviousStorageAvatarBestEffort(
        previousAvatarUrl,
        newAvatarUrl: newUrl,
      );

      if (user != null) {
        state = user.copyWith(avatarUrl: newUrl, avatarBytes: null);
      } else {
        final prefs = await SharedPreferences.getInstance();
        final effectiveBranch = _getEffectiveBranchSync();
        state = AppUser(
          id: effectiveId,
          name: currentAuthUser?.displayName ??
              (prefs.getString('userName') ??
                  AuthErrorLocalizer.trKey('auth.default_user')),
          role: UserRole.parent,
          avatarUrl: newUrl,
          branchId: effectiveBranch.id,
          branchIds: [effectiveBranch.id],
          organizationId: effectiveBranch.organizationId,
        );
      }
      await _syncRoleToPrefs(state);
      if (onSuccess != null) onSuccess();
    } catch (e) {
      debugPrint('Error uploading avatar: $e');
      if (onError != null) onError(AuthErrorLocalizer.localize(e));
      if (user != null && state?.id == user.id) {
        state = user;
      }
    }
  }

  Future<void> completeOnboarding(
    String name,
    String phone, {
    String? branchId,
    int? age,
    String? goal,
    String? level,
    bool isAdultOnly = false,
    List<Map<String, dynamic>>? children,
    String? childName,
    dynamic childAge,
  }) async {
    _isLoggingIn = true;
    try {
      final currentAuthUser =
          Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser : null;
      final prefs = await SharedPreferences.getInstance();
      final effectiveBranch = _getEffectiveBranchSync();

      final targetId =
          currentAuthUser?.uid ?? state?.id ?? prefs.getString('clientId');
      if (targetId == null || targetId.trim().isEmpty) {
        throw Exception(
          AuthErrorLocalizer.trKey('auth.err_profile_not_resolved'),
        );
      }

      final assignedBranchId = branchId ??
          (state != null && state!.branchId.isNotEmpty
              ? state!.branchId
              : (prefs.getString('userBranchId') ?? effectiveBranch.id));
      final organizationId = effectiveBranch.organizationId;
      final avatarUrl = state?.avatarUrl ??
          currentAuthUser?.photoURL ??
          'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=0284c7&color=ffffff';

      // Server-side phone linking, unique clientN loginId assignment, atomic child creation & Custom Claims update
      final rawSyncedUserData = await AuthGatewayClient.syncAuthenticatedSession(
        email: currentAuthUser?.email,
        phone: phone,
        name: name,
        avatarUrl: avatarUrl,
        branchId: assignedBranchId,
        organizationId: organizationId,
        age: age,
        swimmingGoal: goal,
        swimmingLevel: level,
        isAdultOnly: isAdultOnly,
        onboardingCompleted: true,
        children: isAdultOnly ? null : children,
        childName: isAdultOnly ? null : childName,
        childAge: isAdultOnly ? null : childAge,
      );
      final childrenSavedOnServer =
          rawSyncedUserData['__childrenSaved'] == true;
      final syncedUserData = Map<String, dynamic>.from(rawSyncedUserData)
        ..remove('__childrenSaved')
        ..remove('__claimableProfileFound');

      final updatedUser = AppUser.fromJson({
        'name': name,
        'role': 'parent',
        'phone': phone,
        'avatarUrl': avatarUrl,
        'branchId': assignedBranchId,
        'branchIds': [assignedBranchId],
        'organizationId': organizationId,
        ...syncedUserData,
        'id': currentAuthUser?.uid ?? targetId,
      });

      final resolvedBranchId = updatedUser.branchId.isNotEmpty
          ? updatedUser.branchId
          : assignedBranchId;

      if (!isAdultOnly && !childrenSavedOnServer) {
        await AuthAccountLinkingService.saveOnboardingChildren(
          parentId: updatedUser.id,
          branchId: resolvedBranchId,
          organizationId: updatedUser.organizationId,
          isAdultOnly: isAdultOnly,
          children: children,
          childName: childName,
          childAge: childAge,
        );
      }

      await prefs.setBool('needsOnboarding', false);
      await prefs.setString('selected_branch_id', resolvedBranchId);
      await prefs.setString('userBranchId', resolvedBranchId);

      state = updatedUser;
      await _syncRoleToPrefs(state);
    } catch (e) {
      debugPrint('Error completing onboarding: $e');
      rethrow;
    } finally {
      _isLoggingIn = false;
    }
  }

  /// Links an existing reception-created parent card via Variant A credential verification
  /// (`login` + `password`) and hydrates the authenticated user session.
  Future<AppUser> claimExistingClientProfile({
    required String login,
    required String password,
  }) async {
    _isLoggingIn = true;
    try {
      final currentAuthUser =
          Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser : null;
      final claimedData = await AuthGatewayClient.claimExistingClientProfile(
        login: login,
        password: password,
      );
      final targetUid =
          currentAuthUser?.uid ??
          (claimedData['id'] as String?) ??
          state?.id ??
          '';
      final effectiveUser = AppUser.fromJson({
        ...claimedData,
        'role': claimedData['role'] ?? 'parent',
        'id': targetUid,
      });
      final resolvedBranchId = effectiveUser.branchId.isNotEmpty
          ? effectiveUser.branchId
          : _getEffectiveBranchSync().id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('needsOnboarding', false);
      await prefs.setString('selected_branch_id', resolvedBranchId);
      await prefs.setString('userBranchId', resolvedBranchId);
      state = effectiveUser;
      await _syncRoleToPrefs(effectiveUser);
      return effectiveUser;
    } finally {
      _isLoggingIn = false;
    }
  }

  Future<void> deleteAvatar() async {
    if (state == null) return;

    try {
      final user = state!;
      final previousAvatarUrl = user.avatarUrl;
      final newUrl =
          'https://ui-avatars.com/api/?name=${Uri.encodeComponent(user.name)}';

      state = user.copyWith(avatarUrl: newUrl, avatarBytes: null);
      await _syncRoleToPrefs(state);

      await AvatarStorageService.syncAvatarUrlToFirestore(
        userId: user.id,
        avatarUrl: newUrl,
        isCoach: user.role == UserRole.coach,
      );

      AvatarStorageService.deletePreviousStorageAvatarBestEffort(
        previousAvatarUrl,
        newAvatarUrl: newUrl,
      );
    } catch (e) {
      debugPrint('Error deleting avatar: $e');
    }
  }

  /// Зміна активної філії для клієнта зі збереженням суворої філіальної ізоляції
  Future<void> updateClientBranch(String newBranchId) async {
    if (state == null) return;
    final user = state!;
    final prefs = ref.read(sharedPrefsProvider);

    final updatedBranchIds = user.branchIds.contains(newBranchId)
        ? user.branchIds
        : [...user.branchIds, newBranchId];

    final updatedUser = user.copyWith(
      branchId: newBranchId,
      branchIds: updatedBranchIds,
    );

    state = updatedUser;
    await prefs.setString('selected_branch_id', newBranchId);
    await prefs.setString('userBranchId', newBranchId);
    await _syncRoleToPrefs(updatedUser);

    try {
      final fbUser = Firebase.apps.isNotEmpty
          ? FirebaseAuth.instance.currentUser
          : null;
      if (AuthGatewayClient.debugTransportOverride != null ||
          (fbUser != null && !fbUser.isAnonymous)) {
        await AuthGatewayClient.switchClientBranch(newBranchId);
      }
    } catch (e) {
      debugPrint('Error updating branch via gateway: $e');
    }
  }
}
