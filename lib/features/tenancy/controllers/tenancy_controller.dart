import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:collection/collection.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/app_environment.dart';
import '../../../core/providers/shared_prefs_provider.dart';
import '../../auth/controllers/auth_controller.dart';
import '../../auth/models/app_user.dart';
import '../../auth/services/auth_gateway_client.dart';
import '../../payment/models/branch_payment_config.dart';
import '../models/organization.dart';
import '../models/branch.dart';
import '../models/branch_config.dart';
import '../services/branch_invitation_service.dart';
import '../utils/branch_timezone_helper.dart';
import '../../subscription/models/subscription_package.dart';
import '../../../shared/utils/currency_formatter.dart';
import '../../../shared/utils/password_security_helper.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';

/// Провайдер філії поточного авторизованого користувача (якщо не Owner/SuperAdmin)
final currentUserBranchIdProvider = Provider<String?>((ref) {
  try {
    final user = ref.watch(authControllerProvider);
    if (user != null && !user.isOwnerOrSuperAdmin) {
      return user.branchId;
    }
    final prefs = ref.watch(sharedPrefsProvider);
    final cachedBranchId = prefs.getString('userBranchId');
    if (cachedBranchId != null) {
      final cachedRole = prefs.getString('userRole');
      if (cachedRole != null && cachedRole != 'owner' && cachedRole != 'superAdmin') {
        return cachedBranchId;
      }
    }
  } catch (_) {
    // Безпечний fallback для тестів або відсутності Firebase
  }
  return null;
});

/// Стан системи Multi-Tenancy
class TenancyState {
  final Organization organization;
  final List<Branch> availableBranches;
  final Branch? activeBranch; // null коли увімкнено 'All Locations'
  final bool isAllLocations;

  const TenancyState({
    required this.organization,
    required this.availableBranches,
    required this.activeBranch,
    this.isAllLocations = false,
  });

  /// ID активної філії або null для All Locations
  String? get activeBranchId => activeBranch?.id;

  /// Чи увімкнено режим «Всі локації» (Owner mode)
  bool get isAllLocationsSelected => isAllLocations;

  /// Безпечне отримання поточної філії (якщо All Locations — повертає Kyiv для уникнення NPE)
  Branch get effectiveBranch =>
      activeBranch ??
      availableBranches.firstWhereOrNull((b) => b.id == 'kyiv') ??
      (availableBranches.isNotEmpty ? availableBranches.first : Branch.kyiv);

  /// Поточний символ валюти: ₴, € або комбінація всіх активних локацій (₴ / € / zł)
  String get currencySymbol {
    if (isAllLocations) {
      final symbols = availableBranches
          .map((b) => b.currencySymbol.trim())
          .where((s) => s.isNotEmpty)
          .toSet();
      return symbols.isNotEmpty ? symbols.join(' / ') : '₴ / €';
    }
    return activeBranch?.currencySymbol ?? '₴';
  }

  /// Поточний код валюти: UAH, EUR або комбінація всіх активних локацій (UAH / EUR / PLN)
  String get currencyCode {
    if (isAllLocations) {
      final codes = availableBranches
          .map((b) => b.currency.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .toSet();
      return codes.isNotEmpty ? codes.join(' / ') : 'UAH / EUR';
    }
    return activeBranch?.currency ?? 'UAH';
  }

  /// Поточна таймзона: Europe/Kyiv, Europe/Vienna
  String get timezone => activeBranch?.timezone ?? 'Europe/Kyiv';

  TenancyState copyWith({
    Organization? organization,
    List<Branch>? availableBranches,
    Branch? activeBranch,
    bool? isAllLocations,
    bool clearActiveBranch = false,
  }) {
    return TenancyState(
      organization: organization ?? this.organization,
      availableBranches: availableBranches ?? this.availableBranches,
      activeBranch: clearActiveBranch ? null : (activeBranch ?? this.activeBranch),
      isAllLocations: isAllLocations ?? this.isAllLocations,
    );
  }
}

/// Контролер управління мультитенантністю (Riverpod 3 Notifier)
class TenancyNotifier extends Notifier<TenancyState> {
  static const String _prefBranchKey = 'selected_branch_id';
  static const String _prefCustomBranchesKey = 'cached_custom_branches_v1';
  static const String _prefBrandingAppNameKey = 'white_label_app_name';
  static const String _prefBrandingColorKey = 'white_label_primary_color';
  StreamSubscription? _branchesSub;
  StreamSubscription? _orgSub;
  String? _pendingRequestedBranchId;

  void _registerBranchSubsystems(Branch b) {
    BranchConfig.forBranch(b.id, b.name, b.city);
    BranchInvitationService.registerBranch(b);
    BranchTimezoneHelper.registerBranchTimezone(b.id, b.timezone);
    CurrencyFormatter.registerBranchCurrency(
      b.id,
      currencyCode: b.currency,
      currencySymbol: b.currencySymbol,
    );
    BranchPaymentConfig.registerBranchConfig(
      branchId: b.id,
      organizationId: b.organizationId,
      branchName: b.name,
      city: b.city,
      country: b.country,
      currency: b.currency,
      currencySymbol: b.currencySymbol,
      provider: b.paymentProvider,
    );
    SubscriptionPackageCatalog.getPackagesForBranch(
      b.id,
      b.currency,
      b.currencySymbol,
    );
  }

  List<Branch> _loadInitialAvailableBranches(SharedPreferences prefs) {
    final Map<String, Branch> branchMap = {
      for (final b in Branch.defaultBranches) b.id: b,
    };
    final rawCustom = prefs.getString(_prefCustomBranchesKey);
    if (rawCustom != null && rawCustom.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCustom);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final b = Branch.fromJson(Map<String, dynamic>.from(item));
              branchMap[b.id] = b;
            }
          }
        }
      } catch (e) {
        debugPrint('[TenancyNotifier] Помилка читання кешу кастомних філій: $e');
      }
    }
    final list = branchMap.values.toList();
    for (final b in list) {
      _registerBranchSubsystems(b);
    }
    return list;
  }

  void _persistCustomBranchesCache(List<Branch> branches) {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      final customList = branches
          .where((b) => !b.isSystemDefault)
          .map((b) => b.toJson())
          .toList();
      prefs.setString(_prefCustomBranchesKey, jsonEncode(customList));
    } catch (_) {}
  }

  static Branch _buildProvisionalBranch(String branchId, {String? currencyHint}) {
    final cleanId = branchId.trim();
    final title = cleanId.isEmpty
        ? 'Branch'
        : '${cleanId[0].toUpperCase()}${cleanId.substring(1)}';
    final hint = (currencyHint ?? '').trim();
    String currency = 'EUR';
    String symbol = '€';
    if (hint == '₴' || hint.toUpperCase() == 'UAH') {
      currency = 'UAH';
      symbol = '₴';
    } else if (hint == 'zł' || hint.toUpperCase() == 'PLN') {
      currency = 'PLN';
      symbol = 'zł';
    } else if (hint == '\$' || hint.toUpperCase() == 'USD') {
      currency = 'USD';
      symbol = '\$';
    } else if (hint == '£' || hint.toUpperCase() == 'GBP') {
      currency = 'GBP';
      symbol = '£';
    }
    return Branch(
      id: cleanId,
      organizationId: 'cityswim',
      name: title,
      country: 'EU',
      city: title,
      timezone: 'Europe/Vienna',
      currency: currency,
      currencySymbol: symbol,
      defaultLanguage: 'en',
      paymentProvider: 'bank_transfer',
      createdAt: DateTime(2026, 1, 1),
    );
  }

  @override
  TenancyState build() {
    ref.onDispose(() {
      _branchesSub?.cancel();
      _orgSub?.cancel();
    });
    _pendingRequestedBranchId = null;

    final prefs = ref.watch(sharedPrefsProvider);
    final initialBranches = _loadInitialAvailableBranches(prefs);
    final savedBranchId = prefs.getString(_prefBranchKey);

    _initFirestoreBranches();
    _initFirestoreOrganization();

    Organization initialOrg = Organization.cityswim;
    final savedAppName = prefs.getString(_prefBrandingAppNameKey);
    final savedColor = prefs.getInt(_prefBrandingColorKey);
    if (savedAppName != null || savedColor != null) {
      final branding = Map<String, dynamic>.from(initialOrg.branding ?? {});
      if (savedAppName != null && savedAppName.isNotEmpty) {
        branding['appName'] = savedAppName;
      }
      if (savedColor != null) {
        branding['primaryColorValue'] = savedColor;
        branding['primaryColor'] = savedColor;
      }
      initialOrg = initialOrg.copyWith(
        name: savedAppName ?? initialOrg.name,
        branding: branding,
      );
    }

    // Пряма перевірка філії користувача для уникнення каскадного invalidateSelf під час білду віджетів
    String? userBranchId;
    String? userCurrencyHint;
    try {
      final user = ref.watch(authControllerProvider);
      if (user != null && !user.isOwnerOrSuperAdmin) {
        userBranchId = user.branchId;
        userCurrencyHint = prefs.getString('userCurrency');
      } else if (user == null) {
        final cachedBranchId = prefs.getString('userBranchId');
        final cachedRole = prefs.getString('userRole');
        if (cachedBranchId != null &&
            cachedBranchId.trim().isNotEmpty &&
            cachedRole != null &&
            cachedRole != 'owner' &&
            cachedRole != 'superAdmin') {
          userBranchId = cachedBranchId.trim();
        }
      }
    } catch (_) {}

    if (userBranchId != null && userBranchId.trim().isNotEmpty) {
      var userBranch = initialBranches.firstWhereOrNull((b) => b.id == userBranchId);
      final branchesForState = List<Branch>.from(initialBranches);
      if (userBranch == null) {
        userBranch = _buildProvisionalBranch(userBranchId, currencyHint: userCurrencyHint);
        _registerBranchSubsystems(userBranch);
        branchesForState.add(userBranch);
        _pendingRequestedBranchId = userBranchId;
      }
      return TenancyState(
        organization: initialOrg,
        availableBranches: branchesForState,
        activeBranch: userBranch,
        isAllLocations: false,
      );
    }

    // Для Owner (або неавторизованого стану) перевіряємо збережений вибір
    if (savedBranchId == 'all') {
      return TenancyState(
        organization: initialOrg,
        availableBranches: initialBranches,
        activeBranch: null,
        isAllLocations: true,
      );
    } else if (savedBranchId != null && savedBranchId.trim().isNotEmpty) {
      final target = initialBranches.firstWhereOrNull((b) => b.id == savedBranchId);
      if (target != null) {
        return TenancyState(
          organization: initialOrg,
          availableBranches: initialBranches,
          activeBranch: target,
          isAllLocations: false,
        );
      }
      // Філія збережена у SharedPreferences, але ще не гідрована з Firestore — чекаємо стрім без скидання вибору
      _pendingRequestedBranchId = savedBranchId.trim();
    }

    // За замовчуванням стартуємо з Kyiv
    return TenancyState(
      organization: initialOrg,
      availableBranches: initialBranches,
      activeBranch: initialBranches.firstWhereOrNull((b) => b.id == 'kyiv') ?? Branch.kyiv,
      isAllLocations: false,
    );
  }

  /// Ініціалізація та слухання організації (White-Label конфігурації) у Firestore
  void _initFirestoreOrganization() {
    try {
      final firestore = FirebaseFirestore.instance;
      _orgSub?.cancel();
      _orgSub = firestore
          .collection('organizations')
          .doc('cityswim')
          .snapshots()
          .listen((doc) {
        if (!doc.exists || doc.data() == null) return;
        try {
          final data = Map<String, dynamic>.from(doc.data()!);
          data['id'] = doc.id;
          final org = Organization.fromJson(data);
          state = state.copyWith(organization: org);

          final prefs = ref.read(sharedPrefsProvider);
          final wl = org.whiteLabelConfig;
          prefs.setString(_prefBrandingAppNameKey, wl.appName);
          prefs.setInt(_prefBrandingColorKey, wl.primaryColorValue);
        } catch (e) {
          debugPrint('[TenancyNotifier] Помилка парсингу організації: $e');
        }
      }, onError: (err) {
        debugPrint('[TenancyNotifier] Помилка стріму організації: $err');
      });
    } catch (_) {}
  }

  /// Ініціалізація та слухання колекції філій у Firestore в реальному часі
  void _initFirestoreBranches() {
    try {
      final firestore = FirebaseFirestore.instance;
      _branchesSub?.cancel();
      _branchesSub = firestore.collection('branches').snapshots().listen((snapshot) {
        if (snapshot.docs.isEmpty) return;

        final Map<String, Branch> branchMap = {
          for (final b in Branch.defaultBranches) b.id: b,
        };

        for (final doc in snapshot.docs) {
          try {
            final data = doc.data();
            data['id'] = doc.id;
            final branch = Branch.fromJson(data);
            branchMap[branch.id] = branch;
            _registerBranchSubsystems(branch);
          } catch (e) {
            debugPrint('[TenancyNotifier] Помилка парсингу філії: $e');
          }
        }

        final updatedList = branchMap.values.toList();
        _persistCustomBranchesCache(updatedList);

        Branch? nextActive = state.activeBranch;
        if (_pendingRequestedBranchId != null &&
            branchMap.containsKey(_pendingRequestedBranchId)) {
          nextActive = branchMap[_pendingRequestedBranchId];
          _pendingRequestedBranchId = null;
        } else if (state.activeBranch != null) {
          nextActive = branchMap[state.activeBranch!.id] ?? state.activeBranch;
        }

        state = state.copyWith(
          availableBranches: updatedList,
          activeBranch: nextActive,
        );
      }, onError: (err) {
        debugPrint('[TenancyNotifier] Помилка стріму філій Firestore: $err');
      });
    } catch (e) {
      debugPrint('[TenancyNotifier] Firestore недоступний (offline/test mode): $e');
    }
  }

  /// Перемикання поточної філії (тільки для Owner або SuperAdmin)
  Future<void> switchBranch(String branchId) async {
    try {
      final user = ref.read(authControllerProvider);
      if (user != null && !user.isOwnerOrSuperAdmin) {
        // Адміністратори та співробітники жорстко прив'язані до своєї філії
        return;
      }
    } catch (_) {}

    final prefs = ref.read(sharedPrefsProvider);
    _pendingRequestedBranchId = null;

    if (branchId == 'all') {
      await prefs.setString(_prefBranchKey, 'all');
      state = state.copyWith(
        isAllLocations: true,
        clearActiveBranch: true,
      );
      return;
    }

    final targetBranch = state.availableBranches.firstWhereOrNull((b) => b.id == branchId);
    if (targetBranch != null) {
      await prefs.setString(_prefBranchKey, targetBranch.id);
      state = state.copyWith(
        activeBranch: targetBranch,
        isAllLocations: false,
      );
    }
  }

  /// Аліас для вибору філії (наприклад при реєстрації чи переході за deep link)
  Future<void> selectBranch(String branchId) => switchBranch(branchId);

  /// Додавання нової філії (для масштабування майбутнього AquatixLab)
  void registerBranch(Branch branch) {
    _registerBranchSubsystems(branch);
    if (state.availableBranches.any((b) => b.id == branch.id)) {
      updateBranchInMemory(branch);
      return;
    }
    final updatedList = [...state.availableBranches, branch];
    _persistCustomBranchesCache(updatedList);
    Branch? nextActive = state.activeBranch;
    if (_pendingRequestedBranchId == branch.id) {
      nextActive = branch;
      _pendingRequestedBranchId = null;
    }
    state = state.copyWith(
      availableBranches: updatedList,
      activeBranch: nextActive,
    );
  }

  /// Оновлення філії в локальному стані
  void updateBranchInMemory(Branch branch) {
    _registerBranchSubsystems(branch);
    final updatedList = state.availableBranches
        .map((b) => b.id == branch.id ? branch : b)
        .toList();
    if (!updatedList.any((b) => b.id == branch.id)) {
      updatedList.add(branch);
    }
    _persistCustomBranchesCache(updatedList);
    Branch? nextActive = state.activeBranch;
    if (_pendingRequestedBranchId == branch.id || state.activeBranch?.id == branch.id) {
      nextActive = branch;
      if (_pendingRequestedBranchId == branch.id) {
        _pendingRequestedBranchId = null;
      }
    }
    state = state.copyWith(
      availableBranches: updatedList,
      activeBranch: nextActive,
    );
  }

  /// Створення нової філії та автоматичне створення її адміністратора та конфігурації басейнів у Firestore
  Future<void> createBranch(
    Branch branch, {
    int? adminSalary,
    String? adminName,
  }) async {
    try {
      final branchConfig = BranchConfig.createDefault(
        branchId: branch.id,
        branchName: branch.name,
        city: branch.city,
      );
      BranchConfig.registerConfig(branchConfig);
      _registerBranchSubsystems(branch);

      if (Firebase.apps.isNotEmpty) {
        final firestore = FirebaseFirestore.instance;

        // 1. Запис філії у Firestore
        await firestore
            .collection('branches')
            .doc(branch.id)
            .set(branch.toJson());

        // 2. Автоматичне створення окремої конфігурації басейну та локації для філії
        await firestore
            .collection('branch_configs')
            .doc(branch.id)
            .set(branchConfig.toJson(), SetOptions(merge: true));

        // 3. Ініціалізація дефолтних реквізитів IBAN для нової не-київської філії
        if (branch.id != 'kyiv') {
          final paymentCfg = BranchPaymentConfig.forBranch(branch.id);
          await firestore
              .collection('branch_payment_configs')
              .doc(branch.id)
              .set(paymentCfg.toMap(), SetOptions(merge: true));
        }

        // 4. Автоматичне створення адміністратора нової філії у колекції 'users'
        final adminDocId = 'admin_${branch.id}';
        final isUah = branch.currency.toUpperCase() == 'UAH';
        final defaultSalary = isUah ? 20000 : (branch.currency.toUpperCase() == 'PLN' ? 6500 : 1800);

        await firestore.collection('users').doc(adminDocId).set({
          'id': adminDocId,
          'name': (adminName != null && adminName.trim().isNotEmpty)
              ? adminName.trim()
              : 'Адміністратор ${branch.name}',
          'role': 'admin',
          'branchId': branch.id,
          'branchIds': [branch.id],
          'phone': '',
          'loginId': 'admin.${branch.id}@cityswim.at',
          'currency': branch.currencySymbol,
          'adminSalary': adminSalary ?? defaultSalary,
          'salaryType': 'monthly',
          'rateGroup': isUah ? 400 : (branch.currency.toUpperCase() == 'PLN' ? 90 : 25),
          'rateIndividual': isUah ? 450 : (branch.currency.toUpperCase() == 'PLN' ? 130 : 35),
          'rateSplit': isUah ? 600 : (branch.currency.toUpperCase() == 'PLN' ? 160 : 45),
          'avatarUrl': 'https://ui-avatars.com/api/?name=Admin+${Uri.encodeComponent(branch.name)}&background=8b5cf6&color=ffffff',
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        await AuthGatewayClient.manageCredentials(
          targetUserId: adminDocId,
          loginId: 'admin.${branch.id}@cityswim.at',
          password: PasswordSecurityHelper.generateSecureTemporaryPassword(
            length: 10,
          ),
          role: 'admin',
          branchId: branch.id,
          branchIds: [branch.id],
        ).catchError((_) {});
      }

      // 5. Оновлення локального стану та кешування у SharedPreferences
      registerBranch(branch);
    } catch (e) {
      rethrow;
    }
  }

  /// Оновлення параметрів існуючої філії
  Future<void> updateBranch(
    Branch branch, {
    int? adminSalary,
    String? adminName,
  }) async {
    try {
      if (Firebase.apps.isNotEmpty) {
        final firestore = FirebaseFirestore.instance;

        // 1. Оновлення документа філії у Firestore
        await firestore
            .collection('branches')
            .doc(branch.id)
            .set(branch.toJson(), SetOptions(merge: true));

        // 2. Оновлення даних адміністратора (якщо змінювалися)
        final adminDocId = 'admin_${branch.id}';
        var adminRef = firestore.collection('users').doc(adminDocId);
        var adminSnap = await adminRef.get();
        if (!adminSnap.exists && branch.id == 'kyiv') {
          adminRef = firestore.collection('users').doc('admin');
          adminSnap = await adminRef.get();
        }
        if (adminSnap.exists) {
          final updates = <String, dynamic>{
            'currency': branch.currencySymbol,
          };
          if (adminSalary != null) updates['adminSalary'] = adminSalary;
          if (adminName != null && adminName.trim().isNotEmpty) {
            updates['name'] = adminName.trim();
          }
          await adminRef.set(updates, SetOptions(merge: true));
        }
      }

      // 3. Оновлення конфігурацій
      _registerBranchSubsystems(branch);

      // 4. Оновлення локального списку філій
      final updatedList = state.availableBranches
          .map((b) => b.id == branch.id ? branch : b)
          .toList();
      if (!updatedList.any((b) => b.id == branch.id)) {
        updatedList.add(branch);
      }
      _persistCustomBranchesCache(updatedList);

      Branch? nextActive = state.activeBranch;
      if (state.activeBranch?.id == branch.id) {
        nextActive = branch;
      }

      state = state.copyWith(
        availableBranches: updatedList,
        activeBranch: nextActive,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Оновлення налаштувань White-Label брендингу організації
  Future<void> updateWhiteLabelBranding({
    required String appName,
    required int primaryColorValue,
  }) async {
    final normalizedName = appName.trim().isEmpty ? 'CitySwim' : appName.trim();
    final currentBranding = Map<String, dynamic>.from(state.organization.branding ?? {});
    currentBranding['appName'] = normalizedName;
    currentBranding['primaryColorValue'] = primaryColorValue;
    currentBranding['primaryColor'] = primaryColorValue;

    final updatedOrg = state.organization.copyWith(
      name: normalizedName,
      branding: currentBranding,
    );
    state = state.copyWith(organization: updatedOrg);

    try {
      final prefs = ref.read(sharedPrefsProvider);
      await prefs.setString(_prefBrandingAppNameKey, normalizedName);
      await prefs.setInt(_prefBrandingColorKey, primaryColorValue);
    } catch (_) {}

    try {
      await FirebaseFirestore.instance
          .collection('organizations')
          .doc(updatedOrg.id)
          .set(updatedOrg.toJson(), SetOptions(merge: true));
    } catch (e) {
      debugPrint('[TenancyNotifier] updateWhiteLabelBranding offline/test mode: $e');
    }
  }

  static String _trTenancyOrFallback(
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

  /// Видалення філії зі всіма її налаштуваннями
  Future<void> deleteBranch(String branchId) async {
    // 1. Захист системних базових філій
    if (branchId == 'kyiv' || branchId == 'vienna') {
      throw Exception(
        _trTenancyOrFallback(
          'tenancy.err_cannot_delete_core_branch',
          {'branchId': branchId},
          'Неможливо видалити базову системну філію ($branchId). Вона є кореневою для додатку.',
        ),
      );
    }

    final target = state.availableBranches.firstWhereOrNull((b) => b.id == branchId);
    if (target != null && target.isProtected) {
      throw Exception(
        _trTenancyOrFallback(
          'tenancy.err_branch_protected',
          {'name': target.name},
          'Філія "${target.name}" захищена від видалення. Щоб видалити, спочатку вимкніть захист у картці філії.',
        ),
      );
    }

    try {
      try {
        final firestore = FirebaseFirestore.instance;

        // 2. Видалення з Firestore
        await firestore.collection('branches').doc(branchId).delete();
        await firestore.collection('branch_configs').doc(branchId).delete();
        await firestore.collection('users').doc('admin_$branchId').delete();
      } catch (firestoreErr) {
        debugPrint('[TenancyNotifier] Помилка видалення з Firestore (offline/test mode): $firestoreErr');
      }

      // 3. Очищення кешів
      BranchConfig.removeConfig(branchId);
      BranchInvitationService.removeBranch(branchId);
      BranchTimezoneHelper.removeBranchTimezone(branchId);
      CurrencyFormatter.removeBranchCurrency(branchId);
      BranchPaymentConfig.removeBranchConfig(branchId);
      SubscriptionPackageCatalog.removeCustomPackages(branchId);

      // 4. Оновлення локального стану
      final updatedList = state.availableBranches.where((b) => b.id != branchId).toList();
      _persistCustomBranchesCache(updatedList);
      try {
        final prefs = ref.read(sharedPrefsProvider);
        if (prefs.getString(_prefBranchKey) == branchId) {
          await prefs.setString(_prefBranchKey, 'kyiv');
        }
      } catch (_) {}
      Branch? nextActive = state.activeBranch;
      if (state.activeBranch?.id == branchId) {
        nextActive = updatedList.firstWhereOrNull((b) => b.id == 'kyiv') ??
            (updatedList.isNotEmpty ? updatedList.first : Branch.kyiv);
      }

      state = state.copyWith(
        availableBranches: updatedList,
        activeBranch: nextActive,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Гарантує наявність адміністраторів для дефолтних філій (Київ та Відень) у Firestore
  Future<void> ensureDefaultBranchAdminsExist() async {
    try {
      final firestore = FirebaseFirestore.instance;
      final allowDemoSeed = !AppEnvironmentConfig.current.isProduction;

      // 1. Адміністратор Києва
      final kyivAdminRef = firestore.collection('users').doc('admin');
      final kyivSnap = await kyivAdminRef.get();
      if (!kyivSnap.exists) {
        if (allowDemoSeed) {
          await kyivAdminRef.set({
            'id': 'admin',
            'name': 'Адміністратор',
            'role': 'admin',
            'branchId': 'kyiv',
            'branchIds': ['kyiv'],
            'phone': '+380 (99) 000-00-01',
            'loginId': 'Admin',
            'currency': '₴',
            'adminSalary': 20000,
            'salaryType': 'monthly',
            'rateGroup': 400,
            'rateIndividual': 450,
            'rateSplit': 600,
            'avatarUrl': 'https://ui-avatars.com/api/?name=Admin&background=db2777&color=ffffff',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } else {
        final data = kyivSnap.data() ?? {};
        final role = (data['role'] as String?)?.toLowerCase();
        final updates = <String, dynamic>{};
        if (role != 'admin') updates['role'] = 'admin';
        if (data['branchId'] == null) updates['branchId'] = 'kyiv';
        if (data['currency'] == null) updates['currency'] = '₴';
        if (data['adminSalary'] == null) updates['adminSalary'] = 20000;
        if (updates.isNotEmpty) {
          await kyivAdminRef.set(updates, SetOptions(merge: true));
        }
      }

      // 2. Адміністратор Відня
      final viennaAdminRef = firestore.collection('users').doc('admin_vienna');
      final viennaSnap = await viennaAdminRef.get();
      if (!viennaSnap.exists) {
        if (allowDemoSeed) {
          await viennaAdminRef.set({
            'id': 'admin_vienna',
            'name': 'Admin Vienna',
            'role': 'admin',
            'branchId': 'vienna',
            'branchIds': ['vienna'],
            'phone': '+4367763148001',
            'loginId': 'vienna.admin@cityswim.at',
            'currency': '€',
            'adminSalary': 1900,
            'salaryType': 'monthly',
            'rateGroup': 25,
            'rateIndividual': 35,
            'rateSplit': 45,
            'avatarUrl': 'https://ui-avatars.com/api/?name=Vienna+Admin&background=8b5cf6&color=ffffff',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } else {
        final data = viennaSnap.data() ?? {};
        final role = (data['role'] as String?)?.toLowerCase();
        final updates = <String, dynamic>{};
        if (role != 'admin') updates['role'] = 'admin';
        if (data['branchId'] == null) updates['branchId'] = 'vienna';
        if (data['currency'] == null) updates['currency'] = '€';
        if (data['adminSalary'] == null) updates['adminSalary'] = 1900;
        if (updates.isNotEmpty) {
          await viennaAdminRef.set(updates, SetOptions(merge: true));
        }
      }
    } catch (_) {
      // Безпечно ігноруємо при відсутності мережі або в тестах
    }
  }
}

/// Головний провайдер системи мультитенантності
final tenancyControllerProvider =
    NotifierProvider<TenancyNotifier, TenancyState>(() => TenancyNotifier());

/// Провайдер поточної активної філії (може бути null, якщо обрано 'All Locations')
final activeBranchProvider = Provider<Branch?>((ref) {
  return ref.watch(tenancyControllerProvider).activeBranch;
});

/// Провайдер гарантованої поточної філії (не null, fallback на Kyiv)
final effectiveBranchProvider = Provider<Branch>((ref) {
  return ref.watch(tenancyControllerProvider).effectiveBranch;
});

/// Провайдер прапорця режиму «Всі локації» (для Owner)
final isAllLocationsSelectedProvider = Provider<bool>((ref) {
  return ref.watch(tenancyControllerProvider).isAllLocations;
});

/// Провайдер активного символу валюти ('₴', '€' або '₴ / €')
final activeCurrencySymbolProvider = Provider<String>((ref) {
  return ref.watch(tenancyControllerProvider).currencySymbol;
});

/// Провайдер активного коду валюти ('UAH', 'EUR' або 'UAH / EUR')
final activeCurrencyCodeProvider = Provider<String>((ref) {
  return ref.watch(tenancyControllerProvider).currencyCode;
});

/// Провайдер активної таймзони ('Europe/Kyiv', 'Europe/Vienna')
final activeTimezoneProvider = Provider<String>((ref) {
  return ref.watch(tenancyControllerProvider).timezone;
});

/// Провайдер доступних філій
final availableBranchesProvider = Provider<List<Branch>>((ref) {
  return ref.watch(tenancyControllerProvider).availableBranches;
});
