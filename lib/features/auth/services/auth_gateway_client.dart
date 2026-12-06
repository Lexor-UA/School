import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/features/auth/utils/auth_error_localizer.dart';
import 'package:swimming_school_app/shared/utils/totp_security_helper.dart';

/// Result returned by server-verified custom-token sign-in actions.
class AuthGatewaySignInResult {
  final String customToken;
  final Map<String, dynamic> user;
  final Map<String, dynamic> claims;

  const AuthGatewaySignInResult({
    required this.customToken,
    required this.user,
    required this.claims,
  });
}

/// Zero-Trust client to the regional `authGateway` Cloud Function (`europe-west1`).
///
/// Replaces all hardcoded `@cityswim.app` technical passwords, client-side `/users`
/// credential scans, and deterministic TOTP seeds with server-verified custom tokens
/// and Firebase Custom Claims.
class AuthGatewayClient {
  AuthGatewayClient._();

  static const String _region = 'europe-west1';

  /// Optional test hook allowing offline unit tests to intercept gateway calls.
  static Future<Map<String, dynamic>> Function(
    Map<String, dynamic> payload, {
    bool requireAuth,
  })?
  debugTransportOverride;

  static Uri get gatewayUri {
    final projectId = AppEnvironmentConfig.firebaseOptions.projectId.trim();
    final effectiveProject = projectId.isNotEmpty ? projectId : 'city-swim';
    return Uri.parse(
      'https://$_region-$effectiveProject.cloudfunctions.net/authGateway',
    );
  }

  static Future<Map<String, dynamic>> _post(
    Map<String, dynamic> payload, {
    bool requireAuth = false,
  }) async {
    if (debugTransportOverride != null) {
      return debugTransportOverride!(payload, requireAuth: requireAuth);
    }

    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
    };

    if (requireAuth) {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception(AuthErrorLocalizer.trKey('auth.err_session_expired'));
      }
      final idToken = await currentUser.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw Exception(AuthErrorLocalizer.trKey('auth.err_session_expired'));
      }
      headers['Authorization'] = 'Bearer $idToken';
    }

    final response = await http
        .post(gatewayUri, headers: headers, body: jsonEncode(payload))
        .timeout(const Duration(seconds: 20));

    Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      decoded = raw is Map<String, dynamic>
          ? raw
          : Map<String, dynamic>.from(raw as Map);
    } catch (_) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['ok'] != true) {
      final serverMessage = (decoded['error'] as String?)?.trim();
      throw Exception(
        (serverMessage != null && serverMessage.isNotEmpty)
            ? AuthErrorLocalizer.localize(serverMessage)
            : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
      );
    }

    return decoded;
  }

  /// Authenticates a staff member (`owner`, `admin`, `coach`) by login & password
  /// and signs into Firebase Auth with a server-minted Custom Token.
  static Future<AuthGatewaySignInResult> signInStaffWithPassword({
    required String login,
    required String password,
  }) async {
    final res = await _post({
      'action': 'staffSignIn',
      'login': login.trim(),
      'password': password.trim(),
    });

    final token = (res['customToken'] as String?)?.trim() ?? '';
    if (token.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }

    final cred = await FirebaseAuth.instance.signInWithCustomToken(token);
    await cred.user?.getIdToken(true);

    return AuthGatewaySignInResult(
      customToken: token,
      user: Map<String, dynamic>.from(res['user'] as Map? ?? const {}),
      claims: Map<String, dynamic>.from(res['claims'] as Map? ?? const {}),
    );
  }

  /// Authenticates a staff member using an explicitly enabled 6-digit TOTP code.
  static Future<AuthGatewaySignInResult> signInStaffWithTotp({
    required String login,
    required String totpCode,
  }) async {
    final res = await _post({
      'action': 'staffTotpSignIn',
      'login': login.trim(),
      'totpCode': totpCode.replaceAll(RegExp(r'\D'), ''),
    });

    final token = (res['customToken'] as String?)?.trim() ?? '';
    if (token.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }

    final cred = await FirebaseAuth.instance.signInWithCustomToken(token);
    await cred.user?.getIdToken(true);

    return AuthGatewaySignInResult(
      customToken: token,
      user: Map<String, dynamic>.from(res['user'] as Map? ?? const {}),
      claims: Map<String, dynamic>.from(res['claims'] as Map? ?? const {}),
    );
  }

  /// Authenticates a client by custom `loginId` (`clientN`) or phone + password.
  static Future<AuthGatewaySignInResult> signInClientWithLogin({
    required String login,
    required String password,
  }) async {
    final res = await _post({
      'action': 'clientLoginSignIn',
      'login': login.trim(),
      'password': password.trim(),
    });

    final token = (res['customToken'] as String?)?.trim() ?? '';
    if (token.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }

    final cred = await FirebaseAuth.instance.signInWithCustomToken(token);
    await cred.user?.getIdToken(true);

    return AuthGatewaySignInResult(
      customToken: token,
      user: Map<String, dynamic>.from(res['user'] as Map? ?? const {}),
      claims: Map<String, dynamic>.from(res['claims'] as Map? ?? const {}),
    );
  }

  /// Synchronizes an OAuth / Email+Password parent session on the server,
  /// safely linking pre-created client cards ONLY when ownership is verified,
  /// and minting `role` / `branchId` Custom Claims on the caller's token.
  static Future<Map<String, dynamic>> syncAuthenticatedSession({
    String? email,
    String? phone,
    required String name,
    required String avatarUrl,
    required String branchId,
    required String organizationId,
    int? age,
    String? swimmingGoal,
    String? swimmingLevel,
    bool? isAdultOnly,
    bool? onboardingCompleted,
    List<Map<String, dynamic>>? children,
    String? childName,
    dynamic childAge,
  }) async {
    final res = await _post({
      'action': 'syncAuthenticatedSession',
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      'name': name.trim(),
      'avatarUrl': avatarUrl.trim(),
      'branchId': branchId.trim(),
      'organizationId': organizationId.trim(),
      'age': ?age,
      if (swimmingGoal != null && swimmingGoal.trim().isNotEmpty)
        'swimmingGoal': swimmingGoal.trim(),
      if (swimmingLevel != null && swimmingLevel.trim().isNotEmpty)
        'swimmingLevel': swimmingLevel.trim(),
      'isAdultOnly': ?isAdultOnly,
      'onboardingCompleted': ?onboardingCompleted,
      if (children != null && children.isNotEmpty) 'children': children,
      if (childName != null && childName.trim().isNotEmpty)
        'childName': childName.trim(),
      'childAge': ?childAge,
    }, requireAuth: true);

    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
    }
    final userMap = Map<String, dynamic>.from(res['user'] as Map? ?? const {});
    if (res['childrenSaved'] == true) {
      userMap['__childrenSaved'] = true;
    }
    if (res['claimableProfileFound'] == true) {
      userMap['__claimableProfileFound'] = true;
    }
    return userMap;
  }

  /// Links an existing reception-created parent card to the caller's OAuth / Firebase Auth account
  /// after proving ownership with the card's issued `loginId` (or phone) and `password` (Variant A).
  static Future<Map<String, dynamic>> claimExistingClientProfile({
    required String login,
    required String password,
  }) async {
    final res = await _post({
      'action': 'claimExistingClientProfile',
      'login': login.trim(),
      'password': password.trim(),
    }, requireAuth: true);

    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
    }
    return Map<String, dynamic>.from(res['user'] as Map? ?? const {});
  }

  /// Switches the authenticated client's active branch via `authGateway`
  /// so `/users`, `/children`, and Firebase Custom Claims stay synchronized.
  static Future<void> switchClientBranch(String branchId) async {
    await _post({
      'action': 'switchClientBranch',
      'branchId': branchId.trim().toLowerCase(),
    }, requireAuth: true);
    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
    }
  }

  /// Atomically allocates the next sequential `clientN` loginId via `/system_counters/client_login_seq`
  /// on the server without scanning `/users` on the client.
  static Future<String> allocateClientLoginId() async {
    final res = await _post(
      {'action': 'allocateClientLoginId'},
      requireAuth: true,
    );
    final loginId = (res['loginId'] as String?)?.trim().toLowerCase() ?? '';
    if (loginId.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }
    return loginId;
  }

  /// Stores or updates a user's password hash in server-only `/user_secrets/{targetUserId}`
  /// and removes any legacy plaintext/hashed `password` field from `/users` & `/coaches`.
  static Future<void> manageCredentials({
    required String targetUserId,
    String? loginId,
    String? password,
    String? role,
    String? branchId,
    List<String>? branchIds,
  }) async {
    await _post({
      'action': 'manageCredentials',
      'targetUserId': targetUserId.trim(),
      if (loginId != null && loginId.trim().isNotEmpty)
        'loginId': loginId.trim().toLowerCase(),
      if (password != null && password.trim().isNotEmpty)
        'password': password.trim(),
      if (role != null && role.trim().isNotEmpty) 'role': role.trim(),
      if (branchId != null && branchId.trim().isNotEmpty)
        'branchId': branchId.trim(),
      'branchIds': ?branchIds,
    }, requireAuth: true);
  }

  /// Fetches/initializes, activates, or resets a staff member's TOTP secret in `/user_secrets`.
  static Future<StaffTotpStatus> manageStaffTotp({
    required String staffId,
    String subAction = 'getOrInit',
    String? loginId,
    String? displayName,
    String? role,
    String? totpCode,
  }) async {
    final res = await _post({
      'action': 'manageStaffTotp',
      'staffId': staffId.trim(),
      'subAction': subAction,
      if (loginId != null && loginId.trim().isNotEmpty)
        'loginId': loginId.trim(),
      if (displayName != null && displayName.trim().isNotEmpty)
        'displayName': displayName.trim(),
      if (role != null && role.trim().isNotEmpty) 'role': role.trim(),
      if (totpCode != null && totpCode.trim().isNotEmpty)
        'totpCode': totpCode.trim(),
    }, requireAuth: true);

    final secret = (res['secret'] as String?)?.trim() ?? '';
    final effectiveLogin =
        (res['loginId'] as String?)?.trim() ?? loginId ?? staffId;
    return StaffTotpStatus(
      userId: (res['userId'] as String?)?.trim() ?? staffId,
      loginId: effectiveLogin,
      displayName:
          (res['displayName'] as String?)?.trim() ??
          displayName ??
          effectiveLogin,
      role: (res['role'] as String?)?.trim() ?? role ?? 'coach',
      totpEnabled: res['totpEnabled'] == true,
      secret: secret,
      otpAuthUri:
          (res['otpAuthUri'] as String?)?.trim() ??
          TotpSecurityHelper.buildOtpAuthUri(
            accountName: effectiveLogin,
            secret: secret,
          ),
    );
  }

  /// Sends a family invite notification by phone via server lookup without exposing `/users`.
  static Future<({String? error, String? targetUserName})> inviteFamilyPartner({
    required String rawPhone,
    required String inviteCode,
    required String senderName,
    required String title,
    required String message,
  }) async {
    if (debugTransportOverride != null) {
      final decoded = await _post({
        'action': 'inviteFamilyPartner',
        'rawPhone': rawPhone,
        'inviteCode': inviteCode,
        'senderName': senderName,
        'title': title,
        'message': message,
      }, requireAuth: true);
      if (decoded['ok'] == true) {
        return (
          error: null,
          targetUserName: decoded['targetUserName'] as String?,
        );
      }
      final rawErr = (decoded['error'] as String?)?.trim();
      return (
        error: (rawErr != null && rawErr.isNotEmpty)
            ? AuthErrorLocalizer.localize(rawErr)
            : AuthErrorLocalizer.trKey('auth.err_invitation_failed'),
        targetUserName: decoded['targetUserName'] as String?,
      );
    }

    if (FirebaseAuth.instance.currentUser == null) {
      return (
        error: AuthErrorLocalizer.trKey('auth.err_session_expired'),
        targetUserName: null,
      );
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    final idToken = await currentUser?.getIdToken();
    final response = await http
        .post(
          gatewayUri,
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            if (idToken != null) 'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({
            'action': 'inviteFamilyPartner',
            'rawPhone': rawPhone,
            'inviteCode': inviteCode,
            'senderName': senderName,
            'title': title,
            'message': message,
          }),
        )
        .timeout(const Duration(seconds: 20));

    final raw = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final decoded = Map<String, dynamic>.from(raw);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['ok'] == true) {
      return (
        error: null,
        targetUserName: decoded['targetUserName'] as String?,
      );
    }
    final rawErr = (decoded['error'] as String?)?.trim();
    return (
      error: (rawErr != null && rawErr.isNotEmpty)
          ? AuthErrorLocalizer.localize(rawErr)
          : AuthErrorLocalizer.trKey('auth.err_invitation_failed'),
      targetUserName: decoded['targetUserName'] as String?,
    );
  }

  /// Graduates a 16+ child into an adult account atomically on the server.
  static Future<String> graduateChildToAdult({
    required String childId,
    required String cleanPhone,
    String? password,
    bool transferRemainingSubscriptions = true,
  }) async {
    final res = await _post({
      'action': 'graduateChildToAdult',
      'childId': childId.trim(),
      'cleanPhone': cleanPhone.trim(),
      if (password != null && password.trim().isNotEmpty)
        'password': password.trim(),
      'transferRemainingSubscriptions': transferRemainingSubscriptions,
    }, requireAuth: true);
    final targetUserId = (res['targetUserId'] as String?)?.trim() ?? '';
    if (targetUserId.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }
    return targetUserId;
  }

  static Future<Map<String, dynamic>> _postRawAuthenticated(
    Map<String, dynamic> payload,
  ) async {
    if (debugTransportOverride != null) {
      try {
        final res = await debugTransportOverride!(payload, requireAuth: true);
        return {'statusCode': 200, ...res};
      } catch (e) {
        return {'statusCode': 500, 'ok': false, 'error': e.toString()};
      }
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return {
        'statusCode': 401,
        'ok': false,
        'errorCode': 'unauthenticated',
        'error': AuthErrorLocalizer.trKey('auth.err_session_expired'),
      };
    }
    String? idToken = await currentUser.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      return {
        'statusCode': 401,
        'ok': false,
        'errorCode': 'unauthenticated',
        'error': AuthErrorLocalizer.trKey('auth.err_session_expired'),
      };
    }

    Future<http.Response> sendWithToken(String token) {
      return http
          .post(
            gatewayUri,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));
    }

    http.Response response = await sendWithToken(idToken);
    if (response.statusCode == 401) {
      try {
        final refreshed = await currentUser.getIdToken(true);
        if (refreshed != null && refreshed.isNotEmpty) {
          response = await sendWithToken(refreshed);
        }
      } catch (_) {}
    }

    final raw = jsonDecode(utf8.decode(response.bodyBytes));
    final decoded = raw is Map<String, dynamic>
        ? raw
        : Map<String, dynamic>.from(raw as Map);
    return {'statusCode': response.statusCode, ...decoded};
  }

  static bool _isUnknownGatewayAction(Map<String, dynamic> rawResponse) {
    final err = (rawResponse['error'] as String?) ?? '';
    return err.contains('Unknown action');
  }

  /// Gets or creates the caller's solitary/paired `/families` record via `authGateway`.
  /// Returns `null` if the deployed `authGateway` does not yet support `getOrCreateFamily`.
  static Future<Map<String, dynamic>?> getOrCreateFamily({
    required String userName,
    String? userPhone,
    required String organizationId,
    required String branchId,
  }) async {
    final res = await _postRawAuthenticated({
      'action': 'getOrCreateFamily',
      'userName': userName.trim(),
      if (userPhone != null && userPhone.trim().isNotEmpty)
        'userPhone': userPhone.trim(),
      'organizationId': organizationId.trim(),
      'branchId': branchId.trim(),
    });
    if (_isUnknownGatewayAction(res)) {
      return null;
    }
    if (res['ok'] == true && res['family'] is Map) {
      return Map<String, dynamic>.from(res['family'] as Map);
    }
    final err = (res['error'] as String?)?.trim();
    throw Exception(
      (err != null && err.isNotEmpty)
          ? AuthErrorLocalizer.localize(err)
          : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
    );
  }

  /// Atomically joins an existing family by `FAM-XXXXXX` invite code on the server.
  static Future<({
    bool unknownAction,
    String? errorCode,
    String? errorMessage,
    Map<String, dynamic>? family,
  })> joinFamilyByCode({
    required String inviteCode,
    required String userName,
    String? userPhone,
  }) async {
    final res = await _postRawAuthenticated({
      'action': 'joinFamilyByCode',
      'inviteCode': inviteCode.trim(),
      'userName': userName.trim(),
      if (userPhone != null && userPhone.trim().isNotEmpty)
        'userPhone': userPhone.trim(),
    });
    if (_isUnknownGatewayAction(res)) {
      return (
        unknownAction: true,
        errorCode: null,
        errorMessage: null,
        family: null,
      );
    }
    if (res['ok'] == true) {
      return (
        unknownAction: false,
        errorCode: null,
        errorMessage: null,
        family: res['family'] is Map
            ? Map<String, dynamic>.from(res['family'] as Map)
            : null,
      );
    }
    return (
      unknownAction: false,
      errorCode: (res['errorCode'] as String?)?.trim(),
      errorMessage: (res['error'] as String?)?.trim(),
      family: null,
    );
  }

  /// Atomically unlinks a parent from the caller's family on the server.
  /// Returns `false` if the deployed `authGateway` does not yet support `leaveFamily`.
  static Future<bool> leaveFamily({String? targetParentId}) async {
    final res = await _postRawAuthenticated({
      'action': 'leaveFamily',
      if (targetParentId != null && targetParentId.trim().isNotEmpty)
        'targetParentId': targetParentId.trim(),
    });
    if (_isUnknownGatewayAction(res)) {
      return false;
    }
    if (res['ok'] == true) {
      return true;
    }
    final err = (res['error'] as String?)?.trim();
    throw Exception(
      (err != null && err.isNotEmpty)
          ? AuthErrorLocalizer.localize(err)
          : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
    );
  }

  /// Creates or updates a `/children` document via `authGateway` (Admin SDK) with canonical
  /// parent/family ownership resolution. Returns `null` if the deployed `authGateway` does
  /// not yet support `saveChild` so callers can seamlessly fall back to direct Firestore.
  static Future<Map<String, dynamic>?> saveChild({
    String? childId,
    bool isUpdate = false,
    required String name,
    int? age,
    DateTime? birthDate,
    String? colorHex,
    String? notes,
    String? goal,
    String? branchId,
    String? organizationId,
  }) async {
    final res = await _postRawAuthenticated({
      'action': 'saveChild',
      if (childId != null && childId.trim().isNotEmpty)
        'childId': childId.trim(),
      'isUpdate': isUpdate,
      'name': name.trim(),
      'age': ?age,
      if (birthDate != null) 'birthDate': birthDate.toIso8601String(),
      if (colorHex != null && colorHex.trim().isNotEmpty)
        'colorHex': colorHex.trim(),
      if (notes != null) 'notes': notes.trim(),
      if (goal != null && goal.trim().isNotEmpty) 'goal': goal.trim(),
      if (branchId != null && branchId.trim().isNotEmpty)
        'branchId': branchId.trim(),
      if (organizationId != null && organizationId.trim().isNotEmpty)
        'organizationId': organizationId.trim(),
    });
    if (_isUnknownGatewayAction(res)) {
      return null;
    }
    if (res['ok'] == true && res['child'] is Map) {
      return Map<String, dynamic>.from(res['child'] as Map);
    }
    final err = (res['error'] as String?)?.trim();
    throw Exception(
      (err != null && err.isNotEmpty)
          ? AuthErrorLocalizer.localize(err)
          : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
    );
  }

  /// Atomically deletes a `/children` document via `authGateway`, safely unenrolling from
  /// future unattended classes and refunding passes back onto `/subscriptions`.
  /// Returns `false` if the deployed `authGateway` does not yet support `deleteChild`.
  static Future<bool> deleteChild({required String childId}) async {
    final res = await _postRawAuthenticated({
      'action': 'deleteChild',
      'childId': childId.trim(),
    });
    if (_isUnknownGatewayAction(res)) {
      return false;
    }
    if (res['ok'] == true) {
      return true;
    }
    final err = (res['error'] as String?)?.trim();
    throw Exception(
      (err != null && err.isNotEmpty)
          ? AuthErrorLocalizer.localize(err)
          : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
    );
  }

  /// Issues a strictly-scoped guest custom token (`role: 'recovery_guest'`,
  /// `recoveryOnly: true`) so clients who cannot sign in (and when global
  /// anonymous auth is disabled) can chat securely inside `/chats/recovery_{uid}`.
  static Future<String?> ensureRecoveryGuestSession({
    String? existingGuestUid,
  }) async {
    final res = await _post({
      'action': 'issueRecoveryGuestToken',
      if (existingGuestUid != null && existingGuestUid.trim().isNotEmpty)
        'existingGuestUid': existingGuestUid.trim(),
    });
    final token = (res['customToken'] as String?)?.trim() ?? '';
    if (token.isEmpty) {
      throw Exception(AuthErrorLocalizer.trKey('auth.err_server_unavailable'));
    }
    final cred = await FirebaseAuth.instance.signInWithCustomToken(token);
    await cred.user?.getIdToken(true);
    final guestUid = (res['guestUid'] as String?)?.trim();
    if (guestUid != null && guestUid.isNotEmpty) {
      return guestUid;
    }
    return cred.user?.uid;
  }

  /// Atomically deletes the authenticated parent's own account, credentials, solo children,
  /// and future class bookings via `authGateway` while preserving historical coach attendance.
  /// Returns `false` if the deployed `authGateway` does not yet support `deleteOwnAccount`.
  static Future<bool> deleteOwnAccount() async {
    final res = await _postRawAuthenticated({'action': 'deleteOwnAccount'});
    if (_isUnknownGatewayAction(res)) {
      return false;
    }
    if (res['ok'] == true) {
      return true;
    }
    final err = (res['error'] as String?)?.trim();
    throw Exception(
      (err != null && err.isNotEmpty)
          ? AuthErrorLocalizer.localize(err)
          : AuthErrorLocalizer.trKey('auth.err_server_unavailable'),
    );
  }
}
