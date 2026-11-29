import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/controllers/auth_controller.dart';
import '../../features/auth/models/app_user.dart';
import '../../features/auth/presentation/role_selection_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/password_recovery_screen.dart';
import '../../features/parent/presentation/parent_main.dart';
import '../../features/coach/presentation/coach_main.dart';
import '../../features/admin/presentation/admin_main.dart';
import '../../features/owner/presentation/owner_main.dart';
import '../../features/owner/presentation/owner_reports_screen.dart';
import '../../features/owner/presentation/owner_staff_screen.dart';
import '../../features/owner/presentation/owner_payouts_screen.dart';

import '../../features/admin/presentation/admin_chat_screen.dart';
import '../../features/tenancy/controllers/tenancy_controller.dart';
import '../../features/tenancy/presentation/aquatix_lab_super_admin_screen.dart';
import '../../shared/widgets/legal_documents_sheet.dart';

/// Returns the default home portal route for a verified [UserRole].
String homeRouteForRole(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return '/superadmin';
    case UserRole.owner:
      return '/owner';
    case UserRole.admin:
      return '/admin';
    case UserRole.coach:
      return '/coach';
    case UserRole.parent:
      return '/parent';
  }
}

/// Normalizes custom-scheme (`cityswim://register/warsaw`, `cityswim://payment/return?order_id=1`)
/// and HTTPS Universal/App Links (`https://cityswim.app/register/warsaw`) into canonical
/// internal `GoRouter` paths (`/register/warsaw`, `/payment/return?order_id=1`).
String? normalizeIncomingDeepLinkUri(Uri uri) {
  final scheme = uri.scheme.trim().toLowerCase();
  if (scheme == 'cityswim') {
    final host = uri.host.trim();
    final rawPath = uri.path.trim();
    String normalizedPath;
    if (host.isNotEmpty) {
      final suffix = rawPath.isEmpty || rawPath == '/'
          ? ''
          : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
      normalizedPath = '/$host$suffix';
    } else {
      normalizedPath = rawPath.isEmpty
          ? '/'
          : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
    }
    return uri.hasQuery ? '$normalizedPath?${uri.query}' : normalizedPath;
  }

  if (scheme == 'https' || scheme == 'http') {
    final hostLower = uri.host.toLowerCase();
    final isKnownWebHost = hostLower == 'cityswim.ua' ||
        hostLower == 'www.cityswim.ua' ||
        hostLower == 'cityswim.at' ||
        hostLower == 'www.cityswim.at' ||
        hostLower == 'cityswim.app' ||
        hostLower == 'www.cityswim.app';
    if (isKnownWebHost) {
      final rawPath = uri.path.trim().isEmpty ? '/' : uri.path.trim();
      final isAustriaHost =
          hostLower == 'cityswim.at' || hostLower == 'www.cityswim.at';
      final isRootOrRegisterWithoutBranch =
          (rawPath == '/' || rawPath == '/register') &&
              !uri.queryParameters.containsKey('branch') &&
              isAustriaHost;
      if (isRootOrRegisterWithoutBranch) {
        final mergedQuery = Map<String, String>.from(uri.queryParameters)
          ..['branch'] = 'vienna';
        return Uri(path: rawPath, queryParameters: mergedQuery).toString();
      }
      return uri.hasQuery ? '$rawPath?${uri.query}' : rawPath;
    }
  }

  return null;
}

/// Pure, deterministic RBAC route guard evaluated by [GoRouter.redirect].
///
/// - Public routes (`/`, `/register*`, `/password-recovery`, `/payment*`) remain accessible
///   so the splash screen animation, QR branch onboarding links, payment return links,
///   and recovery support chat always load cleanly.
/// - Protected portals (`/onboarding`, `/parent`, `/coach`, `/admin*`,
///   `/owner*`, `/superadmin`) block unauthenticated access and enforce role
///   boundaries.
String? resolveRouteGuardRedirect({
  required String matchedLocation,
  required AppUser? user,
  Uri? incomingUri,
}) {
  if (incomingUri != null) {
    final normalizedDeepLink = normalizeIncomingDeepLinkUri(incomingUri);
    if (normalizedDeepLink != null && normalizedDeepLink != matchedLocation) {
      return normalizedDeepLink;
    }
  }

  final loc = matchedLocation.isEmpty ? '/' : matchedLocation;

  if (loc == '/payment' || loc.startsWith('/payment/')) {
    if (user != null) {
      return homeRouteForRole(user.role);
    }
    return '/?skipSplash=true';
  }

  final isPublicRoute = loc == '/' ||
      loc == '/register' ||
      loc.startsWith('/register/') ||
      loc == '/password-recovery' ||
      loc == '/privacy' ||
      loc == '/terms';

  if (isPublicRoute) {
    return null;
  }

  if (user == null) {
    return '/?skipSplash=true';
  }

  if (loc.startsWith('/superadmin')) {
    return user.isOwnerOrSuperAdmin ? null : homeRouteForRole(user.role);
  }

  if (loc.startsWith('/owner')) {
    return user.isOwnerOrSuperAdmin ? null : homeRouteForRole(user.role);
  }

  if (loc.startsWith('/admin')) {
    final allowed = user.role == UserRole.admin || user.isOwnerOrSuperAdmin;
    return allowed ? null : homeRouteForRole(user.role);
  }

  if (loc.startsWith('/coach')) {
    final allowed = user.role == UserRole.coach ||
        user.role == UserRole.admin ||
        user.isOwnerOrSuperAdmin;
    return allowed ? null : homeRouteForRole(user.role);
  }

  if (loc.startsWith('/parent') || loc.startsWith('/onboarding')) {
    return user.role == UserRole.parent ? null : homeRouteForRole(user.role);
  }

  return null;
}

class KeyboardDismissNavigatorObserver extends NavigatorObserver {
  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _dismissKeyboard();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _dismissKeyboard();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _dismissKeyboard();
  }
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final authRefreshListenable = ValueNotifier<int>(0);
  ref.onDispose(authRefreshListenable.dispose);

  ref.listen<AppUser?>(authControllerProvider, (previous, next) {
    if (previous?.id != next?.id || previous?.role != next?.role) {
      authRefreshListenable.value++;
    }
  });

  return GoRouter(
    initialLocation: '/',
    refreshListenable: authRefreshListenable,
    redirect: (context, state) => resolveRouteGuardRedirect(
      matchedLocation: state.matchedLocation,
      user: ref.read(authControllerProvider),
      incomingUri: state.uri,
    ),
    observers: [KeyboardDismissNavigatorObserver()],
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) {
          final skipSplash = state.uri.queryParameters['skipSplash'] == 'true';
          final branchParam = state.uri.queryParameters['branch'];
          if (branchParam != null && branchParam.trim().isNotEmpty) {
            Future.microtask(() {
              ref.read(tenancyControllerProvider.notifier).selectBranch(branchParam.trim());
            });
          }
          return RoleSelectionScreen(skipSplash: skipSplash, initialBranchId: branchParam);
        },
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) {
          final branchParam = state.uri.queryParameters['branch'] ?? 'kyiv';
          Future.microtask(() {
            ref.read(tenancyControllerProvider.notifier).selectBranch(branchParam);
          });
          return RoleSelectionScreen(skipSplash: true, initialBranchId: branchParam);
        },
      ),
      GoRoute(
        path: '/register/:branchId',
        builder: (context, state) {
          final branchParam = state.pathParameters['branchId'] ?? 'kyiv';
          Future.microtask(() {
            ref.read(tenancyControllerProvider.notifier).selectBranch(branchParam);
          });
          return RoleSelectionScreen(skipSplash: true, initialBranchId: branchParam);
        },
      ),
      GoRoute(
        path: '/payment',
        builder: (context, state) => const RoleSelectionScreen(skipSplash: true),
        routes: [
          GoRoute(
            path: 'return',
            builder: (context, state) => const RoleSelectionScreen(skipSplash: true),
          ),
        ],
      ),
      GoRoute(
        path: '/password-recovery',
        builder: (context, state) {
          final initialLogin = state.uri.queryParameters['initialLogin'] ?? '';
          return PasswordRecoveryScreen(initialLogin: initialLogin);
        },
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const LegalDocumentScreen(
          initialType: LegalDocumentType.privacy,
        ),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const LegalDocumentScreen(
          initialType: LegalDocumentType.terms,
        ),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/parent',
        builder: (context, state) => const ParentMain(),
      ),
      GoRoute(
        path: '/coach',
        builder: (context, state) => const CoachMain(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminMain(),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (context, state) {
              final clientName = state.uri.queryParameters['clientName'] ?? 'common.client'.tr();
              final clientId = state.uri.queryParameters['clientId'] ?? '';
              final dialogId = state.uri.queryParameters['dialogId'];
              final coachId = state.uri.queryParameters['coachId'];
              final coachName = state.uri.queryParameters['coachName'];
              final childName = state.uri.queryParameters['childName'];
              final isMonitoring = state.uri.queryParameters['isMonitoring'] == 'true';
              return AdminChatScreen(
                clientName: clientName,
                clientId: clientId,
                dialogId: dialogId,
                coachId: coachId,
                coachName: coachName,
                childName: childName,
                isMonitoring: isMonitoring,
              );
            },
          ),
        ]
      ),
      GoRoute(
        path: '/owner',
        builder: (context, state) => const OwnerMain(),
        routes: [
          GoRoute(
            path: 'reports',
            builder: (context, state) => const OwnerReportsScreen(),
          ),
          GoRoute(
            path: 'staff',
            builder: (context, state) => const OwnerStaffScreen(),
          ),
          GoRoute(
            path: 'payouts',
            builder: (context, state) => const OwnerPayoutsScreen(),
          ),
        ]
      ),
      GoRoute(
        path: '/superadmin',
        builder: (context, state) => const AquatixLabSuperAdminScreen(),
      ),
    ],
  );
});
