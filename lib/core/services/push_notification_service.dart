import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/core/config/app_environment.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';

const String kLastFcmDeviceTokenPrefKey = 'last_fcm_device_token';

/// Global key used to display Cyber-Luxe foreground push banners without requiring local BuildContext.
final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

// Handle background messages at the top level
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: AppEnvironmentConfig.firebaseOptions);
  debugPrint('Handling a background message: ${message.messageId}');
}

final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  return PushNotificationService(ref);
});

class PushNotificationService {
  final Ref _ref;
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  AppUser? _currentUser;
  String? _lastKnownToken;
  bool _initialized = false;

  PushNotificationService(this._ref) {
    _ref.listen<AppUser?>(authControllerProvider, (previous, next) {
      if (next?.id != previous?.id) {
        _currentUser = next;
        if (next != null) {
          _updateUserToken();
        }
      }
    });
  }

  /// Pure deterministic resolver mapping an FCM `data` payload to an internal GoRouter path.
  static String resolveTargetRouteForPayload(
    Map<String, dynamic> data,
    AppUser? user,
  ) {
    final explicitRoute = (data['route'] as String?)?.trim() ?? '';
    if (explicitRoute.startsWith('/') && !explicitRoute.startsWith('//')) {
      final redirect = resolveRouteGuardRedirect(
        matchedLocation: explicitRoute,
        user: user,
      );
      return redirect ?? explicitRoute;
    }

    if (user == null) {
      return '/?skipSplash=true';
    }

    final actionType = (data['actionType'] as String?)?.trim().toLowerCase() ?? '';
    final notifType = (data['type'] as String?)?.trim().toLowerCase() ?? '';
    final dialogId = (data['dialogId'] as String?)?.trim() ?? '';
    final senderId = (data['senderId'] as String?)?.trim() ?? '';

    if (actionType == 'chat' ||
        actionType == 'coach_chat' ||
        notifType == 'chat_push') {
      if ((user.role == UserRole.admin || user.isOwnerOrSuperAdmin) &&
          dialogId.isNotEmpty) {
        final query = <String, String>{
          'dialogId': dialogId,
          if (senderId.isNotEmpty) 'clientId': senderId,
        };
        return Uri(path: '/admin/chat', queryParameters: query).toString();
      }
      return homeRouteForRole(user.role);
    }

    return homeRouteForRole(user.role);
  }

  /// Clears ONLY this device's FCM token on logout so other active devices of the user continue receiving pushes.
  Future<void> clearDeviceToken({Iterable<String>? outgoingUserIds}) async {
    _currentUser = null;
    if (Firebase.apps.isEmpty) return;

    String? tokenToRemove = _lastKnownToken;
    try {
      final prefs = _ref.read(sharedPrefsProvider);
      tokenToRemove ??= prefs.getString(kLastFcmDeviceTokenPrefKey);
      await prefs.remove(kLastFcmDeviceTokenPrefKey);
    } catch (_) {}

    if (kIsWeb && AppEnvironmentConfig.firebaseVapidKey == null) {
      return;
    }

    try {
      tokenToRemove ??= await _fcm
          .getToken(vapidKey: kIsWeb ? AppEnvironmentConfig.firebaseVapidKey : null)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}

    if (outgoingUserIds != null &&
        tokenToRemove != null &&
        tokenToRemove.trim().isNotEmpty) {
      for (final uid in outgoingUserIds) {
        if (uid.trim().isEmpty) continue;
        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(uid.trim())
              .update({
                'fcmTokens': FieldValue.arrayRemove([tokenToRemove.trim()]),
              })
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
    }

    _lastKnownToken = null;
    try {
      await _fcm.deleteToken().timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Notice: FCM deleteToken skipped/failed: $e');
    }
  }

  Future<void> initialize() async {
    if (_initialized || Firebase.apps.isEmpty) return;

    // On Web, only initialize FCM if a VAPID key is configured via --dart-define=FIREBASE_VAPID_KEY
    if (kIsWeb && AppEnvironmentConfig.firebaseVapidKey == null) {
      return;
    }

    _initialized = true;

    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    }

    try {
      final settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        if (!kIsWeb) {
          await _fcm.setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          );

          if (defaultTargetPlatform == TargetPlatform.iOS) {
            await _fcm.getAPNSToken();
          }
        }

        await _updateUserToken();

        _fcm.onTokenRefresh.listen((newToken) {
          _saveTokenToFirestore(newToken);
        });

        // Foreground message: show sleek Cyber-Luxe banner on Android / Web
        // (iOS already presents native system banner via setForegroundNotificationPresentationOptions)
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          if (defaultTargetPlatform != TargetPlatform.iOS) {
            _showForegroundBanner(message);
          }
        });

        // Tap on background notification -> route to target screen
        FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationNavigation);

        // Cold-start launch from terminated notification tap
        final initialMessage = await _fcm.getInitialMessage();
        if (initialMessage != null) {
          _handleNotificationNavigation(initialMessage);
        }
      }
    } catch (e) {
      debugPrint('Failed to initialize push notifications: $e');
    }
  }

  void _handleNotificationNavigation(RemoteMessage message) {
    try {
      final user = _ref.read(authControllerProvider);
      final targetRoute = resolveTargetRouteForPayload(message.data, user);
      _ref.read(goRouterProvider).go(targetRoute);
    } catch (e) {
      debugPrint('Error navigating from push notification: $e');
    }
  }

  void _showForegroundBanner(RemoteMessage message) {
    final notification = message.notification;
    final title = notification?.title?.trim() ?? '';
    final body = notification?.body?.trim() ?? '';
    if (title.isEmpty && body.isEmpty) return;

    final messenger = appScaffoldMessengerKey.currentState;
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF0A2238),
        elevation: 10,
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
        content: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            messenger.hideCurrentSnackBar();
            _handleNotificationNavigation(message);
          },
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Color(0xFF00E5FF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    if (body.isNotEmpty)
                      Text(
                        body,
                        maxLines: 3,
                        overflow: TextOverflow.fade,
                        style: const TextStyle(
                          color: Color(0xFFB0D4EC),
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateUserToken() async {
    try {
      final token = await _fcm.getToken(
        vapidKey: kIsWeb ? AppEnvironmentConfig.firebaseVapidKey : null,
      );
      if (token != null && token.trim().isNotEmpty) {
        await _saveTokenToFirestore(token.trim());
      }
    } catch (e) {
      debugPrint('Error getting FCM token: $e');
    }
  }

  Future<void> _saveTokenToFirestore(String token) async {
    _lastKnownToken = token;
    try {
      final prefs = _ref.read(sharedPrefsProvider);
      await prefs.setString(kLastFcmDeviceTokenPrefKey, token);
    } catch (_) {}

    _currentUser ??= _ref.read(authControllerProvider);
    if (_currentUser == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUser!.id)
          .set({
            'fcmToken': token,
            'fcmTokens': FieldValue.arrayUnion([token]),
            'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
      debugPrint('FCM Token saved for user ${_currentUser!.id}');
    } catch (e) {
      debugPrint('Error saving FCM token to Firestore: $e');
    }
  }
}
