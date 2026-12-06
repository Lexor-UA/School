import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:swimming_school_app/core/router/app_router.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_dashboard.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/parent/models/child.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/subscription/models/subscription.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

/// Safe translation helper with clean Ukrainian fallback
String coachTr(String key, String fallback, {List<String>? args}) {
  final val = args != null ? key.tr(args: args) : key.tr();
  if (val == key || val.isEmpty) {
    if (args != null && args.isNotEmpty) {
      String res = fallback;
      for (int i = 0; i < args.length; i++) {
        res = res.replaceAll('{$i}', args[i]);
      }
      return res;
    }
    return fallback;
  }
  return val;
}

void showSwimmerDetailsSheet(
  BuildContext context,
  Child initialChild, {
  bool isMyStudent = false,
}) {
  final isAdult = initialChild.parentId == 'adult_swimmer';

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      return Consumer(
        builder: (bottomSheetCtx, ref, _) {
          final themeConfig = ref.watch(appThemeControllerProvider);
          final isDark = themeConfig.isDark;
          final currentUser = ref.watch(authControllerProvider);
          final isPrivileged = currentUser?.role == UserRole.admin || currentUser?.role == UserRole.owner || currentUser?.role == UserRole.superAdmin;
          final canViewContacts = isMyStudent || isPrivileged;

          return StreamBuilder<DocumentSnapshot>(
            stream: isAdult
                ? FirebaseFirestore.instance.collection('users').doc(initialChild.id).snapshots()
                : FirebaseFirestore.instance.collection('children').doc(initialChild.id).snapshots(),
            builder: (bottomSheetContext, snapshot) {
              final docData = (snapshot.hasData && snapshot.data != null && snapshot.data!.exists)
                  ? snapshot.data!.data() as Map<String, dynamic>?
                  : null;

              Child child;
              String? phone;

              if (isAdult) {
                int? adultAge;
                if (docData != null) {
                  phone = docData['phone']?.toString();
                  if (docData['birthDate'] != null) {
                    try {
                      DateTime birth;
                      if (docData['birthDate'] is Timestamp) {
                        birth = (docData['birthDate'] as Timestamp).toDate();
                      } else {
                        birth = DateTime.parse(docData['birthDate'].toString());
                      }
                      final now = DateTime.now();
                      int age = now.year - birth.year;
                      if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) {
                        age--;
                      }
                      adultAge = age;
                    } catch (_) {}
                  } else if (docData['age'] != null) {
                    adultAge = int.tryParse(docData['age'].toString());
                  }
                  child = Child(
                    id: snapshot.data!.id,
                    name: docData['name']?.toString() ?? initialChild.name,
                    age: adultAge ?? initialChild.age,
                    parentId: 'adult_swimmer',
                    branchId: docData['branchId']?.toString() ?? initialChild.branchId,
                  );
                } else {
                  child = initialChild;
                }
              } else {
                child = (docData != null)
                    ? Child.fromJson({'id': snapshot.data!.id, ...docData})
                    : initialChild;
              }

              return Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF111827) : Colors.white,
                  gradient: isDark
                      ? null
                      : const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0xFFF0F9FF)],
                        ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFBAE6FD),
                    width: isDark ? 1.0 : 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.45)
                          : const Color(0xFF0284C7).withValues(alpha: 0.12),
                      blurRadius: 24,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
                  ),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top drag bar & close button
                        Center(
                          child: Container(
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFBAE6FD),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'coach.swimmer_details_title'.tr(),
                              style: TextStyle(
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? Colors.transparent : Colors.white,
                                border: isDark ? null : Border.all(color: const Color(0xFFBAE6FD), width: 1.0),
                                boxShadow: isDark
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                              ),
                              child: IconButton(
                                icon: Icon(
                                  LucideIcons.x,
                                  color: isDark ? Colors.white60 : const Color(0xFF0284C7),
                                  size: 18,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Swimmer Hero Card
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E2638) : Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFBAE6FD),
                              width: isDark ? 1.0 : 1.1,
                            ),
                            boxShadow: isDark
                                ? null
                                : [
                                    BoxShadow(
                                      color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                                      blurRadius: 14,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: isAdult
                                        ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                                        : (isDark
                                            ? const [Color(0xFF0EA5E9), Color(0xFF0284C7)]
                                            : const [Color(0xFF0284C7), Color(0xFF0369A1)]),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (isAdult
                                              ? const Color(0xFF0284C7)
                                              : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)))
                                          .withValues(alpha: isDark ? 0.26 : 0.22),
                                      blurRadius: 14,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Text(
                                    child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      child.name,
                                      style: TextStyle(
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    if (isAdult)
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                              decoration: BoxDecoration(
                                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE0F2FE),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: isDark
                                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.6)
                                                      : const Color(0xFF7DD3FC),
                                                  width: 1.0,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    LucideIcons.user,
                                                    size: 11,
                                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      '${'coach.adult_swimmer_upper'.tr()}${((child.currentAge ?? child.age ?? 0) > 0) ? ' • ${DisplayFormatters.formatAgeLocalized(child.currentAge ?? child.age ?? 0, context.locale.languageCode)}' : ''}',
                                                      style: TextStyle(
                                                        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w800,
                                                        letterSpacing: 0.4,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE0F2FE),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isDark ? const Color(0xFF334155) : const Color(0xFF7DD3FC),
                                                width: 1.0,
                                              ),
                                            ),
                                            child: Text(
                                              ((child.currentAge ?? child.age ?? 0) > 0)
                                                  ? DisplayFormatters.formatAgeLocalized(
                                                      child.currentAge ?? child.age ?? 0,
                                                      context.locale.languageCode,
                                                    )
                                                  : 'coach.student_role'.tr(),
                                              style: TextStyle(
                                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    if (canViewContacts && phone != null && phone.trim().isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Icon(
                                            LucideIcons.phone,
                                            size: 12,
                                            color: isDark ? Colors.white54 : const Color(0xFF0284C7),
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                DisplayFormatters.formatPhoneDisplay(phone),
                                                maxLines: 1,
                                                style: TextStyle(
                                                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _CoachSwimmerDetailsBody(
                          child: child,
                          isAdult: isAdult,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    },
  );
}

void _confirmCoachLogout(BuildContext context, WidgetRef ref) {
  final isDark = ref.read(appThemeControllerProvider).isDark;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: isDark ? const Color(0xFFDC2626) : const Color(0xFFFECACA),
          width: 1.2,
        ),
      ),
      title: Text(
        'coach.end_shift'.tr(),
        style: TextStyle(
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Text(
        'coach.end_shift_confirm'.tr(),
        style: TextStyle(
          color: isDark ? Colors.white70 : const Color(0xFF475569),
          fontSize: 14,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(
            'coach.btn_cancel'.tr(),
            style: TextStyle(
              color: isDark ? Colors.white60 : const Color(0xFF0284C7),
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () async {
            final tabNotifier = ref.read(coachTabProvider.notifier);
            final router = ref.read(goRouterProvider);
            final authNotifier = ref.read(authControllerProvider.notifier);
            Navigator.pop(ctx);
            try {
              await authNotifier.logout();
            } catch (e) {
              debugPrint('Coach logout error: $e');
            }
            tabNotifier.setTab(0);
            router.go('/?skipSplash=true');
          },
          child: Text('coach.btn_logout'.tr(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}

void confirmCoachLogout(BuildContext context, WidgetRef ref) => _confirmCoachLogout(context, ref);

class _CoachSwimmerDetailsBody extends StatelessWidget {
  final Child child;
  final bool isAdult;
  final bool isDark;

  const _CoachSwimmerDetailsBody({
    required this.child,
    required this.isAdult,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E2638) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFBAE6FD);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Active Subscription Section
        Text(
          'coach.swimmer_sub_section'.tr(),
          style: TextStyle(
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: isAdult
              ? FirebaseFirestore.instance
                    .collection('subscriptions')
                    .where('userId', isEqualTo: child.id)
                    .snapshots()
              : FirebaseFirestore.instance
                    .collection('subscriptions')
                    .where('userId', isEqualTo: child.parentId)
                    .snapshots(),
          builder: (context, subSnap) {
            final docs = subSnap.data?.docs ?? const [];
            final parsed = docs
                .map((d) => Subscription.fromJson({'id': d.id, ...d.data()}))
                .where((s) {
                  if (!s.isActive || s.remainingClasses <= 0) return false;
                  if (s.expiryDate != null && DateTime.now().isAfter(s.expiryDate!)) {
                    return false;
                  }
                  if (isAdult) return true;
                  final owner = (s.ownerName ?? '').trim().toLowerCase();
                  return owner.isEmpty || owner == child.name.trim().toLowerCase();
                })
                .toList();

            if (parsed.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.creditCard, size: 17, color: textSecondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'coach.swimmer_no_active_sub'.tr(),
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final sub = parsed.first;
            final total = sub.totalClasses > 0 ? sub.totalClasses : 1;
            final progress = (sub.remainingClasses / total).clamp(0.0, 1.0);
            final expiry = sub.expiryDate != null
                ? DateFormat('dd.MM.yyyy').format(sub.expiryDate!)
                : 'admin.unlimited'.tr();

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.50 : 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.badgeCheck, size: 16, color: Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sub.serviceName?.isNotEmpty == true
                              ? SubscriptionPackageCatalog.localizeServiceName(
                                  sub.serviceName!,
                                  context.locale.languageCode,
                                )
                              : 'admin.sub_default_name'.tr(),
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${sub.remainingClasses}/$total',
                        style: const TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: isDark ? Colors.white10 : const Color(0xFFE0F2FE),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${'common.valid_until'.tr()}: $expiry',
                    style: TextStyle(color: textSecondary, fontSize: 11.5),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        // 2. Assigned Groups & Schedule
        Text(
          'coach.swimmer_groups_section'.tr(),
          style: TextStyle(
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('classes')
              .where('enrolledChildIds', arrayContains: child.id)
              .snapshots(),
          builder: (context, classSnap) {
            final docs = classSnap.data?.docs ?? const [];
            final seenTitles = <String>{};
            final groups = docs
                .map((d) => GroupClass.fromJson({'id': d.id, ...d.data()}))
                .where((c) => seenTitles.add('${c.title.trim().toLowerCase()}_${c.branchStartTime.weekday}'))
                .take(4)
                .toList();

            if (groups.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.waves, size: 17, color: textSecondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'coach.swimmer_no_groups'.tr(),
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return Column(
              children: groups.map((cls) {
                final timeRange =
                    '${DateFormat('EE', context.locale.languageCode).format(cls.branchStartTime)} • ${DateFormat('HH:mm').format(cls.branchStartTime)}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          LucideIcons.waves,
                          size: 15,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                cls.localizedTitle(context.locale.languageCode),
                                maxLines: 1,
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (cls.lane.isNotEmpty)
                              Text(
                                BranchConfig.translatePoolOrLane(
                                  cls.lane,
                                  context.locale.languageCode,
                                ),
                                style: TextStyle(color: textSecondary, fontSize: 11.5),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        timeRange,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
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
