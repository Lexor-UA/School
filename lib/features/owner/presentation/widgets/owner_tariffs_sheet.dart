import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:swimming_school_app/core/theme/app_theme_provider.dart';
import 'package:swimming_school_app/features/subscription/controllers/tariff_catalog_controller.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/controllers/tenancy_controller.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';
import 'package:swimming_school_app/core/utils/display_formatters.dart';

class OwnerTariffsSheet extends ConsumerStatefulWidget {
  final String? initialBranchId;

  const OwnerTariffsSheet({super.key, this.initialBranchId});

  static Future<void> show(BuildContext context, {String? initialBranchId}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OwnerTariffsSheet(initialBranchId: initialBranchId),
    );
  }

  @override
  ConsumerState<OwnerTariffsSheet> createState() => _OwnerTariffsSheetState();
}

class _OwnerTariffsSheetState extends ConsumerState<OwnerTariffsSheet> {
  late String _selectedBranchId;
  int _selectedFilterIndex = 0;

  @override
  void initState() {
    super.initState();
    final tenancy = ref.read(tenancyControllerProvider);
    final candidate = widget.initialBranchId?.trim();
    if (candidate != null && candidate.isNotEmpty) {
      _selectedBranchId = candidate;
    } else if (tenancy.activeBranchId != null &&
        tenancy.activeBranchId!.isNotEmpty) {
      _selectedBranchId = tenancy.activeBranchId!;
    } else {
      _selectedBranchId = tenancy.availableBranches.first.id;
    }
  }

  List<SubscriptionPackage> _applyFilter(List<SubscriptionPackage> all) {
    switch (_selectedFilterIndex) {
      case 1:
        return all
            .where((p) => p.ageGroup == null && !p.isIndividual && !p.isSplit)
            .toList();
      case 2:
        return all.where((p) => p.isAdult == false).toList();
      case 3:
        return all.where((p) => p.isAdult == true).toList();
      case 4:
        return all.where((p) => p.isIndividual || p.isSplit).toList();
      default:
        return all;
    }
  }

  void _openPackageEditor(
    BuildContext context,
    Branch branch, {
    SubscriptionPackage? existing,
  }) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditTariffPackageSheet(
        branch: branch,
        existingPackage: existing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final tenancy = ref.watch(tenancyControllerProvider);
    ref.watch(tariffCatalogControllerProvider);

    final branches = tenancy.availableBranches;
    final selectedBranch = branches.firstWhere(
      (b) => b.id == _selectedBranchId,
      orElse: () => branches.first,
    );

    final allPackages = ref
        .read(tariffCatalogControllerProvider.notifier)
        .packagesForOwner(selectedBranch);
    final filteredPackages = _applyFilter(allPackages);
    final lang = context.locale.languageCode;

    final sheetBg = isDark ? const Color(0xFF09182B) : const Color(0xFFF5FAFF);
    final cardBg = isDark ? const Color(0xFF0F2238) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : const Color(0xFFBAE6FD);
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    final filterLabels = [
      'tariffs.filter_all'.tr(),
      'tariffs.filter_core'.tr(),
      'tariffs.filter_kids'.tr(),
      'tariffs.filter_adults'.tr(),
      'tariffs.filter_personal'.tr(),
    ];

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.14),
                blurRadius: 32,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Drag handle
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: themeConfig.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),

                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 14, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: themeConfig.accentGradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          LucideIcons.tags,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'tariffs.manage_title'.tr(),
                              style: TextStyle(
                                color: themeConfig.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'tariffs.manage_subtitle'.tr(),
                              style: TextStyle(
                                color: themeConfig.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          LucideIcons.x,
                          color: themeConfig.textMuted,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),

                // Branch Selector Row
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: branches.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final b = branches[index];
                      final isSelected = b.id == selectedBranch.id;
                      final branchTitle = (b.id == 'kyiv' || b.id == 'vienna')
                          ? DisplayFormatters.localizedBranchCity(b.id, lang)
                          : b.name;
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedBranchId = b.id);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? accent
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : Colors.white),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? accent : borderColor,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                b.flagEmoji,
                                style: const TextStyle(fontSize: 15),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$branchTitle (${b.currencySymbol})',
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : themeConfig.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 10),

                // Category Filters + Add Tariff Action
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: filterLabels.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: 6),
                            itemBuilder: (context, index) {
                              final active = _selectedFilterIndex == index;
                              return InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _selectedFilterIndex = index);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? accent.withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: active
                                          ? accent.withValues(alpha: 0.55)
                                          : borderColor,
                                    ),
                                  ),
                                  child: Text(
                                    filterLabels[index],
                                    style: TextStyle(
                                      color: active
                                          ? accent
                                          : themeConfig.textMuted,
                                      fontSize: 12,
                                      fontWeight: active
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () =>
                            _openPackageEditor(context, selectedBranch),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.plus, color: accent, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                'tariffs.add_btn'.tr(),
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // Packages List
                Expanded(
                  child: ListView.separated(
                    key: const ValueKey('owner_tariffs_list'),
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                    itemCount: filteredPackages.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final pkg = filteredPackages[index];
                      final audienceTag = pkg.isSplit
                          ? 'tariffs.format_split'.tr()
                          : (pkg.isIndividual
                                ? 'tariffs.format_individual'.tr()
                                : (pkg.isAdult == false
                                      ? 'tariffs.audience_child'.tr()
                                      : (pkg.isAdult == true
                                            ? 'tariffs.audience_adult'.tr()
                                            : 'tariffs.audience_any'.tr())));

                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => _openPackageEditor(
                            context,
                            selectedBranch,
                            existing: pkg,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: pkg.isActive
                                    ? borderColor
                                    : const Color(
                                        0xFFF59E0B,
                                      ).withValues(alpha: 0.45),
                              ),
                              boxShadow: isDark
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF0284C7,
                                        ).withValues(alpha: 0.06),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        pkg.getLocalizedName(lang),
                                        style: TextStyle(
                                          color: pkg.isActive
                                              ? themeConfig.textPrimary
                                              : themeConfig.textMuted,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          decoration: pkg.isActive
                                              ? null
                                              : TextDecoration.lineThrough,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _MetaPill(
                                            label: 'tariffs.lessons_validity_meta'
                                                .tr(
                                                  namedArgs: {
                                                    'classes': '${pkg.classes}',
                                                    'days':
                                                        '${pkg.validityDays}',
                                                  },
                                                ),
                                            color: accent,
                                            isDark: isDark,
                                          ),
                                          _MetaPill(
                                            label: pkg.ageGroup != null &&
                                                    pkg.ageGroup!.isNotEmpty
                                                ? '$audienceTag (${pkg.ageGroup})'
                                                : audienceTag,
                                            color: const Color(0xFF10B981),
                                            isDark: isDark,
                                          ),
                                          if (!pkg.isActive)
                                            _MetaPill(
                                              label:
                                                  'tariffs.hidden_badge'.tr(),
                                              color: const Color(0xFFF59E0B),
                                              isDark: isDark,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      pkg.formatLocalizedPrice(context.locale.languageCode),
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Icon(
                                      LucideIcons.pencil,
                                      size: 14,
                                      color: themeConfig.textMuted,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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

class _MetaPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool isDark;

  const _MetaPill({
    required this.label,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EditTariffPackageSheet extends ConsumerStatefulWidget {
  final Branch branch;
  final SubscriptionPackage? existingPackage;

  const _EditTariffPackageSheet({
    required this.branch,
    this.existingPackage,
  });

  @override
  ConsumerState<_EditTariffPackageSheet> createState() =>
      _EditTariffPackageSheetState();
}

class _EditTariffPackageSheetState
    extends ConsumerState<_EditTariffPackageSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _classesController;
  late final TextEditingController _validityController;
  late final TextEditingController _ageGroupController;
  late String _format; // group | individual | split
  late String _audience; // any | child | adult
  late bool _isActive;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final pkg = widget.existingPackage;
    _nameController = TextEditingController(text: pkg?.name ?? '');
    _priceController = TextEditingController(
      text: pkg != null ? '${pkg.price}' : '',
    );
    _classesController = TextEditingController(
      text: pkg != null ? '${pkg.classes}' : '8',
    );
    _validityController = TextEditingController(
      text: pkg != null ? '${pkg.validityDays}' : '30',
    );
    _ageGroupController = TextEditingController(text: pkg?.ageGroup ?? '');
    _format = pkg?.isSplit == true
        ? 'split'
        : (pkg?.isIndividual == true ? 'individual' : 'group');
    _audience = pkg?.isAdult == true
        ? 'adult'
        : (pkg?.isAdult == false ? 'child' : 'any');
    _isActive = pkg?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _classesController.dispose();
    _validityController.dispose();
    _ageGroupController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final name = _nameController.text.trim();
    final price = int.tryParse(_priceController.text.trim());
    final classes = int.tryParse(_classesController.text.trim());
    final validity = int.tryParse(_validityController.text.trim());

    if (name.isEmpty ||
        price == null ||
        price < 0 ||
        classes == null ||
        classes < 1 ||
        validity == null ||
        validity < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('tariffs.validation_error'.tr()),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final lang = context.locale.languageCode;
      final pkgId = widget.existingPackage?.id ??
          '${widget.branch.id}_custom_${DateTime.now().millisecondsSinceEpoch}';
      final ageGroup = _ageGroupController.text.trim();
      final bool? isAdult = _audience == 'any'
          ? null
          : (_audience == 'adult');
      final isIndividual = _format == 'individual';
      final isSplit = _format == 'split';

      final existingLocNames = widget.existingPackage?.localizedNames;
      final updatedLocNames = <String, String>{
        ...?existingLocNames,
        lang: name,
      };

      final pkg = SubscriptionPackage(
        id: pkgId,
        name: name,
        branchId: widget.branch.id,
        price: price,
        currency: widget.branch.currency,
        currencySymbol: widget.branch.currencySymbol,
        classes: classes,
        validityDays: validity,
        isAdult: isAdult,
        isIndividual: isIndividual,
        isSplit: isSplit,
        ageGroup: ageGroup.isNotEmpty ? ageGroup : null,
        localizedNames: updatedLocNames,
        localizedDescriptions: widget.existingPackage?.localizedDescriptions,
        description: widget.existingPackage?.description,
        isActive: _isActive,
        sortOrder: widget.existingPackage?.sortOrder,
      );

      await ref.read(tariffCatalogControllerProvider.notifier).savePackage(pkg);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('tariffs.saved_toast'.tr()),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _resetToDefault() async {
    final pkg = widget.existingPackage;
    if (pkg == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(tariffCatalogControllerProvider.notifier)
          .resetOrDeletePackage(pkg.id, widget.branch.id);
      if (!mounted) return;
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _inputDec({
    required String label,
    required bool isDark,
    required Color accent,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        fontSize: 13,
      ),
      filled: true,
      fillColor: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : const Color(0xFFBAE6FD),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : const Color(0xFFBAE6FD),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeConfig = ref.watch(appThemeControllerProvider);
    final isDark = themeConfig.isDark;
    final accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final isOverrideOrCustom = widget.existingPackage != null &&
        SubscriptionPackageCatalog.hasFirestoreOverride(
          widget.existingPackage!.id,
          widget.branch.id,
        );

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF09182B) : const Color(0xFFF5FAFF),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : const Color(0xFFBAE6FD),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.of(context).viewInsets.bottom + 32,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: themeConfig.textMuted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.existingPackage == null
                                ? 'tariffs.create_title'.tr()
                                : 'tariffs.edit_title'.tr(),
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(
                            LucideIcons.x,
                            color: themeConfig.textMuted,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameController,
                      style: TextStyle(color: themeConfig.textPrimary),
                      decoration: _inputDec(
                        label: 'tariffs.field_name'.tr(),
                        isDark: isDark,
                        accent: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _priceController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: themeConfig.textPrimary),
                            decoration: _inputDec(
                              label: 'tariffs.field_price'.tr(
                                namedArgs: {
                                  'currency': widget.branch.currencySymbol,
                                },
                              ),
                              isDark: isDark,
                              accent: accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _classesController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: themeConfig.textPrimary),
                            decoration: _inputDec(
                              label: 'tariffs.field_classes'.tr(),
                              isDark: isDark,
                              accent: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _validityController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: themeConfig.textPrimary),
                            decoration: _inputDec(
                              label: 'tariffs.field_validity'.tr(),
                              isDark: isDark,
                              accent: accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _ageGroupController,
                            style: TextStyle(color: themeConfig.textPrimary),
                            decoration: _inputDec(
                              label: 'tariffs.field_age_group'.tr(),
                              isDark: isDark,
                              accent: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _format,
                            isExpanded: true,
                            dropdownColor:
                                isDark ? const Color(0xFF131C2E) : Colors.white,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 13.5,
                            ),
                            decoration: _inputDec(
                              label: 'tariffs.field_format'.tr(),
                              isDark: isDark,
                              accent: accent,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'group',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.format_group'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'individual',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.format_individual'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'split',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.format_split'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _format = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _audience,
                            isExpanded: true,
                            dropdownColor:
                                isDark ? const Color(0xFF131C2E) : Colors.white,
                            style: TextStyle(
                              color: themeConfig.textPrimary,
                              fontSize: 13.5,
                            ),
                            decoration: _inputDec(
                              label: 'tariffs.field_audience'.tr(),
                              isDark: isDark,
                              accent: accent,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'any',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.audience_any'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'child',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.audience_child'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'adult',
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'tariffs.audience_adult'.tr(),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _audience = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : const Color(0xFFBAE6FD),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        value: _isActive,
                        onChanged: (val) => setState(() => _isActive = val),
                        activeThumbColor: accent,
                        title: Text(
                          'tariffs.active_switch'.tr(),
                          style: TextStyle(
                            color: themeConfig.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'tariffs.save_btn'.tr(),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    if (isOverrideOrCustom) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _isSaving ? null : _resetToDefault,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFF59E0B),
                          side: BorderSide(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'tariffs.reset_default_btn'.tr(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
