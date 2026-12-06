import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';

class WaitlistEntry {
  final String id;
  final String classId;
  final String userId;
  final String participantId;
  final String participantName;
  final String branchId;
  final String classTitle;
  final DateTime? classStartTime;
  final String status;
  final DateTime? createdAt;

  const WaitlistEntry({
    required this.id,
    required this.classId,
    required this.userId,
    required this.participantId,
    required this.participantName,
    required this.branchId,
    required this.classTitle,
    this.classStartTime,
    required this.status,
    this.createdAt,
  });

  factory WaitlistEntry.fromMap(String id, Map<String, dynamic> data) {
    DateTime? parseTs(dynamic raw) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is String) return DateTime.tryParse(raw);
      return null;
    }

    return WaitlistEntry(
      id: id,
      classId: data['classId']?.toString() ?? '',
      userId: data['userId']?.toString() ?? '',
      participantId: data['participantId']?.toString() ?? '',
      participantName: data['participantName']?.toString() ?? '',
      branchId: data['branchId']?.toString() ?? 'kyiv',
      classTitle: data['classTitle']?.toString() ?? '',
      classStartTime: parseTs(data['classStartTime']),
      status: data['status']?.toString() ?? 'waiting',
      createdAt: parseTs(data['createdAt']),
    );
  }
}

final clientWaitlistEntriesProvider =
    StreamProvider.autoDispose<List<WaitlistEntry>>((ref) {
      if (Firebase.apps.isEmpty) {
        return Stream.value(const <WaitlistEntry>[]);
      }
      final user = ref.watch(authControllerProvider);
      if (user == null) {
        return Stream.value(const <WaitlistEntry>[]);
      }

      return FirebaseFirestore.instance
          .collection('class_waitlist')
          .where('userId', isEqualTo: user.id)
          .snapshots()
          .map(
            (snap) => snap.docs
                .map((d) => WaitlistEntry.fromMap(d.id, d.data()))
                .where((entry) => entry.status == 'waiting')
                .toList(),
          )
          .handleError((Object _) {});
    });

final adminBranchWaitlistCountsProvider =
    StreamProvider.autoDispose<Map<String, int>>((ref) {
      if (Firebase.apps.isEmpty) {
        return Stream.value(const <String, int>{});
      }
      final activeBranch = ref.watch(effectiveBranchProvider);
      final isAllLocations = ref.watch(isAllLocationsSelectedProvider);

      return FirebaseFirestore.instance
          .collection('class_waitlist')
          .where('status', isEqualTo: 'waiting')
          .snapshots()
          .map((snap) {
            final counts = <String, int>{};
            for (final doc in snap.docs) {
              final data = doc.data();
              final branchId = data['branchId']?.toString() ?? 'kyiv';
              if (!isAllLocations && branchId != activeBranch.id) continue;
              final classId = data['classId']?.toString() ?? '';
              if (classId.isEmpty) continue;
              counts[classId] = (counts[classId] ?? 0) + 1;
            }
            return counts;
          })
          .handleError((Object _) {});
    });

class ClassWaitlistService {
  static String buildEntryId(String classId, String participantId) =>
      '${classId}_$participantId';

  static Future<void> joinWaitlist({
    required GroupClass groupClass,
    required String userId,
    required String participantId,
    required String participantName,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final entryId = buildEntryId(groupClass.id, participantId);
    await FirebaseFirestore.instance
        .collection('class_waitlist')
        .doc(entryId)
        .set({
          'id': entryId,
          'classId': groupClass.id,
          'userId': userId,
          'participantId': participantId,
          'participantName': participantName,
          'branchId': groupClass.branchId,
          'classTitle': groupClass.title,
          'classStartTime': Timestamp.fromDate(
            groupClass.startTime.toUtc(),
          ),
          'status': 'waiting',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  static Future<void> leaveWaitlist({
    required String classId,
    required String participantId,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final entryId = buildEntryId(classId, participantId);
    await FirebaseFirestore.instance
        .collection('class_waitlist')
        .doc(entryId)
        .delete();
  }
}
