import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class SubscriptionFreezeRequest {
  final String id;
  final String subscriptionId;
  final String userId;
  final String ownerName;
  final String serviceName;
  final String branchId;
  final int requestedDays;
  final int? approvedDays;
  final String? reason;
  final String? photoBase64;
  final String status;
  final DateTime? createdAt;

  const SubscriptionFreezeRequest({
    required this.id,
    required this.subscriptionId,
    required this.userId,
    required this.ownerName,
    required this.serviceName,
    required this.branchId,
    required this.requestedDays,
    this.approvedDays,
    this.reason,
    this.photoBase64,
    required this.status,
    this.createdAt,
  });

  factory SubscriptionFreezeRequest.fromMap(
    String id,
    Map<String, dynamic> data,
  ) {
    final rawCreated = data['createdAt'];
    DateTime? parsedCreated;
    if (rawCreated is Timestamp) {
      parsedCreated = rawCreated.toDate();
    } else if (rawCreated is String) {
      parsedCreated = DateTime.tryParse(rawCreated);
    }

    return SubscriptionFreezeRequest(
      id: id,
      subscriptionId: data['subscriptionId']?.toString() ?? '',
      userId: data['userId']?.toString() ?? '',
      ownerName: data['ownerName']?.toString() ?? '',
      serviceName: data['serviceName']?.toString() ?? '',
      branchId: data['branchId']?.toString() ?? 'kyiv',
      requestedDays: (data['requestedDays'] is num)
          ? (data['requestedDays'] as num).toInt()
          : (int.tryParse(data['requestedDays']?.toString() ?? '') ?? 7),
      approvedDays: (data['approvedDays'] is num)
          ? (data['approvedDays'] as num).toInt()
          : int.tryParse(data['approvedDays']?.toString() ?? ''),
      reason: data['reason']?.toString(),
      photoBase64: data['photoBase64']?.toString(),
      status: data['status']?.toString() ?? 'pending',
      createdAt: parsedCreated,
    );
  }
}

final clientFreezeRequestsProvider =
    StreamProvider.autoDispose<List<SubscriptionFreezeRequest>>((ref) {
      if (Firebase.apps.isEmpty) {
        return Stream.value(const <SubscriptionFreezeRequest>[]);
      }
      final user = ref.watch(authControllerProvider);
      if (user == null) {
        return Stream.value(const <SubscriptionFreezeRequest>[]);
      }

      return FirebaseFirestore.instance
          .collection('subscription_freeze_requests')
          .where('userId', isEqualTo: user.id)
          .snapshots()
          .map((snap) {
            final items =
                snap.docs
                    .map(
                      (d) =>
                          SubscriptionFreezeRequest.fromMap(d.id, d.data()),
                    )
                    .toList()
                  ..sort((a, b) {
                    final at =
                        a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                    final bt =
                        b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                    return bt.compareTo(at);
                  });
            return items;
          })
          .handleError((Object _) {});
    });

final adminPendingFreezeRequestsProvider =
    StreamProvider.autoDispose<List<SubscriptionFreezeRequest>>((ref) {
      if (Firebase.apps.isEmpty) {
        return Stream.value(const <SubscriptionFreezeRequest>[]);
      }
      final activeBranch = ref.watch(effectiveBranchProvider);
      final isAllLocations = ref.watch(isAllLocationsSelectedProvider);

      return FirebaseFirestore.instance
          .collection('subscription_freeze_requests')
          .where('status', isEqualTo: 'pending')
          .snapshots()
          .map((snap) {
            final items =
                snap.docs
                    .map(
                      (d) =>
                          SubscriptionFreezeRequest.fromMap(d.id, d.data()),
                    )
                    .where(
                      (req) =>
                          isAllLocations ||
                          req.branchId == activeBranch.id,
                    )
                    .toList()
                  ..sort((a, b) {
                    final at =
                        a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                    final bt =
                        b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                    return bt.compareTo(at);
                  });
            return items;
          })
          .handleError((Object _) {});
    });

class SubscriptionFreezeService {
  /// Computes the extended subscription expiry date when approving [approvedDays]
  /// of freeze starting at [now].
  static DateTime computeNewExpiry(
    DateTime? oldExpiry,
    DateTime now,
    int approvedDays,
  ) {
    final baseDate =
        (oldExpiry != null && oldExpiry.isAfter(now)) ? oldExpiry : now;
    return baseDate.add(Duration(days: approvedDays));
  }

  static Future<void> submitFreezeRequest({
    required Subscription sub,
    required String userId,
    required int requestedDays,
    String? reason,
    String? photoBase64,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final clampedDays = requestedDays.clamp(3, 14);
    final trimmedReason = reason?.trim() ?? '';
    await FirebaseFirestore.instance
        .collection('subscription_freeze_requests')
        .add({
          'subscriptionId': sub.id,
          'userId': userId,
          'ownerName': sub.ownerName ?? '',
          'serviceName': sub.serviceName ?? '',
          'branchId': sub.branchId,
          'requestedDays': clampedDays,
          if (trimmedReason.isNotEmpty) 'reason': trimmedReason,
          if (photoBase64 != null && photoBase64.isNotEmpty)
            'photoBase64': photoBase64,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
  }

  static Future<void> cancelFreezeRequest(String requestId) async {
    if (Firebase.apps.isEmpty || requestId.isEmpty) return;
    await FirebaseFirestore.instance
        .collection('subscription_freeze_requests')
        .doc(requestId)
        .update({
          'status': 'cancelled',
          'updatedAt': FieldValue.serverTimestamp(),
        });
  }

  static Future<DateTime> approveFreezeRequest({
    required SubscriptionFreezeRequest request,
    required int approvedDays,
    required String adminId,
    required String notifTitle,
    required String Function(DateTime newExpiry) notifBodyBuilder,
  }) async {
    final now = DateTime.now();
    final safeDays = approvedDays.clamp(1, 30);
    if (Firebase.apps.isEmpty) {
      return computeNewExpiry(null, now, safeDays);
    }

    final db = FirebaseFirestore.instance;
    final subRef = db.collection('subscriptions').doc(request.subscriptionId);
    final reqRef = db
        .collection('subscription_freeze_requests')
        .doc(request.id);
    final notifRef = db.collection('notifications').doc();

    final subSnap = await subRef.get();
    DateTime? oldExpiry;
    if (subSnap.exists) {
      final rawExpiry = subSnap.data()?['expiryDate'];
      if (rawExpiry is Timestamp) {
        oldExpiry = rawExpiry.toDate();
      } else if (rawExpiry is String) {
        oldExpiry = DateTime.tryParse(rawExpiry);
      }
    }

    final newExpiry = computeNewExpiry(oldExpiry, now, safeDays);
    final frozenUntil = now.add(Duration(days: safeDays));

    final batch = db.batch();
    batch.update(subRef, {
      'expiryDate': Timestamp.fromDate(newExpiry),
      'freezeStartDate': Timestamp.fromDate(now),
      'frozenUntil': Timestamp.fromDate(frozenUntil),
      if (request.reason != null && request.reason!.isNotEmpty)
        'freezeReason': request.reason,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(reqRef, {
      'status': 'approved',
      'approvedDays': safeDays,
      'reviewedBy': adminId,
      'reviewedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(notifRef, {
      'userId': request.userId,
      'title': notifTitle,
      'message': notifBodyBuilder(newExpiry),
      'type': 'freeze_approved',
      'actionType': 'subscription',
      'icon': 'snowflake',
      'iconColor': 0xFF38BDF8,
      'branchId': request.branchId,
      'isRead': false,
      'timestamp': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return newExpiry;
  }

  static Future<void> rejectFreezeRequest({
    required SubscriptionFreezeRequest request,
    required String adminId,
    required String notifTitle,
    required String notifBody,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final db = FirebaseFirestore.instance;
    final reqRef = db
        .collection('subscription_freeze_requests')
        .doc(request.id);
    final notifRef = db.collection('notifications').doc();

    final batch = db.batch();
    batch.update(reqRef, {
      'status': 'rejected',
      'reviewedBy': adminId,
      'reviewedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(notifRef, {
      'userId': request.userId,
      'title': notifTitle,
      'message': notifBody,
      'type': 'freeze_rejected',
      'actionType': 'subscription',
      'icon': 'creditCard',
      'iconColor': 0xFFF59E0B,
      'branchId': request.branchId,
      'isRead': false,
      'timestamp': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
