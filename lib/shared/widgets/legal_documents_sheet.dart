import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch_config.dart';
import 'package:swimming_school_app/features/tenancy/models/white_label_config.dart';

enum LegalDocumentType { privacy, terms }

/// Reusable clickable footer (`Політика конфіденційності • Умови використання`)
/// suitable for both the main authorization screen, auth modal sheets, and client profile.
class LegalLinksFooter extends ConsumerWidget {
  final Color? textColor;
  final Color? dotColor;
  final double fontSize;
  final bool forceDarkStyle;
  final bool showConsentPrefix;
  final bool showUnderline;

  const LegalLinksFooter({
    super.key,
    this.textColor,
    this.dotColor,
    this.fontSize = 11.5,
    this.forceDarkStyle = false,
    this.showConsentPrefix = false,
    this.showUnderline = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final _ = (context.locale, Localizations.maybeLocaleOf(context));
    final isDark =
        forceDarkStyle || ref.watch(appThemeControllerProvider).isDark;
    final resolvedTextColor = textColor ??
        (isDark
            ? const Color(0xFFBAE6FD).withValues(alpha: 0.85)
            : const Color(0xFF0369A1).withValues(alpha: 0.85));
    final resolvedDotColor = dotColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.35)
            : const Color(0xFF94A3B8));
    final prefixLabel = 'legal.auth_consent_prefix'.tr(context: context);
    final privacyLabel = 'common.privacy_policy'.tr(context: context);
    final termsLabel = 'common.terms_of_service'.tr(context: context);

    final linksRow = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: FittedBox(
        key: ValueKey('legal_links_${privacyLabel}_$termsLabel'),
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                HapticFeedback.lightImpact();
                showLegalDocumentSheet(
                  context,
                  initialType: LegalDocumentType.privacy,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  privacyLabel,
                  maxLines: 1,
                  style: TextStyle(
                    color: resolvedTextColor,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    decoration: showUnderline
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: resolvedTextColor.withValues(alpha: 0.50),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '•',
              style: TextStyle(
                color: resolvedDotColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                HapticFeedback.lightImpact();
                showLegalDocumentSheet(
                  context,
                  initialType: LegalDocumentType.terms,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  termsLabel,
                  maxLines: 1,
                  style: TextStyle(
                    color: resolvedTextColor,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    decoration: showUnderline
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: resolvedTextColor.withValues(alpha: 0.50),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!showConsentPrefix) {
      return linksRow;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, anim) =>
              FadeTransition(opacity: anim, child: child),
          child: Text(
            prefixLabel,
            key: ValueKey('legal_prefix_$prefixLabel'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.46)
                  : const Color(0xFF64748B),
              fontSize: 11.0,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.1,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 1),
        linksRow,
      ],
    );
  }
}

/// Opens the in-app Privacy Policy / Terms of Service modal sheet.
Future<void> showLegalDocumentSheet(
  BuildContext context, {
  LegalDocumentType initialType = LegalDocumentType.privacy,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => FractionallySizedBox(
      heightFactor: 0.90,
      child: LegalDocumentView(
        initialType: initialType,
        isModal: true,
        onClose: () => Navigator.of(sheetCtx).pop(),
      ),
    ),
  );
}

/// Standalone route screen for `/privacy` and `/terms`.
class LegalDocumentScreen extends StatelessWidget {
  final LegalDocumentType initialType;

  const LegalDocumentScreen({
    super.key,
    required this.initialType,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF041224),
      body: SafeArea(
        child: LegalDocumentView(
          initialType: initialType,
          isModal: false,
          onClose: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/?skipSplash=true');
            }
          },
        ),
      ),
    );
  }
}

class LegalDocumentView extends ConsumerStatefulWidget {
  final LegalDocumentType initialType;
  final bool isModal;
  final VoidCallback onClose;

  const LegalDocumentView({
    super.key,
    required this.initialType,
    required this.isModal,
    required this.onClose,
  });

  @override
  ConsumerState<LegalDocumentView> createState() => _LegalDocumentViewState();
}

class _LegalDocumentViewState extends ConsumerState<LegalDocumentView> {
  late LegalDocumentType _activeType;

  @override
  void initState() {
    super.initState();
    _activeType = widget.initialType;
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final langCode = context.locale.languageCode;
    final tenancyState = ref.watch(tenancyControllerProvider);
    final wl = tenancyState.organization.whiteLabelConfig;
    final activeBranch = tenancyState.effectiveBranch;
    final branchConfig = BranchConfig.forBranch(
      activeBranch.id,
      activeBranch.name,
      activeBranch.city,
    );

    final appName =
        wl.appName.trim().isNotEmpty ? wl.appName.trim() : 'CitySwim';
    final company = wl.localizedLegalEntityName(langCode);
    final taxId = wl.taxId ?? WhiteLabelConfig.citySwimDefault.taxId ?? '43273746';
    final duns =
        wl.dunsNumber ?? WhiteLabelConfig.citySwimDefault.dunsNumber ?? '537796440';
    final legalAddress = wl.localizedLegalAddress(langCode).isNotEmpty
        ? wl.localizedLegalAddress(langCode)
        : WhiteLabelConfig.citySwimDefault.localizedLegalAddress(langCode);

    // Region-specific contacts (used dynamically according to selected school region)
    final regionalEmail = branchConfig.contactEmail.trim().isNotEmpty
        ? branchConfig.contactEmail.trim()
        : (wl.supportEmail?.trim().isNotEmpty ?? false
              ? wl.supportEmail!.trim()
              : 'info@cityswim.ua');
    final regionalPhone = branchConfig.contactPhone.trim().isNotEmpty
        ? branchConfig.contactPhone.trim()
        : (wl.supportPhone?.trim().isNotEmpty ?? false
              ? wl.supportPhone!.trim()
              : '+380672032273');
    final regionalWebsite = branchConfig.websiteUrl.trim().isNotEmpty
        ? branchConfig.websiteUrl.trim()
        : (wl.websiteUrl?.trim().isNotEmpty ?? false
              ? wl.websiteUrl!.trim()
              : 'https://cityswim.ua');
    final primaryLocation = branchConfig.locations.isNotEmpty
        ? branchConfig.locations.first
        : null;
    final regionalAddress = primaryLocation != null
        ? primaryLocation.getLocalizedAddress(langCode)
        : activeBranch.localizedCity(langCode);

    final namedArgs = <String, String>{
      'app': appName,
      'company': company,
      'email': regionalEmail,
      'phone': regionalPhone,
      'website': regionalWebsite,
      'taxId': taxId,
    };

    final sections = _activeType == LegalDocumentType.privacy
        ? <_LegalSectionData>[
            _LegalSectionData(
              icon: LucideIcons.building2,
              title: 'legal.privacy_s1_title'.tr(context: context),
              body: 'legal.privacy_s1_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.database,
              title: 'legal.privacy_s2_title'.tr(context: context),
              body: 'legal.privacy_s2_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.target,
              title: 'legal.privacy_s3_title'.tr(context: context),
              body: 'legal.privacy_s3_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.baby,
              title: 'legal.privacy_s4_title'.tr(context: context),
              body: 'legal.privacy_s4_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.shieldCheck,
              title: 'legal.privacy_s5_title'.tr(context: context),
              body: 'legal.privacy_s5_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.userX,
              title: 'legal.privacy_s6_title'.tr(context: context),
              body: 'legal.privacy_s6_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
          ]
        : <_LegalSectionData>[
            _LegalSectionData(
              icon: LucideIcons.fileText,
              title: 'legal.terms_s1_title'.tr(context: context),
              body: 'legal.terms_s1_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.keyRound,
              title: 'legal.terms_s2_title'.tr(context: context),
              body: 'legal.terms_s2_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.calendarCheck2,
              title: 'legal.terms_s3_title'.tr(context: context),
              body: 'legal.terms_s3_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.heartPulse,
              title: 'legal.terms_s4_title'.tr(context: context),
              body: 'legal.terms_s4_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
            _LegalSectionData(
              icon: LucideIcons.headphones,
              title: 'legal.terms_s5_title'.tr(context: context),
              body: 'legal.terms_s5_body'.tr(
                context: context,
                namedArgs: namedArgs,
              ),
            ),
          ];

    final borderRadius = widget.isModal
        ? const BorderRadius.vertical(top: Radius.circular(30))
        : BorderRadius.zero;

    return ClipRRect(
      borderRadius: borderRadius,
      child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? const [Color(0xFF0C223B), Color(0xFF05101F)]
                  : const [Color(0xFFFFFFFF), Color(0xFFF0F9FF)],
            ),
            borderRadius: borderRadius,
            border: widget.isModal
                ? Border.all(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                        : const Color(0xFFBAE6FD),
                    width: 1.2,
                  )
                : null,
          ),
          child: Column(
            children: [
              if (widget.isModal) ...[
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.25)
                        : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
                            : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        _activeType == LegalDocumentType.privacy
                            ? LucideIcons.shieldCheck
                            : LucideIcons.scale,
                        size: 20,
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _activeType == LegalDocumentType.privacy
                                ? 'common.privacy_policy'.tr(context: context)
                                : 'common.terms_of_service'.tr(context: context),
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${'legal.updated_badge'.tr(context: context)}  •  ${activeBranch.flagEmoji} ${activeBranch.localizedCity(langCode)}',
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.55)
                                  : const Color(0xFF64748B),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onClose,
                      icon: Icon(
                        LucideIcons.x,
                        size: 20,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildTabChip(
                          context: context,
                          isDark: isDark,
                          selected: _activeType == LegalDocumentType.privacy,
                          label: 'common.privacy_policy'.tr(context: context),
                          onTap: () => setState(
                            () => _activeType = LegalDocumentType.privacy,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildTabChip(
                          context: context,
                          isDark: isDark,
                          selected: _activeType == LegalDocumentType.terms,
                          label: 'common.terms_of_service'.tr(context: context),
                          onTap: () => setState(
                            () => _activeType = LegalDocumentType.terms,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    4,
                    20,
                    MediaQuery.paddingOf(context).bottom + 36,
                  ),
                  itemCount: sections.length + 2,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (ctx, index) {
                    if (index == sections.length) {
                      return _buildRegionalBranchCard(
                        context: context,
                        isDark: isDark,
                        flag: activeBranch.flagEmoji,
                        cityName: activeBranch.localizedCity(langCode),
                        poolAddress: regionalAddress,
                        email: regionalEmail,
                        phone: regionalPhone,
                        website: regionalWebsite,
                        currencyAndTimezone:
                            '${activeBranch.currency} (${activeBranch.currencySymbol})  •  ${activeBranch.timezone}',
                      );
                    }
                    if (index == sections.length + 1) {
                      return _buildControllerFooterCard(
                        context: context,
                        isDark: isDark,
                        company: company,
                        taxId: taxId,
                        duns: duns,
                        legalAddress: legalAddress,
                        email: wl.supportEmail ?? 'info@cityswim.ua',
                        phone: wl.supportPhone ?? '+380672032273',
                      );
                    }
                    final section = sections[index];
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.10)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  section.icon,
                                  size: 17,
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF0284C7),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  section.title,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            section.body,
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.78)
                                  : const Color(0xFF334155),
                              fontSize: 13.0,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
    );
  }

  Widget _buildTabChip({
    required BuildContext context,
    required bool isDark,
    required bool selected,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                )
              : null,
          borderRadius: BorderRadius.circular(11),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected
                  ? Colors.white
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.70)
                        : const Color(0xFF475569)),
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegionalBranchCard({
    required BuildContext context,
    required bool isDark,
    required String flag,
    required String cityName,
    required String poolAddress,
    required String email,
    required String phone,
    required String website,
    required String currencyAndTimezone,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
              : const Color(0xFFBAE6FD),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$flag ${'legal.regional_contacts_title'.tr(context: context)} ($cityName)',
            style: TextStyle(
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            poolAddress,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$phone  •  $email',
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.78)
                  : const Color(0xFF334155),
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '$website  •  $currencyAndTimezone',
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.58)
                  : const Color(0xFF64748B),
              fontSize: 12.0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControllerFooterCard({
    required BuildContext context,
    required bool isDark,
    required String company,
    required String taxId,
    required String duns,
    required String legalAddress,
    required String email,
    required String phone,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF38BDF8).withValues(alpha: 0.12),
                  const Color(0xFF0284C7).withValues(alpha: 0.08),
                ]
              : const [Color(0xFFE0F2FE), Color(0xFFF0F9FF)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.28)
              : const Color(0xFF7DD3FC),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'legal.controller_card_title'.tr(context: context),
            style: TextStyle(
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            company,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${'legal.edrpou_label'.tr(context: context)}: $taxId  •  D-U-N-S: $duns',
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.80)
                  : const Color(0xFF334155),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (legalAddress.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              legalAddress,
              style: TextStyle(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.72)
                    : const Color(0xFF475569),
                fontSize: 12.0,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            phone.isNotEmpty ? '$email  •  $phone' : email,
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.75)
                  : const Color(0xFF334155),
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalSectionData {
  final IconData icon;
  final String title;
  final String body;

  const _LegalSectionData({
    required this.icon,
    required this.title,
    required this.body,
  });
}
