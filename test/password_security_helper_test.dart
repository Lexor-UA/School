import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/shared/utils/password_security_helper.dart';

void main() {
  group('PasswordSecurityHelper Tests', () {
    test('Hashes password with unique per-call cryptographic salt', () {
      final hash1 = PasswordSecurityHelper.hashPassword('admin123');
      final hash2 = PasswordSecurityHelper.hashPassword('admin123');
      expect(hash1, isNot(equals(hash2)));
      expect(hash1, startsWith('sha256\$'));
      expect(PasswordSecurityHelper.isHashed(hash1), isTrue);
      expect(PasswordSecurityHelper.isHashed(hash2), isTrue);
      expect(PasswordSecurityHelper.needsRehash(hash1), isFalse);
      expect(PasswordSecurityHelper.verifyPassword('admin123', hash1), isTrue);
      expect(PasswordSecurityHelper.verifyPassword('admin123', hash2), isTrue);
    });

    test('Verifies legacy 64-char SHA-256 hash and flags needsRehash', () {
      final legacyHash = PasswordSecurityHelper.legacyHashPassword('admin123');
      expect(legacyHash.length, equals(64));
      expect(PasswordSecurityHelper.isHashed(legacyHash), isTrue);
      expect(PasswordSecurityHelper.needsRehash(legacyHash), isTrue);
      expect(PasswordSecurityHelper.verifyPassword('admin123', legacyHash), isTrue);
      expect(PasswordSecurityHelper.verifyPassword('wrong', legacyHash), isFalse);
      expect(PasswordSecurityHelper.verifyPassword(legacyHash, legacyHash), isFalse);
    });

    test('Verifies plain text password for legacy accounts (e.g. 1)', () {
      expect(PasswordSecurityHelper.verifyPassword('1', '1'), isTrue);
      expect(PasswordSecurityHelper.verifyPassword('wrong', '1'), isFalse);
      expect(PasswordSecurityHelper.needsRehash('1'), isTrue);
    });

    test('Verifies hashed password correctly and blocks Pass-the-Hash', () {
      final hash = PasswordSecurityHelper.hashPassword('SecretPass2026');
      expect(PasswordSecurityHelper.verifyPassword('SecretPass2026', hash), isTrue);
      expect(PasswordSecurityHelper.verifyPassword('WrongPass', hash), isFalse);
      // Pass-the-Hash attack must be rejected
      expect(PasswordSecurityHelper.verifyPassword(hash, hash), isFalse);
    });

    test('Detects hashed strings correctly', () {
      expect(PasswordSecurityHelper.isHashed('1'), isFalse);
      expect(PasswordSecurityHelper.isHashed('simple_password'), isFalse);
      expect(
        PasswordSecurityHelper.isHashed('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
        isTrue,
      );
    });
  });
}
