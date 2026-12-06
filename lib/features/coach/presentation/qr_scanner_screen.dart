import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/controllers/subscription_controller.dart';
import 'package:swimming_school_app/features/schedule/models/group_class.dart';
import 'package:swimming_school_app/features/schedule/controllers/schedule_controller.dart';
import 'package:swimming_school_app/features/coach/models/qr_check_in_result.dart';
import 'package:swimming_school_app/features/coach/services/offline_qr_checkin_queue.dart';
import 'package:swimming_school_app/features/auth/controllers/auth_controller.dart';
import 'package:swimming_school_app/features/auth/models/app_user.dart';
import 'package:swimming_school_app/features/coach/presentation/coach_dashboard.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';

class QrScannerScreen extends ConsumerStatefulWidget {
  final GroupClass? targetClass;
  const QrScannerScreen({super.key, this.targetClass});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  final MobileScannerController cameraController = MobileScannerController();
  final TextEditingController _manualCodeController = TextEditingController();
  GroupClass? _selectedClass;
  bool _isScanned = false;
  bool _isTorchOn = false;
  bool _isProcessing = false;
  bool _didAttendAny = false;

  @override
  void initState() {
    super.initState();
    _selectedClass = widget.targetClass;
    Future.microtask(() {
      if (mounted) {
        ref
            .read(offlineQrCheckInControllerProvider.notifier)
            .refreshConnectivityAndSync();
      }
    });
  }

  @override
  void dispose() {
    cameraController.dispose();
    _manualCodeController.dispose();
    super.dispose();
  }

  Future<void> _processCode(String code) async {
    if (_isScanned || _isProcessing) return;

    if (_selectedClass == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('coach.qr_select_class_first'.tr()),
          backgroundColor: const Color(0xFFF59E0B),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isScanned = true;
      _isProcessing = true;
    });

    HapticFeedback.mediumImpact();

    final coachUser = ref.read(authControllerProvider);
    final result = await ref
        .read(subscriptionControllerProvider.notifier)
        .processQrCheckIn(
          code: code.trim(),
          targetClass: _selectedClass!,
          scanningCoachBranchId: coachUser?.branchId,
          scanningCoachBranchIds: coachUser?.branchIds,
        );

    if (!mounted) return;

    if (result.status == QrCheckInStatus.success) {
      _didAttendAny = true;
      HapticFeedback.heavyImpact();
    }

    await _showResultModal(result);
  }

  void _showSelectClassSheet(List<GroupClass> classes) {
    final isDark = ref.read(appThemeControllerProvider).isDark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0C1D33) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: isDark
                ? null
                : Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFBAE6FD),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'coach.qr_select_today_class'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: classes.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final c = classes[index];
                    final isSel = _selectedClass?.id == c.id;
                    final selAccent = isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7);
                    return ListTile(
                      dense: true,
                      tileColor: isSel
                          ? selAccent.withValues(alpha: 0.14)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF0F9FF)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isSel
                              ? selAccent
                              : (isDark
                                    ? Colors.transparent
                                    : const Color(0xFFBAE6FD)),
                        ),
                      ),
                      title: Text(
                        c.localizedTitle(context.locale.languageCode),
                        style: TextStyle(
                          color: isSel
                              ? selAccent
                              : (isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A)),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        '${DateFormat('HH:mm').format(c.branchStartTime)} - ${DateFormat('HH:mm').format(c.branchEndTime)}${c.lane.isNotEmpty ? ' • ${BranchConfig.translatePoolOrLane(c.lane, context.locale.languageCode)}' : ''}',
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF475569),
                          fontSize: 12,
                        ),
                      ),
                      trailing: isSel
                          ? Icon(LucideIcons.check, color: selAccent, size: 18)
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedClass = c;
                        });
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showResultModal(QrCheckInResult result) async {
    final isSuccess = result.status == QrCheckInStatus.success;

    Color themeColor;
    IconData statusIcon;
    String statusTitle;

    switch (result.status) {
      case QrCheckInStatus.success:
        themeColor = const Color(0xFF10B981); // Emerald
        statusIcon = LucideIcons.checkCircle2;
        statusTitle = 'coach.qr_status_success'.tr();
        break;
      case QrCheckInStatus.alreadyAttended:
        themeColor = const Color(0xFFF59E0B); // Amber
        statusIcon = LucideIcons.shieldAlert;
        statusTitle = 'coach.qr_status_already_attended'.tr();
        break;
      case QrCheckInStatus.wrongDate:
        themeColor = const Color(0xFFF97316); // Orange
        statusIcon = LucideIcons.calendarClock;
        statusTitle = 'coach.qr_status_wrong_date'.tr();
        break;
      case QrCheckInStatus.wrongService:
        themeColor = const Color(0xFFEF4444); // Red
        statusIcon = LucideIcons.badgeAlert;
        statusTitle = 'coach.qr_status_wrong_service'.tr();
        break;
      case QrCheckInStatus.expiredOrEmpty:
        themeColor = const Color(0xFFEF4444);
        statusIcon = LucideIcons.clockAlert;
        statusTitle = 'coach.qr_status_expired'.tr();
        break;
      case QrCheckInStatus.notFound:
        themeColor = const Color(0xFFEF4444);
        statusIcon = LucideIcons.alertTriangle;
        statusTitle = 'coach.qr_status_not_found'.tr();
        break;
    }

    final isDark = ref.read(appThemeControllerProvider).isDark;
    final rowAccent = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0284C7);
    final labelMuted = isDark ? Colors.white60 : const Color(0xFF64748B);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.88,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1D33) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
              border: Border.all(
                color: themeColor.withValues(alpha: 0.40),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: themeColor.withValues(alpha: isDark ? 0.25 : 0.16),
                  blurRadius: 30,
                  spreadRadius: 2,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
              // Glowing Icon Badge
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: themeColor.withValues(alpha: 0.15),
                  border: Border.all(
                    color: themeColor.withValues(alpha: 0.6),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: themeColor.withValues(alpha: isDark ? 0.4 : 0.2),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Icon(statusIcon, color: themeColor, size: 32),
              ),
              const SizedBox(height: 14),

              // Title
              Text(
                statusTitle,
                style: TextStyle(
                  color: primaryText,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.3,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),

              // Details card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : const Color(0xFFBAE6FD),
                  ),
                ),
                child: Column(
                  children: [
                    if (result.studentName != null &&
                        result.studentName!.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(LucideIcons.user, color: rowAccent, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            'coach.qr_label_client'.tr(),
                            style: TextStyle(color: labelMuted, fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              result.studentName!,
                              style: TextStyle(
                                color: primaryText,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (result.classTitle != null) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            LucideIcons.calendar,
                            color: rowAccent,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'coach.qr_label_class'.tr(),
                            style: TextStyle(color: labelMuted, fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              result.classTitle!,
                              style: TextStyle(
                                color: primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (result.subServiceName != null) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(LucideIcons.ticket, color: rowAccent, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            'coach.qr_label_subscription'.tr(),
                            style: TextStyle(color: labelMuted, fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              result.subServiceName!,
                              style: TextStyle(
                                color: primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (result.remainingClasses != null) ...[
                      Row(
                        children: [
                          Icon(LucideIcons.layers, color: rowAccent, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            'coach.qr_label_remaining'.tr(),
                            style: TextStyle(color: labelMuted, fontSize: 13),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: rowAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: rowAccent.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              '${result.remainingClasses}',
                              style: TextStyle(
                                color: rowAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Status message/explanation
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(
                  result.message,
                  style: TextStyle(
                    color: isSuccess
                        ? (isDark ? Colors.white70 : const Color(0xFF475569))
                        : themeColor,
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              if (result.queuedOffline) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.wifiOff,
                        color: Color(0xFFF59E0B),
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'qr_checkin.saved_offline_badge'.tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFF59E0B),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Action Buttons
              if (isSuccess) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          Navigator.pop(context, true);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark
                              ? Colors.white70
                              : const Color(0xFF334155),
                          side: BorderSide(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.2)
                                : const Color(0xFFCBD5E1),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'coach.qr_btn_finish'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          setState(() {
                            _isScanned = false;
                            _isProcessing = false;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'coach.qr_btn_next'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _isScanned = false;
                        _isProcessing = false;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'coach.qr_btn_scan_another'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ],
          ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final allClasses =
        ref.watch(scheduleControllerProvider).asData?.value ?? [];
    final currentUser = ref.watch(authControllerProvider);
    final activeBranch = ref.watch(effectiveBranchProvider);
    final now = DateTime.now();

    final branchTodayClasses = allClasses.where((c) {
      final matchesBranch =
          activeBranch.id.isEmpty ||
          c.branchId.isEmpty ||
          c.branchId == activeBranch.id ||
          (currentUser?.branchIds.contains(c.branchId) ?? false);
      if (!matchesBranch) return false;
      return c.branchStartTime.year == now.year &&
          c.branchStartTime.month == now.month &&
          c.branchStartTime.day == now.day;
    }).toList()..sort((a, b) => a.branchStartTime.compareTo(b.branchStartTime));

    final myTodayClasses =
        currentUser != null && currentUser.role == UserRole.coach
        ? branchTodayClasses
              .where((c) => isClassForCoach(c, currentUser))
              .toList()
        : branchTodayClasses;
    final todayClasses = myTodayClasses.isNotEmpty
        ? myTodayClasses
        : branchTodayClasses;

    if (_selectedClass == null && todayClasses.isNotEmpty) {
      _selectedClass = todayClasses.firstWhere(
        (c) => c.branchEndTime.isAfter(now),
        orElse: () => todayClasses.first,
      );
    }

    final offlineState = ref.watch(offlineQrCheckInControllerProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, _) {},
        child: Scaffold(
        backgroundColor: const Color(0xFF09182B),
        body: SafeArea(
          child: Column(
            children: [
              // Top App Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context, _didAttendAny),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.arrowLeft,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'coach.qr_access_control'.tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            'coach.qr_scan_sub'.tr(),
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!kIsWeb)
                      GestureDetector(
                        onTap: () {
                          cameraController.toggleTorch();
                          setState(() => _isTorchOn = !_isTorchOn);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _isTorchOn
                                ? const Color(
                                    0xFF38BDF8,
                                  ).withValues(alpha: 0.25)
                                : Colors.white.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _isTorchOn
                                  ? const Color(0xFF38BDF8)
                                  : Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Icon(
                            _isTorchOn ? LucideIcons.zap : LucideIcons.zapOff,
                            color: _isTorchOn
                                ? const Color(0xFF38BDF8)
                                : Colors.white70,
                            size: 20,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Offline / Pending Sync Queue Banner
              if (!offlineState.isOnline || offlineState.pendingCount > 0)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: (!offlineState.isOnline
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF38BDF8))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (!offlineState.isOnline
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF38BDF8))
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        !offlineState.isOnline
                            ? LucideIcons.wifiOff
                            : LucideIcons.refreshCw,
                        color: !offlineState.isOnline
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFF38BDF8),
                        size: 16,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          !offlineState.isOnline
                              ? (offlineState.pendingCount > 0
                                    ? '${'qr_checkin.offline_banner'.tr()} • ${'qr_checkin.pending_sync_count'.tr(namedArgs: {'count': '${offlineState.pendingCount}'})}'
                                    : 'qr_checkin.offline_banner'.tr())
                              : 'qr_checkin.pending_sync_count'.tr(
                                  namedArgs: {
                                    'count': '${offlineState.pendingCount}',
                                  },
                                ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (offlineState.pendingCount > 0) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: offlineState.isSyncing
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final synced = await ref
                                      .read(
                                        offlineQrCheckInControllerProvider
                                            .notifier,
                                      )
                                      .refreshConnectivityAndSync();
                                  if (!mounted) return;
                                  if (synced > 0) {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'qr_checkin.synced_toast'.tr(
                                            namedArgs: {'count': '$synced'},
                                          ),
                                        ),
                                        backgroundColor: const Color(
                                          0xFF10B981,
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                },
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF38BDF8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            offlineState.isSyncing
                                ? '...'
                                : 'qr_checkin.sync_now_btn'.tr(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Selected Class Indicator Banner
              if (_selectedClass != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F2644),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF38BDF8,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          LucideIcons.calendarCheck,
                          color: Color(0xFF38BDF8),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedClass!.localizedTitle(context.locale.languageCode),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${DateFormat('HH:mm').format(_selectedClass!.branchStartTime)} - ${DateFormat('HH:mm').format(_selectedClass!.branchEndTime)}${_selectedClass!.lane.isNotEmpty ? ' • ${BranchConfig.translatePoolOrLane(_selectedClass!.lane, context.locale.languageCode)}' : ''}',
                              style: const TextStyle(
                                color: Color(0xFF38BDF8),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (todayClasses.length > 1)
                        TextButton(
                          onPressed: () => _showSelectClassSheet(todayClasses),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF38BDF8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'common.change'.tr(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A1B0E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.alertTriangle,
                        color: Color(0xFFF59E0B),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          todayClasses.isEmpty
                              ? 'coach.no_classes_scheduled_today'.tr()
                              : 'coach.select_class_for_pass_deduction'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (todayClasses.isNotEmpty)
                        TextButton(
                          onPressed: () => _showSelectClassSheet(todayClasses),
                          child: Text(
                            'common.select'.tr(),
                            style: const TextStyle(
                              color: Color(0xFF38BDF8),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              // Scanner Viewport
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scanSize = (constraints.maxWidth * 0.72).clamp(
                        220.0,
                        270.0,
                      );
                      final centerOffset = Offset(
                        constraints.maxWidth / 2,
                        constraints.maxHeight / 2 - 20,
                      );
                      final cutoutRect = Rect.fromCenter(
                        center: centerOffset,
                        width: scanSize,
                        height: scanSize,
                      );

                      return ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: const Color(
                                0xFF38BDF8,
                              ).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Stack(
                            children: [
                              // 1. Full camera feed
                              Positioned.fill(
                                child: MobileScanner(
                                  controller: cameraController,
                                  onDetect: (capture) {
                                    if (_isScanned) return;
                                    final barcodes = capture.barcodes;
                                    if (barcodes.isNotEmpty) {
                                      final code = barcodes.first.rawValue;
                                      if (code != null && code.isNotEmpty) {
                                        _processCode(code);
                                      }
                                    }
                                  },
                                  errorBuilder: (context, error) {
                                    return Container(
                                      color: const Color(0xFF091424),
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(16),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Colors.amber.withValues(
                                                  alpha: 0.15,
                                                ),
                                                border: Border.all(
                                                  color: Colors.amber
                                                      .withValues(alpha: 0.4),
                                                ),
                                              ),
                                              child: const Icon(
                                                LucideIcons.cameraOff,
                                                color: Colors.amber,
                                                size: 36,
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              'coach.camera_unavailable'.tr(),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'coach.camera_permission_hint_manual'
                                                  .tr(),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.white.withValues(
                                                  alpha: 0.65,
                                                ),
                                                fontSize: 12.5,
                                                height: 1.4,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),

                              // 2. Camera Cutout Dimming Mask
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _CameraCutoutPainter(
                                    cutoutRect: cutoutRect,
                                    borderRadius: 22,
                                  ),
                                ),
                              ),

                              // 3. Cyber Reticle & Laser in scan area
                              Positioned(
                                left: cutoutRect.left,
                                top: cutoutRect.top,
                                width: scanSize,
                                height: scanSize,
                                child: Stack(
                                  children: [
                                    // Reticle corners, subtle frame & center crosshair
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: _ScannerReticlePainter(),
                                      ),
                                    ),

                                    // Confined Laser Sweeper
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(22),
                                      child: RepaintBoundary(
                                        child: _ScannerLaser(height: scanSize),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // 4. Sleek HUD Instruction Badge
                              Positioned(
                                left: 20,
                                right: 20,
                                top: cutoutRect.bottom + 20,
                                child: Center(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF081324,
                                        ).withValues(alpha: 0.88),
                                        borderRadius: BorderRadius.circular(
                                          20,
                                        ),
                                        border: Border.all(
                                          color: const Color(
                                            0xFF38BDF8,
                                          ).withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF38BDF8),
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(
                                                    0xFF38BDF8,
                                                  ).withValues(alpha: 0.6),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'coach.qr_scan_hint'.tr(),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // 5. Processing overlay
                              if (_isProcessing)
                                Positioned(
                                  left: cutoutRect.left,
                                  top: cutoutRect.top,
                                  width: scanSize,
                                  height: scanSize,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(22),
                                    child: Container(
                                      color: const Color(
                                        0xFF09182B,
                                      ).withValues(alpha: 0.90),
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SizedBox(
                                              width: 36,
                                              height: 36,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 3,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(Color(0xFF38BDF8)),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              'common.loading'.tr(),
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Manual Code Entry Sheet for Web / Fallback
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                decoration: BoxDecoration(
                  color: const Color(0xFF0C1D33).withValues(alpha: 0.95),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'coach.qr_manual_heading'.tr(),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.15),
                              ),
                            ),
                            child: TextField(
                              controller: _manualCodeController,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: InputDecoration(
                                hintText: 'coach.qr_manual_hint'.tr(),
                                hintStyle: const TextStyle(
                                  color: Colors.white38,
                                  fontSize: 12,
                                ),
                                prefixIcon: const Icon(
                                  LucideIcons.keyRound,
                                  color: Color(0xFF38BDF8),
                                  size: 18,
                                ),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onSubmitted: (val) {
                                if (val.trim().isNotEmpty) {
                                  _processCode(val.trim());
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0EA5E9),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () {
                            final code = _manualCodeController.text.trim();
                            if (code.isNotEmpty) _processCode(code);
                          },
                          child: Text(
                            'coach.qr_enter'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Darkens camera feed outside the target scanning square
class _CameraCutoutPainter extends CustomPainter {
  final Rect cutoutRect;
  final double borderRadius;

  const _CameraCutoutPainter({
    required this.cutoutRect,
    this.borderRadius = 22,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final cutoutPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(cutoutRect, Radius.circular(borderRadius)),
      );

    final overlayPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      cutoutPath,
    );

    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;

    canvas.drawPath(overlayPath, paint);
  }

  @override
  bool shouldRepaint(covariant _CameraCutoutPainter oldDelegate) =>
      oldDelegate.cutoutRect != cutoutRect ||
      oldDelegate.borderRadius != borderRadius;
}

/// Renders precision cyber reticle corners, outer frame and center crosshair
class _ScannerReticlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    const cornerLength = 32.0;
    const cornerRadius = 22.0;

    // Subtle outer border
    final borderPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(cornerRadius)),
      borderPaint,
    );

    // Neon glowing corners (glow layer + crisp core layer)
    final glowPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    final cornerPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    final corners = Path();

    // Top-Left
    corners.moveTo(0, cornerLength);
    corners.lineTo(0, cornerRadius);
    corners.arcToPoint(
      const Offset(cornerRadius, 0),
      radius: const Radius.circular(cornerRadius),
    );
    corners.lineTo(cornerLength, 0);

    // Top-Right
    corners.moveTo(size.width - cornerLength, 0);
    corners.lineTo(size.width - cornerRadius, 0);
    corners.arcToPoint(
      Offset(size.width, cornerRadius),
      radius: const Radius.circular(cornerRadius),
    );
    corners.lineTo(size.width, cornerLength);

    // Bottom-Right
    corners.moveTo(size.width, size.height - cornerLength);
    corners.lineTo(size.width, size.height - cornerRadius);
    corners.arcToPoint(
      Offset(size.width - cornerRadius, size.height),
      radius: const Radius.circular(cornerRadius),
    );
    corners.lineTo(size.width - cornerLength, size.height);

    // Bottom-Left
    corners.moveTo(cornerLength, size.height);
    corners.lineTo(cornerRadius, size.height);
    corners.arcToPoint(
      Offset(0, size.height - cornerRadius),
      radius: const Radius.circular(cornerRadius),
    );
    corners.lineTo(0, size.height - cornerLength);

    canvas.drawPath(corners, glowPaint);
    canvas.drawPath(corners, cornerPaint);

    // Center Crosshair
    final crosshairPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final cx = size.width / 2;
    final cy = size.height / 2;
    const chSize = 7.0;

    canvas.drawLine(
      Offset(cx - chSize, cy),
      Offset(cx + chSize, cy),
      crosshairPaint,
    );
    canvas.drawLine(
      Offset(cx, cy - chSize),
      Offset(cx, cy + chSize),
      crosshairPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Cyber laser beam with white-hot core, glowing wings and dynamic directional trailing aura
class _ScannerLaser extends StatefulWidget {
  final double height;

  const _ScannerLaser({required this.height});

  @override
  State<_ScannerLaser> createState() => _ScannerLaserState();
}

class _ScannerLaserState extends State<_ScannerLaser>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutSine,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final progress = _animation.value;
        final laserY = progress * widget.height;
        final isMovingDown = _controller.status != AnimationStatus.reverse;

        return CustomPaint(
          size: Size(double.infinity, widget.height),
          painter: _LaserPainter(laserY: laserY, isMovingDown: isMovingDown),
        );
      },
    );
  }
}

class _LaserPainter extends CustomPainter {
  final double laserY;
  final bool isMovingDown;

  _LaserPainter({required this.laserY, required this.isMovingDown});

  @override
  void paint(Canvas canvas, Size size) {
    const auraHeight = 28.0;

    // Directional trailing aura that trails behind the scan line
    final auraTop = isMovingDown
        ? (laserY - auraHeight).clamp(0.0, size.height)
        : laserY;
    final auraBottom = isMovingDown
        ? laserY
        : (laserY + auraHeight).clamp(0.0, size.height);

    if (auraBottom > auraTop) {
      final auraRect = Rect.fromLTRB(0, auraTop, size.width, auraBottom);
      final auraPaint = Paint()
        ..shader = LinearGradient(
          begin: isMovingDown ? Alignment.topCenter : Alignment.bottomCenter,
          end: isMovingDown ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [
            const Color(0xFF38BDF8).withValues(alpha: 0.0),
            const Color(0xFF38BDF8).withValues(alpha: 0.2),
          ],
        ).createShader(auraRect);
      canvas.drawRect(auraRect, auraPaint);
    }

    // Laser Glow (Neon halo)
    final glowPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.7)
      ..strokeWidth = 6.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawLine(
      Offset(8, laserY),
      Offset(size.width - 8, laserY),
      glowPaint,
    );

    // Laser core with white center & cyan gradient wings
    final linePaint = Paint()
      ..strokeWidth = 2.5
      ..shader = const LinearGradient(
        colors: [
          Color(0x0038BDF8),
          Color(0xFF38BDF8),
          Colors.white,
          Color(0xFF38BDF8),
          Color(0x0038BDF8),
        ],
        stops: [0.0, 0.2, 0.5, 0.8, 1.0],
      ).createShader(Rect.fromLTWH(0, laserY - 1.25, size.width, 2.5));

    canvas.drawLine(
      Offset(4, laserY),
      Offset(size.width - 4, laserY),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _LaserPainter oldDelegate) =>
      oldDelegate.laserY != laserY || oldDelegate.isMovingDown != isMovingDown;
}
