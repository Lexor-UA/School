import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// Helper for secure password hashing and verification.
///
/// Generates per-credential random-salted SHA-256 hashes (`sha256$<salt>$<digest>`)
/// while maintaining full backward compatibility with legacy 64-char SHA-256
/// hashes and legacy plain-text passwords (e.g. `'1'`).
class PasswordSecurityHelper {
  static const String _legacySalt = 'city_swim_salt_2026_x9';
  static const String _prefix = 'sha256\$';
  static const String maskedPlaceholder = '••••••';

  static String _generateSaltHex([int byteLength = 16]) {
    final rng = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _computeSaltedDigest(String salt, String cleanPassword) {
    final bytes = utf8.encode('$salt:$cleanPassword');
    return sha256.convert(bytes).toString();
  }

  /// Generates a cryptographically random temporary password with >= 8 unambiguous characters
  /// so newly issued reception/coach/graduate credentials always satisfy strong password policy.
  static String generateSecureTemporaryPassword({int length = 8}) {
    const alphabet =
        'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final effectiveLength = length < 8 ? 8 : length;
    final rng = Random.secure();
    return List<String>.generate(
      effectiveLength,
      (_) => alphabet[rng.nextInt(alphabet.length)],
    ).join();
  }

  /// Generates a per-credential random-salted SHA-256 hash (`sha256$<salt>$<digest>`).
  static String hashPassword(String password, {String? salt}) {
    final clean = password.trim();
    final effectiveSalt = (salt != null && salt.trim().isNotEmpty)
        ? salt.trim()
        : _generateSaltHex();
    final digest = _computeSaltedDigest(effectiveSalt, clean);
    return '$_prefix$effectiveSalt\$$digest';
  }

  /// Legacy deterministic hash helper preserved for backward-compatibility verification.
  static String legacyHashPassword(String password) {
    return _computeSaltedDigest(_legacySalt, password.trim());
  }

  /// Verifies an entered password against a stored credential (salted hash, legacy hash, or plain-text).
  static bool verifyPassword(String inputPassword, String storedCredential) {
    final cleanInput = inputPassword.trim();
    final cleanStored = storedCredential.trim();
    if (cleanInput.isEmpty || cleanStored.isEmpty) return false;

    // 1. Modern per-credential salted format: sha256$<salt>$<64hex>
    if (_isModernSaltedHash(cleanStored)) {
      final parts = cleanStored.split('\$');
      if (parts.length != 3) return false;
      final salt = parts[1];
      final expectedDigest = parts[2].toLowerCase();
      // Reject Pass-the-Hash where the full hash string is pasted as input
      if (cleanInput == cleanStored) return false;
      final actualDigest = _computeSaltedDigest(salt, cleanInput).toLowerCase();
      return _constantTimeEquals(actualDigest, expectedDigest);
    }

    // 2. Legacy 64-char SHA-256 hex hash (blocks Pass-the-Hash)
    if (_isLegacyHexHash(cleanStored)) {
      if (cleanInput.toLowerCase() == cleanStored.toLowerCase()) return false;
      final actualLegacy = legacyHashPassword(cleanInput).toLowerCase();
      return _constantTimeEquals(actualLegacy, cleanStored.toLowerCase());
    }

    // 3. Direct match for legacy plain-text credentials (e.g. '1')
    return cleanInput == cleanStored;
  }

  /// Determines whether the stored value is already hashed (modern salted or legacy 64-hex).
  static bool isHashed(String? value) {
    if (value == null) return false;
    final clean = value.trim();
    return _isModernSaltedHash(clean) || _isLegacyHexHash(clean);
  }

  /// Returns true if the stored credential should be upgraded to the modern per-user salted format.
  static bool needsRehash(String? value) {
    if (value == null || value.trim().isEmpty) return true;
    return !_isModernSaltedHash(value.trim());
  }

  /// Masks stored credentials for UI display (`••••••`) so passwords/hashes are never exposed on cards.
  static String maskForDisplay(String? value) {
    return maskedPlaceholder;
  }

  static bool _isModernSaltedHash(String clean) {
    if (!clean.startsWith(_prefix)) return false;
    final parts = clean.split('\$');
    if (parts.length != 3) return false;
    return parts[1].isNotEmpty && _isLegacyHexHash(parts[2]);
  }

  static bool _isLegacyHexHash(String clean) {
    return clean.length == 64 && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(clean);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
