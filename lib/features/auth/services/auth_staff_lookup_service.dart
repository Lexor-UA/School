/// Identifies staff login handles (Owner, Branch Admins across all dynamic branches, Coaches)
/// without embedding any credentials, technical Firebase Auth accounts, or TOTP seeds in the client.
class AuthStaffLookupService {
  const AuthStaffLookupService._();

  static bool isStaffLoginIdentifier(String rawLogin) {
    final login = rawLogin.trim().toLowerCase();
    if (login.isEmpty) return false;

    final isOwner = login == 'owner' ||
        login == 'superadmin' ||
        login == 'owner@cityswim.com' ||
        login == 'owner@gmail.com' ||
        login.startsWith('owner_') ||
        login.startsWith('owner.');

    final isAdmin = login == 'admin' ||
        login.startsWith('admin_') ||
        login.startsWith('admin.') ||
        login == 'admin@cityswim.com' ||
        login == 'admin@gmail.com' ||
        login.endsWith('.admin@cityswim.at');

    final isCoach = login == 'coach' ||
        login == 'coach1' ||
        login == 'тренер' ||
        login == 'coach@cityswim.com' ||
        login == 'coach@gmail.com' ||
        login.startsWith('coach') ||
        login.contains('coach_') ||
        login.endsWith('@cityswim.at');

    return isOwner || isAdmin || isCoach;
  }
}
