import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/services/auth_gateway_client.dart';
import 'package:swimming_school_app/features/admin/controllers/admin_dashboard_controller.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/features/parent/models/family.dart';
import 'package:swimming_school_app/features/parent/presentation/graduate_child_sheet.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/services/schedule_domain_engine.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/dialogs/add_child_dialog.dart';
import 'package:swimming_school_app/features/admin/presentation/client_management/dialogs/edit_child_dialog.dart';

class ClientChildrenSection extends ConsumerWidget {
  final String clientId;
  final String clientName;
  final bool isDark;
  final List<String> parentIds;
  final Family? family;

  const ClientChildrenSection({
    super.key,
    required this.clientId,
    required this.clientName,
    required this.isDark,
    required this.parentIds,
    required this.family,
  });

    void _deleteChild(BuildContext context, WidgetRef ref, String childId, String childName) {
      final isDark = ref.read(appThemeControllerProvider).isDark;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: const Color(0xFFF43F5E).withValues(alpha: 0.35),
            ),
          ),
          title: Text(
            'admin.child_delete_title'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'admin.child_delete_confirm'.tr(namedArgs: {'name': childName}),
            style: TextStyle(
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'admin.cancel'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF43F5E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final db = FirebaseFirestore.instance;
                  bool deletedViaServer = false;
                  try {
                    deletedViaServer = await AuthGatewayClient.deleteChild(
                      childId: childId,
                    );
                  } catch (_) {
                    deletedViaServer = false;
                  }

                  if (!deletedViaServer) {
                    await db.collection('children').doc(childId).delete();
                    try {
                      final classesSnap = await db
                          .collection('classes')
                          .where('enrolledChildIds', arrayContains: childId)
                          .get();
                      final inputs = classesSnap.docs.map((doc) {
                        final data = doc.data();
                        final rawStart = data['startTime'];
                        final branchOrTz =
                            (data['timezone'] as String?)?.trim().isNotEmpty == true
                                ? data['timezone'] as String
                                : (data['branchId'] as String? ?? 'kyiv');
                        return ClassCleanupInput(
                          classId: doc.id,
                          title: data['title'] as String? ?? '',
                          startTime: rawStart != null
                              ? GroupClassDateCodec.parseUtc(
                                  rawStart,
                                  branchOrTimezone: branchOrTz,
                                )
                              : null,
                          enrolledChildIds: List<String>.from(
                            data['enrolledChildIds'] ?? const [],
                          ),
                          attendedChildIds: List<String>.from(
                            data['attendedChildIds'] ?? const [],
                          ),
                          bookedSubscriptions: (data['bookedSubscriptions'] as Map?)
                                  ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
                              const {},
                          isCustomBooking: data['isCustomBooking'] == true ||
                              data['createdByRole'] == 'parent',
                        );
                      }).toList();

                      final plan = ScheduleDomainEngine.evaluateChildDeletionCleanup(
                        childId: childId,
                        classes: inputs,
                      );

                      for (final mut in plan.classMutations) {
                        final refDoc = db.collection('classes').doc(mut.classId);
                        if (mut.deleteClass) {
                          await refDoc.delete();
                        } else {
                          await refDoc.update({
                            'enrolledChildIds': mut.updatedEnrolledChildIds,
                            'attendedChildIds': mut.updatedAttendedChildIds,
                            'bookedSubscriptions': mut.updatedBookedSubscriptions,
                          });
                        }
                      }

                      for (final entry in plan.refundsBySubId.entries) {
                        final sRef = db.collection('subscriptions').doc(entry.key);
                        final sSnap = await sRef.get();
                        if (sSnap.exists) {
                          final curRem =
                              (sSnap.data()?['remainingClasses'] as num?)?.toInt() ?? 0;
                          final nextRem = curRem + entry.value;
                          await sRef.update({
                            'remainingClasses': nextRem,
                            'isActive': nextRem > 0,
                          });
                        }
                      }

                      // Delete subscriptions owned exclusively by this child (non-Split)
                      final subsSnap = await db
                          .collection('subscriptions')
                          .where(
                            'userId',
                            whereIn: parentIds.isNotEmpty ? parentIds : [clientId],
                          )
                          .get();
                      for (final sDoc in subsSnap.docs) {
                        final sData = sDoc.data();
                        final owner =
                            (sData['ownerName'] as String?)?.trim().toLowerCase() ?? '';
                        final serviceLower =
                            (sData['serviceName'] as String?)?.toLowerCase() ?? '';
                        final isSplitSub = serviceLower.contains('спліт') ||
                            serviceLower.contains('split');
                        if (!isSplitSub &&
                            owner.isNotEmpty &&
                            owner == childName.trim().toLowerCase()) {
                          await sDoc.reference.delete();
                        }
                      }
                    } catch (err) {
                      debugPrint('Error cleaning up classes/subs for child: $err');
                    }
                  }

                  final admin = ref.read(authControllerProvider);
                  if (admin != null) {
                    await logAdminAction(
                      'admin.log_child_deleted'.tr(namedArgs: {'child': childName, 'client': clientName}),
                      admin.id,
                      branchId: family?.branchId,
                    );
                  }
                } catch (e) {
                  debugPrint('Error deleting child: $e');
                }
              },
              child: Text('admin.delete'.tr()),
            ),
          ],
        ),
      );
    }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _buildChildrenSection(context, ref);
  }

  Widget _buildChildrenSection(BuildContext context, WidgetRef ref) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.baby,
                      color: isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'admin.add_client_children_title'.tr(),
                          style: TextStyle(
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => showAddChildDialog(
                  context: context,
                  ref: ref,
                  clientId: clientId,
                  initialName: clientName,
                  parentIds: parentIds,
                  family: family,
                ),
                icon: Icon(
                  LucideIcons.plus,
                  color: isDark
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFF0284C7),
                  size: 15,
                ),
                label: Text(
                  'admin.add'.tr(),
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor:
                      (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                          .withValues(alpha: 0.12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('children')
                .where('parentId', whereIn: parentIds)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'admin.clients_no_children'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              }
  
              final children = snapshot.data!.docs;
              return Column(
                children: children.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final cId = doc.id;
                  final cName = data['name'] ?? 'common.child_default'.tr();
                  final cAge = data['age'] is int
                      ? data['age'] as int
                      : int.tryParse(data['age']?.toString() ?? '');
                  final childParentId = data['parentId'] as String?;
                  final isPartnerChild =
                      childParentId != null && childParentId != clientId;
                  final partnerName = family?.getOtherParentName(clientId);
  
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                            : const Color(0xFFCBD5E1),
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(
                                  0xFF003B73,
                                ).withValues(alpha: 0.03),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.12)
                                : const Color(0xFFE0F2FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Text('🏊', style: TextStyle(fontSize: 16)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    cName,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  if (isPartnerChild)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFFA78BFA,
                                        ).withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: const Color(
                                            0xFFA78BFA,
                                          ).withValues(alpha: 0.4),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        'admin.shared_with_partner'.tr(namedArgs: {
                                          'partner': partnerName ?? 'family.partner_default'.tr(),
                                        }),
                                        style: const TextStyle(
                                          color: Color(0xFFA78BFA),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  if (cAge != null && cAge >= 16)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF10B981,
                                        ).withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: const Color(
                                            0xFF10B981,
                                          ).withValues(alpha: 0.5),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        'admin.adult_16_plus_badge'.tr(),
                                        style: const TextStyle(
                                          color: Color(0xFF10B981),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                cAge != null
                                    ? '$cAge ${'admin.years_short'.tr()}'
                                    : 'admin.age_not_specified'.tr(),
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (cAge != null && cAge >= 16) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              final childObj = Child.fromJson({
                                'id': cId,
                                ...data,
                              });
                              GraduateChildSheet.show(context, childObj);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: isDark ? 0.25 : 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: 0.5),
                                  width: 0.9,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('🎓', style: TextStyle(fontSize: 12)),
                                  const SizedBox(width: 4),
                                  Text(
                                    'parent.graduate_btn'.tr(),
                                    style: const TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        IconButton(
                          icon: Icon(
                            LucideIcons.pencil,
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7),
                            size: 16,
                          ),
                          tooltip: 'admin.edit'.tr(),
                          onPressed: () => showEditChildDialog(
                            context: context,
                            ref: ref,
                            initialName: clientName,
                            childId: cId,
                            currentName: cName,
                            currentAge: cAge,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            LucideIcons.trash2,
                            color: Color(0xFFF43F5E),
                            size: 16,
                          ),
                          tooltip: 'admin.delete'.tr(),
                          onPressed: () => _deleteChild(context, ref, cId, cName),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      );
    }
}
