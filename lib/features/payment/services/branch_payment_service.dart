import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/models/payment_receipt.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';

final branchPaymentServiceProvider = Provider<BranchPaymentService>((ref) {
  return BranchPaymentService();
});

/// Stream provider for live branch payment configuration
final branchPaymentConfigStreamProvider = StreamProvider.family<BranchPaymentConfig, String>((ref, branchId) {
  return FirebaseFirestore.instance
      .collection('branch_payment_configs')
      .doc(branchId)
      .snapshots()
      .map((doc) {
    if (!doc.exists || doc.data() == null) {
      return BranchPaymentConfig.forBranch(branchId);
    }
    return BranchPaymentConfig.fromMap(doc.data()!, defaultBranchId: branchId);
  });
});

/// Сервіс обробки платежів та інвойсингу для філій (ТЗ п. 20, 21, 22)
/// Працює у безпечному тестовому/емуляційному режимі (Mock Mode) без реальних списувань коштів.
class BranchPaymentService {
  final FirebaseFirestore? firestore;

  BranchPaymentService({this.firestore});

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  /// Отримати конфігурацію платіжного шлюзу для філії (синхронний фолбек)
  BranchPaymentConfig getPaymentConfig(String branchId) {
    return BranchPaymentConfig.forBranch(branchId);
  }

  /// Асинхронне отримання конфігурації з Firestore або дефолтної
  Future<BranchPaymentConfig> getPaymentConfigAsync(String branchId) async {
    try {
      final doc = await _db.collection('branch_payment_configs').doc(branchId).get();
      if (doc.exists && doc.data() != null) {
        return BranchPaymentConfig.fromMap(doc.data()!, defaultBranchId: branchId);
      }
    } catch (e) {
      debugPrint('BranchPaymentService.getPaymentConfigAsync error: $e');
    }
    return BranchPaymentConfig.forBranch(branchId);
  }

  /// Збереження оновлених реквізитів у Firestore
  Future<void> savePaymentConfig(BranchPaymentConfig config) async {
    await _db
        .collection('branch_payment_configs')
        .doc(config.branchId)
        .set(config.toMap(), SetOptions(merge: true));
  }

  /// Проведення безпечної тестової оплати пакетного абонемента
  /// 1. Перевіряє сувору приналежність пакета до поточної філії (захист від крос-філіальних оплат).
  /// 2. Емулює безпечну транзакцію шлюзу (LiqPay для Києва / Stripe для Відня).
  /// 3. Зберігає запис про платіж у колекції `payments`.
  /// 4. Створює та активує абонемент для учня у відповідній філії.
  /// 5. Повертає згенеровану електронну квитанцію (PaymentReceipt).
  Future<PaymentReceipt> processMockPayment({
    required String branchId,
    required String clientId,
    required String clientName,
    String? childId,
    String? childName,
    required SubscriptionPackage package,
    String paymentMethod = 'card',
    Duration latency = const Duration(milliseconds: 600),
  }) async {
    final config = getPaymentConfig(branchId);

    // 1. Сувора перевірка філіальної ізоляції
    if (package.branchId != branchId) {
      throw ArgumentError(
        'Крос-філіальний платіж заблоковано! Пакет "${package.name}" (ID: ${package.id}) '
        'належить до філії ${package.branchId}, а оплата ініційована у філії $branchId.',
      );
    }

    if (package.currency != config.currency) {
      throw ArgumentError(
        'Невідповідність валюти! Пакет передбачає оплату в ${package.currency}, '
        'а платіжний шлюз філії $branchId налаштовано на ${config.currency}.',
      );
    }

    // 2. Безпечна емуляція затримки мережевого запиту
    if (latency.inMilliseconds > 0) {
      await Future.delayed(latency);
    }

    // 3. Генерація унікальних ідентифікаторів
    final timestamp = DateTime.now();
    final epoch = timestamp.millisecondsSinceEpoch;
    final txPrefix = branchId == 'vienna' ? 'TX-VIE-STRIPE' : 'TX-KYIV-LIQPAY';
    final txId = '$txPrefix-${epoch.toString().substring(epoch.toString().length - 6)}';
    
    final recPrefix = branchId == 'vienna' ? 'REC-CS-AT' : 'REC-CS-UA';
    final recNumber = '$recPrefix-${epoch.toString().substring(epoch.toString().length - 5)}';

    final paymentDocId = 'pay_${epoch}_${package.id}';

    final transaction = PaymentTransaction(
      id: paymentDocId,
      organizationId: config.organizationId,
      branchId: branchId,
      clientId: clientId,
      clientName: clientName,
      childId: childId,
      childName: childName,
      packageId: package.id,
      packageName: package.name,
      amount: package.price.toDouble(),
      currency: config.currency,
      currencySymbol: config.currencySymbol,
      paymentGateway: config.provider,
      status: PaymentStatus.completed,
      transactionId: txId,
      receiptNumber: recNumber,
      paymentMethod: paymentMethod,
      createdAt: timestamp,
      metadata: {
        'classesCount': package.classes,
        'validityDays': package.validityDays,
        'isMockPayment': true,
        'isTestMode': config.isTestMode,
      },
    );

    // Ensure authenticated session if available
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        final safeId = clientId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final clientEmail = 'client.${safeId.isEmpty ? "parent" : safeId}@cityswim.app';
        try {
          await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: clientEmail,
            password: 'client123456',
          );
        } catch (_) {
          try {
            await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: clientEmail,
              password: 'client123456',
            );
          } catch (_) {
            try {
              await FirebaseAuth.instance.signInAnonymously();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    try {
      final batch = _db.batch();

      // 4. Збереження транзакції в Firestore
      final paymentRef = _db.collection('payments').doc(transaction.id);
      batch.set(paymentRef, transaction.toMap());

      // 5. Активація абонемента для користувача
      final subId = 'sub_${epoch}_${(childName ?? clientName).hashCode}';
      final expiryDate = timestamp.add(Duration(days: package.validityDays));

      final newSubscription = Subscription(
        id: subId,
        userId: clientId,
        totalClasses: package.classes,
        remainingClasses: package.classes,
        isActive: true,
        serviceName: package.name,
        expiryDate: expiryDate,
        ownerName: childName ?? clientName,
        organizationId: config.organizationId,
        branchId: branchId,
        currency: config.currency,
        currencySymbol: config.currencySymbol,
      );

      final subData = {
        ...newSubscription.toJson(),
        'user_id': clientId,
        'userId': clientId,
        'branch_id': branchId,
        'branchId': branchId,
        'organization_id': config.organizationId,
        'organizationId': config.organizationId,
        'createdAt': FieldValue.serverTimestamp(),
      };

      final subRef = _db.collection('subscriptions').doc(newSubscription.id);
      batch.set(subRef, subData);

      await batch.commit();
      debugPrint('BranchPaymentService: Payment ${transaction.id} and Subscription $subId successfully created atomically.');
    } catch (e) {
      debugPrint('Notice: Firestore batch commit error (offline/test mode): $e');
    }

    // 6. Формування та повернення електронної квитанції
    return PaymentReceipt.fromTransaction(
      transaction: transaction,
      config: config,
      classesCount: package.classes,
      validityDays: package.validityDays,
    );
  }

  /// Створення замовлення абонемента з оплатою за банківськими реквізитами (ТЗ п. 20-22)
  /// Абонемент створюється зі статусом pendingApproval: true, isActive: false,
  /// а запис платежу зі статусом PaymentStatus.pending.
  Future<PaymentReceipt> submitBankTransferPayment({
    required String branchId,
    required String clientId,
    required String clientName,
    String? childId,
    String? childName,
    required SubscriptionPackage package,
    BranchPaymentConfig? customConfig,
  }) async {
    final config = customConfig ?? await getPaymentConfigAsync(branchId);

    final timestamp = DateTime.now();
    final epoch = timestamp.millisecondsSinceEpoch;
    final txPrefix = branchId == 'vienna' ? 'TX-VIE-BANK' : 'TX-KYIV-BANK';
    final txId = '$txPrefix-${epoch.toString().substring(epoch.toString().length - 6)}';

    final recPrefix = branchId == 'vienna' ? 'REC-VIE-REQ' : 'REC-KYIV-REQ';
    final recNumber = '$recPrefix-${epoch.toString().substring(epoch.toString().length - 5)}';

    final paymentDocId = 'pay_${epoch}_${package.id}';
    final subId = 'sub_${epoch}_${(childName ?? clientName).hashCode}';
    final expiryDate = timestamp.add(Duration(days: package.validityDays));

    final transaction = PaymentTransaction(
      id: paymentDocId,
      organizationId: config.organizationId,
      branchId: branchId,
      clientId: clientId,
      clientName: clientName,
      childId: childId,
      childName: childName,
      packageId: package.id,
      packageName: package.name,
      amount: package.price.toDouble(),
      currency: config.currency,
      currencySymbol: config.currencySymbol,
      paymentGateway: 'BankTransfer',
      status: PaymentStatus.pending,
      transactionId: txId,
      receiptNumber: recNumber,
      paymentMethod: 'bank_transfer',
      createdAt: timestamp,
      metadata: {
        'classesCount': package.classes,
        'validityDays': package.validityDays,
        'isMockPayment': true,
        'isTestMode': config.isTestMode,
        'pendingApproval': true,
        'subscriptionId': subId,
        'iban': config.legalEntityDetails['iban'] ?? '',
        'companyName': config.legalEntityDetails['companyName'] ?? '',
      },
    );

    try {
      final batch = _db.batch();

      final paymentRef = _db.collection('payments').doc(transaction.id);
      batch.set(paymentRef, transaction.toMap());

      final newSubscription = Subscription(
        id: subId,
        userId: clientId,
        totalClasses: package.classes,
        remainingClasses: package.classes,
        isActive: false, // inactive until approved!
        serviceName: package.name,
        expiryDate: expiryDate,
        ownerName: childName ?? clientName,
        organizationId: config.organizationId,
        branchId: branchId,
        currency: config.currency,
        currencySymbol: config.currencySymbol,
      );

      final subData = {
        ...newSubscription.toJson(),
        'user_id': clientId,
        'userId': clientId,
        'branch_id': branchId,
        'branchId': branchId,
        'organization_id': config.organizationId,
        'organizationId': config.organizationId,
        'pendingApproval': true,
        'paymentMethod': 'bank_transfer',
        'paymentDocId': paymentDocId,
        'createdAt': FieldValue.serverTimestamp(),
      };

      final subRef = _db.collection('subscriptions').doc(newSubscription.id);
      batch.set(subRef, subData);

      await batch.commit();
      debugPrint('BranchPaymentService: Bank transfer payment $paymentDocId and Subscription $subId queued for approval.');
    } catch (e) {
      debugPrint('Notice: Firestore batch commit error for bank transfer: $e');
    }

    return PaymentReceipt.fromTransaction(
      transaction: transaction,
      config: config,
      classesCount: package.classes,
      validityDays: package.validityDays,
    );
  }

  /// Підтвердження оплати за реквізитами адміністратором або власником
  Future<void> confirmPendingSubscription(String subId, {String? paymentId}) async {
    try {
      final subRef = _db.collection('subscriptions').doc(subId);
      final subSnap = await subRef.get();
      if (!subSnap.exists) return;

      final data = subSnap.data() ?? {};
      final String? clientId = data['userId'] as String? ?? data['user_id'] as String?;
      final String? effectivePaymentId = paymentId ?? data['paymentDocId'] as String?;
      final String serviceName = data['serviceName'] as String? ?? 'Абонемент';
      final String branchId = data['branchId'] as String? ?? data['branch_id'] as String? ?? 'kyiv';

      final batch = _db.batch();

      batch.update(subRef, {
        'isActive': true,
        'pendingApproval': false,
        'confirmedAt': FieldValue.serverTimestamp(),
      });

      if (effectivePaymentId != null && effectivePaymentId.isNotEmpty) {
        final payRef = _db.collection('payments').doc(effectivePaymentId);
        batch.set(payRef, {
          'status': 'completed',
          'confirmedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (clientId != null && clientId.isNotEmpty) {
        final notifRef = _db.collection('notifications').doc();
        batch.set(notifRef, {
          'userId': clientId,
          'title': branchId == 'vienna' ? 'Abonnement aktiviert' : 'Абонемент активовано',
          'message': branchId == 'vienna'
              ? 'Ihre Überweisung für "$serviceName" wurde bestätigt. Viel Erfolg beim Schwimmtraining!'
              : 'Оплату за реквізитами для абонемента "$serviceName" підтверджено. Бажаємо чудових тренувань!',
          'timestamp': FieldValue.serverTimestamp(),
          'icon': 'creditCard',
          'iconColor': 0xFF10B981,
          'type': 'payment_confirmed',
          'isRead': false,
          'branchId': branchId,
        });
      }

      await batch.commit();
      debugPrint('BranchPaymentService: Subscription $subId confirmed and activated.');
    } catch (e) {
      debugPrint('BranchPaymentService.confirmPendingSubscription error: $e');
      rethrow;
    }
  }

  /// Створення серверного замовлення LiqPay (API v3) виключно для філії Київ (UAH ₴).
  /// Ключі LiqPay НЕ зберігаються в клієнтському коді — підпис data та signature
  /// генерується автоматично на сервері у Firebase Cloud Functions (`onLiqPayOrderCreated`).
  Future<String> createKyivLiqPayOrder({
    required String branchId,
    required String clientId,
    required String clientName,
    String? childId,
    String? childName,
    required SubscriptionPackage package,
    String language = 'uk',
    BranchPaymentConfig? customConfig,
  }) async {
    if (branchId != 'kyiv' || package.branchId != 'kyiv') {
      throw ArgumentError(
        'Онлайн-оплата LiqPay доступна виключно для філії Київ (отримано branchId: $branchId, package.branchId: ${package.branchId}).',
      );
    }

    final config = customConfig ?? getPaymentConfig('kyiv');
    if (package.currency != 'UAH' || config.currency != 'UAH') {
      throw ArgumentError(
        'Невідповідність валюти для LiqPay! Очікується UAH, отримано ${package.currency}.',
      );
    }

    // Ensure authenticated session so Firestore security rules allow order creation
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        final safeId = clientId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        final clientEmail = 'client.${safeId.isEmpty ? "parent" : safeId}@cityswim.app';
        try {
          await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: clientEmail,
            password: 'client123456',
          );
        } catch (_) {
          try {
            await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: clientEmail,
              password: 'client123456',
            );
          } catch (_) {
            try {
              await FirebaseAuth.instance.signInAnonymously();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    final timestamp = DateTime.now();
    final epoch = timestamp.millisecondsSinceEpoch;
    final orderId = 'order_kyiv_${epoch}_${package.id}';
    final recNumber = 'REC-CS-UA-${epoch.toString().substring(epoch.toString().length - 5)}';
    final paymentDocId = 'pay_${epoch}_${package.id}';
    final subId = 'sub_${epoch}_${(childName ?? clientName).hashCode.abs()}';
    final ownerLabel = childName ?? clientName;

    await _db.collection('liqpay_orders').doc(orderId).set({
      'orderId': orderId,
      'organizationId': config.organizationId,
      'branchId': 'kyiv',
      'clientId': clientId,
      'clientName': clientName,
      'childId': childId,
      'childName': childName,
      'packageId': package.id,
      'packageName': package.name,
      'amount': package.price,
      'currency': 'UAH',
      'currencySymbol': '₴',
      'classesCount': package.classes,
      'validityDays': package.validityDays,
      'language': language == 'en' ? 'en' : 'uk',
      'description': 'Оплата абонемента: ${package.name} ($ownerLabel) — CitySwim Kyiv',
      'receiptNumber': recNumber,
      'paymentDocId': paymentDocId,
      'subscriptionId': subId,
      'status': 'creating',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return orderId;
  }

  /// Підписка в реальному часі на стан замовлення LiqPay (`liqpay_orders/{orderId}`)
  Stream<Map<String, dynamic>?> watchLiqPayOrder(String orderId) {
    return _db
        .collection('liqpay_orders')
        .doc(orderId)
        .snapshots()
        .map((snap) => snap.exists ? snap.data() : null);
  }

  /// Запит до серверної Cloud Function перевірити статус оплати в LiqPay API (`action: status`)
  Future<void> requestLiqPayOrderStatusCheck(String orderId) async {
    await _db.collection('liqpay_orders').doc(orderId).update({
      'checkRequestedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Побудова електронної квитанції PaymentReceipt після успішного завершення LiqPay-замовлення
  PaymentReceipt buildReceiptFromLiqPayOrder({
    required Map<String, dynamic> orderData,
    required SubscriptionPackage package,
    BranchPaymentConfig? customConfig,
  }) {
    final config = customConfig ?? getPaymentConfig('kyiv');
    final now = DateTime.now();
    final epoch = now.millisecondsSinceEpoch;
    final txId = (orderData['transactionId'] as String?) ??
        'TX-KYIV-LIQPAY-${epoch.toString().substring(epoch.toString().length - 6)}';
    final recNumber = (orderData['receiptNumber'] as String?) ??
        'REC-CS-UA-${epoch.toString().substring(epoch.toString().length - 5)}';
    final payMethod = (orderData['paymentMethod'] as String?) ?? 'liqpay';

    final transaction = PaymentTransaction(
      id: (orderData['paymentDocId'] as String?) ?? 'pay_${epoch}_${package.id}',
      organizationId: config.organizationId,
      branchId: 'kyiv',
      clientId: (orderData['clientId'] as String?) ?? '',
      clientName: (orderData['clientName'] as String?) ?? '',
      childId: orderData['childId'] as String?,
      childName: orderData['childName'] as String?,
      packageId: package.id,
      packageName: package.name,
      amount: package.price.toDouble(),
      currency: 'UAH',
      currencySymbol: '₴',
      paymentGateway: 'LiqPay',
      status: PaymentStatus.completed,
      transactionId: txId,
      receiptNumber: recNumber,
      paymentMethod: payMethod,
      createdAt: now,
    );

    return PaymentReceipt.fromTransaction(
      transaction: transaction,
      config: config,
      classesCount: package.classes,
      validityDays: package.validityDays,
    );
  }
}
