import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/payment/models/branch_payment_config.dart';
import 'package:swimming_school_app/features/payment/models/payment_receipt.dart';
import 'package:swimming_school_app/features/payment/models/payment_transaction.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/services/branch_invitation_service.dart';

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

  bool get _hasActiveFirestoreBackend => firestore != null || Firebase.apps.isNotEmpty;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  static String _trPaymentOrFallback(
    String key,
    Map<String, String> namedArgs,
    String fallback,
  ) {
    try {
      final translated = key.tr(namedArgs: namedArgs);
      if (translated.isEmpty || translated == key || translated.contains('{')) {
        return fallback;
      }
      return translated;
    } catch (_) {
      return fallback;
    }
  }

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
    final cleanCode = branchId.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final branchShort = cleanCode.isEmpty
        ? 'BR'
        : cleanCode.substring(0, math.min(6, cleanCode.length));
    final txPrefix = branchId == 'vienna'
        ? 'TX-VIE-STRIPE'
        : (branchId == 'kyiv'
            ? 'TX-KYIV-LIQPAY'
            : 'TX-$branchShort-${config.provider.toUpperCase()}');
    final txId = '$txPrefix-${epoch.toString().substring(epoch.toString().length - 6)}';

    final registeredCountry = BranchInvitationService.getRegisteredBranch(branchId)?.country.toUpperCase();
    final recPrefix = branchId == 'vienna'
        ? 'REC-CS-AT'
        : (branchId == 'kyiv'
            ? 'REC-CS-UA'
            : 'REC-CS-${(registeredCountry != null && registeredCountry.isNotEmpty) ? registeredCountry : branchShort}');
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

    // Require genuine authenticated session (never synthesize @cityswim.app accounts)
    if (_hasActiveFirestoreBackend &&
        (FirebaseAuth.instance.currentUser == null ||
            FirebaseAuth.instance.currentUser!.isAnonymous)) {
      throw StateError(
        _trPaymentOrFallback(
          'payment.err_auth_required',
          const {},
          'Необхідна активна авторизована сесія користувача для проведення оплати.',
        ),
      );
    }

    if (_hasActiveFirestoreBackend) {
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
        'validityDays': package.validityDays,
        'createdAt': FieldValue.serverTimestamp(),
      };

      final subRef = _db.collection('subscriptions').doc(newSubscription.id);
      batch.set(subRef, subData);

      await batch.commit();
      debugPrint('BranchPaymentService: Payment ${transaction.id} and Subscription $subId successfully created atomically.');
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

    if (package.branchId != branchId) {
      throw ArgumentError(
        'Cross-branch payment attempt blocked: Package belongs to ${package.branchId}, target branch is $branchId.',
      );
    }
    if (package.currency != config.currency) {
      throw ArgumentError(
        'Currency mismatch blocked: Package uses ${package.currency}, gateway configured for ${config.currency}.',
      );
    }

    final effectiveOwner = (childName ?? clientName).trim();
    if (_hasActiveFirestoreBackend) {
      final pendingSnap = await _db
          .collection('subscriptions')
          .where('userId', isEqualTo: clientId)
          .where('pendingApproval', isEqualTo: true)
          .get();

      final hasDuplicatePending = pendingSnap.docs.any((doc) {
        final d = doc.data();
        final docBranch = (d['branchId'] as String? ?? d['branch_id'] as String? ?? branchId).trim();
        final docOwner = (d['ownerName'] as String? ?? '').trim();
        return docBranch == branchId &&
            docOwner.toLowerCase() == effectiveOwner.toLowerCase();
      });

      if (hasDuplicatePending) {
        throw StateError('payment.duplicate_pending_iban_err');
      }
    }

    final timestamp = DateTime.now();
    final epoch = timestamp.millisecondsSinceEpoch;
    final cleanCode = branchId.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final branchShort = cleanCode.isEmpty
        ? 'BR'
        : cleanCode.substring(0, math.min(6, cleanCode.length));
    final txPrefix = branchId == 'vienna'
        ? 'TX-VIE-BANK'
        : (branchId == 'kyiv' ? 'TX-KYIV-BANK' : 'TX-$branchShort-BANK');
    final txId = '$txPrefix-${epoch.toString().substring(epoch.toString().length - 6)}';

    final recPrefix = branchId == 'vienna'
        ? 'REC-VIE-REQ'
        : (branchId == 'kyiv' ? 'REC-KYIV-REQ' : 'REC-$branchShort-REQ');
    final recNumber = '$recPrefix-${epoch.toString().substring(epoch.toString().length - 5)}';

    final paymentDocId = 'pay_${epoch}_${package.id}';
    final subId = 'sub_${epoch}_${(childName ?? clientName).hashCode.abs()}';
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
        'isMockPayment': false,
        'isTestMode': config.isTestMode,
        'pendingApproval': true,
        'subscriptionId': subId,
        'iban': config.legalEntityDetails['iban'] ?? '',
        'companyName': config.legalEntityDetails['companyName'] ?? '',
      },
    );

    if (_hasActiveFirestoreBackend) {
      final batch = _db.batch();

      final paymentRef = _db.collection('payments').doc(transaction.id);
      batch.set(paymentRef, transaction.toMap());

      final newSubscription = Subscription(
        id: subId,
        userId: clientId,
        totalClasses: package.classes,
        remainingClasses: package.classes,
        isActive: false, // inactive until approved!
        pendingApproval: true,
        paymentDocId: paymentDocId,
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
        'validityDays': package.validityDays,
        'pendingApproval': true,
        'paymentMethod': 'bank_transfer',
        'paymentDocId': paymentDocId,
        'createdAt': FieldValue.serverTimestamp(),
      };

      final subRef = _db.collection('subscriptions').doc(newSubscription.id);
      batch.set(subRef, subData);

      await batch.commit();
      debugPrint('BranchPaymentService: Bank transfer payment $paymentDocId and Subscription $subId queued for approval.');
    }

    return PaymentReceipt.fromTransaction(
      transaction: transaction,
      config: config,
      classesCount: package.classes,
      validityDays: package.validityDays,
    );
  }

  /// Підтвердження оплати за реквізитами адміністратором або власником
  Future<void> confirmPendingSubscription(
    String subId, {
    String? paymentId,
    DateTime? now,
  }) async {
    try {
      final subRef = _db.collection('subscriptions').doc(subId);
      final subSnap = await subRef.get();
      if (!subSnap.exists) return;

      final data = subSnap.data() ?? {};
      final String? clientId = data['userId'] as String? ?? data['user_id'] as String?;
      final String? effectivePaymentId = paymentId ?? data['paymentDocId'] as String?;
      final String serviceName = data['serviceName'] as String? ?? 'Абонемент';
      final String branchId = data['branchId'] as String? ?? data['branch_id'] as String? ?? 'kyiv';

      int validityDays = (data['validityDays'] as num?)?.toInt() ?? 0;
      if (validityDays <= 0 && effectivePaymentId != null && effectivePaymentId.isNotEmpty) {
        final paySnap = await _db.collection('payments').doc(effectivePaymentId).get();
        final meta = paySnap.data()?['metadata'];
        if (meta is Map && meta['validityDays'] is num) {
          validityDays = (meta['validityDays'] as num).toInt();
        }
      }
      if (validityDays <= 0) {
        final matchedPkg = SubscriptionPackageCatalog.matchByServiceName(
          serviceName,
          branchId: branchId,
        );
        validityDays = matchedPkg?.validityDays ?? 30;
      }

      final confirmedNow = now ?? DateTime.now();
      final refreshedExpiry = confirmedNow.add(Duration(days: validityDays));

      final batch = _db.batch();

      batch.update(subRef, {
        'isActive': true,
        'pendingApproval': false,
        'expiryDate': refreshedExpiry.toIso8601String(),
        'confirmedAt': FieldValue.serverTimestamp(),
      });

      if (effectivePaymentId != null && effectivePaymentId.isNotEmpty) {
        final payRef = _db.collection('payments').doc(effectivePaymentId);
        final orgId = data['organizationId'] as String? ??
            data['organization_id'] as String? ??
            'cityswim';
        batch.set(payRef, {
          'branchId': branchId,
          'branch_id': branchId,
          'organizationId': orgId,
          'organization_id': orgId,
          'status': 'completed',
          'confirmedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (clientId != null && clientId.isNotEmpty) {
        final notifRef = _db.collection('notifications').doc();
        String? clientLang;
        try {
          final clientSnap = await _db.collection('users').doc(clientId).get();
          final rawLang = (clientSnap.data()?['language'] as String? ??
                  clientSnap.data()?['preferredLanguage'] as String?)
              ?.trim()
              .toLowerCase();
          if (rawLang == 'uk' ||
              rawLang == 'de' ||
              rawLang == 'en' ||
              rawLang == 'ru') {
            clientLang = rawLang;
          }
        } catch (_) {}

        final branchLang = BranchInvitationService.getRegisteredBranch(branchId)
                ?.defaultLanguage
                .toLowerCase() ??
            (branchId == 'vienna' ? 'de' : 'uk');
        final notifLang = clientLang ??
            (branchId == 'vienna' || branchLang == 'de'
                ? 'de'
                : (branchLang == 'en'
                    ? 'en'
                    : (branchLang == 'ru' ? 'ru' : 'uk')));
        final localizedService = SubscriptionPackageCatalog.localizeServiceName(
          serviceName,
          notifLang,
        );
        final notifTitle = switch (notifLang) {
          'de' => 'Abonnement aktiviert',
          'en' => 'Subscription activated',
          'ru' => 'Абонемент активирован',
          _ => 'Абонемент активовано',
        };
        final notifMessage = switch (notifLang) {
          'de' =>
            'Ihre Überweisung für „$localizedService“ wurde bestätigt. Viel Erfolg beim Schwimmtraining!',
          'en' =>
            'Your bank transfer for "$localizedService" has been confirmed. Enjoy your swim training!',
          'ru' =>
            'Оплата по реквизитам для абонемента «$localizedService» подтверждена. Желаем отличных тренировок!',
          _ =>
            'Оплату за реквізитами для абонемента «$localizedService» підтверджено. Бажаємо чудових тренувань!',
        };

        batch.set(notifRef, {
          'userId': clientId,
          'title': notifTitle,
          'message': notifMessage,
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

    // Require genuine authenticated session so Firestore security rules verify ownership
    if (FirebaseAuth.instance.currentUser == null ||
        FirebaseAuth.instance.currentUser!.isAnonymous) {
      throw StateError(
        _trPaymentOrFallback(
          'payment.err_auth_required',
          const {},
          'Необхідна авторизована сесія клієнта для створення платежу LiqPay.',
        ),
      );
    }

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
      'language': const {'uk', 'en', 'de', 'ru'}.contains(language.trim().toLowerCase())
          ? language.trim().toLowerCase()
          : 'uk',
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
    final isSandbox = (orderData['liqpayStatus'] as String?)?.toLowerCase() == 'sandbox' ||
        (orderData['isSandbox'] == true);

    final transaction = PaymentTransaction(
      id: (orderData['paymentDocId'] as String?) ?? 'pay_${epoch}_${package.id}',
      organizationId: config.organizationId,
      branchId: 'kyiv',
      clientId: (orderData['clientId'] as String?) ?? '',
      clientName: (orderData['clientName'] as String?) ?? '',
      childId: orderData['childId'] as String?,
      childName: orderData['childName'] as String?,
      packageId: package.id,
      packageName: (orderData['packageName'] as String?) ?? package.name,
      amount: (orderData['amount'] as num?)?.toDouble() ?? package.price.toDouble(),
      currency: 'UAH',
      currencySymbol: '₴',
      paymentGateway: 'LiqPay',
      status: PaymentStatus.completed,
      transactionId: txId,
      receiptNumber: recNumber,
      paymentMethod: payMethod,
      createdAt: now,
      metadata: {
        'isMockPayment': isSandbox,
        'isTestMode': isSandbox,
      },
    );

    return PaymentReceipt.fromTransaction(
      transaction: transaction,
      config: config,
      classesCount: package.classes,
      validityDays: package.validityDays,
    );
  }
}
