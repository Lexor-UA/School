import 'package:flutter_test/flutter_test.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_discount.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

void main() {
  group('Stage 1 — Business Logic & Gamification Cleanup Regression Tests', () {
    test('SubscriptionPackage.toMap exposes numeric priceNum alongside formatted price string', () {
      final pkg = SubscriptionPackageCatalog.getById('kyiv_month_8')!;
      final map = pkg.toMap();

      expect(map['price'], isA<String>());
      expect(map['priceNum'], isA<int>());
      expect(map['priceNum'], equals(pkg.price));

      final discount = SubscriptionDiscount(
        id: 'disc_1',
        serviceName: pkg.name,
        targetMember: 'Богдан',
        discountType: 'fixedPrice',
        originalPrice: pkg.price,
        discountedPrice: pkg.price - 500,
        discountPercent: 17,
        createdAt: DateTime(2026, 11, 1),
      );

      final best = SubscriptionDiscount.findBestDiscount(
        [discount],
        service: pkg.name,
        owner: 'Богдан',
        basePrice: map['priceNum'] as int,
      );
      expect(best, isNotNull);
      expect(best!.calculatePrice(map['priceNum'] as int), equals(pkg.price - 500));
    });

    test('Legacy Firestore documents with removed gamification fields deserialize cleanly', () {
      final legacyUserJson = {
        'id': 'u_legacy_1',
        'name': 'Олена Коваль',
        'role': 'parent',
        'branchId': 'kyiv',
        'level': 5,
        'xp': 80,
        'maxXp': 100,
        'achievements': [
          {'id': 'a1', 'name': 'Dolphin', 'description': 'Desc', 'iconType': 'medal', 'isUnlocked': true},
        ],
      };

      final user = AppUser.fromJson(legacyUserJson);
      expect(user.id, 'u_legacy_1');
      expect(user.name, 'Олена Коваль');
      expect(user.role, UserRole.parent);

      final legacyChildJson = {
        'id': 'c_legacy_1',
        'parentId': 'u_legacy_1',
        'name': 'Марко',
        'age': 9,
        'level': 3,
        'xp': 45,
        'maxXp': 100,
        'achievements': [],
      };

      final child = Child.fromJson(legacyChildJson);
      expect(child.id, 'c_legacy_1');
      expect(child.name, 'Марко');
      expect(child.age, 9);
    });

    test('GroupClass.branchStartTime converts UTC class timestamps to branch local wall-clock time', () {
      final utcClass = GroupClass(
        id: 'cls_utc_1',
        title: 'Групове плавання',
        startTime: DateTime.utc(2026, 11, 12, 8, 0), // 10:00 in Europe/Kyiv (UTC+2 winter)
        endTime: DateTime.utc(2026, 11, 12, 9, 0),
        coachId: 'coach_1',
        coachName: 'Олена Коваль',
        maxCapacity: 8,
        category: 'Плавання',
        lane: 'Доріжка 1',
        branchId: 'kyiv',
        timezone: 'Europe/Kyiv',
        poolId: 'pool_25m',
      );

      expect(utcClass.branchStartTime.hour, equals(10));
      expect(utcClass.branchEndTime.hour, equals(11));
    });
  });
}

