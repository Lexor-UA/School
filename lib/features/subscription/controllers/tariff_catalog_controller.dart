import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swimming_school_app/core/providers/shared_prefs_provider.dart';
import 'package:swimming_school_app/features/subscription/models/subscription_package.dart';
import 'package:swimming_school_app/features/tenancy/models/branch.dart';

@immutable
class TariffCatalogState {
  final int revision;
  final bool isLoading;
  final Map<String, List<SubscriptionPackage>> overridesByBranch;

  const TariffCatalogState({
    this.revision = 0,
    this.isLoading = false,
    this.overridesByBranch = const <String, List<SubscriptionPackage>>{},
  });

  TariffCatalogState copyWith({
    int? revision,
    bool? isLoading,
    Map<String, List<SubscriptionPackage>>? overridesByBranch,
  }) {
    return TariffCatalogState(
      revision: revision ?? this.revision,
      isLoading: isLoading ?? this.isLoading,
      overridesByBranch: overridesByBranch ?? this.overridesByBranch,
    );
  }
}

final tariffCatalogControllerProvider =
    NotifierProvider<TariffCatalogController, TariffCatalogState>(
      TariffCatalogController.new,
    );

class TariffCatalogController extends Notifier<TariffCatalogState> {
  static const String _prefsKey = 'cached_subscription_packages_v1';
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  @override
  TariffCatalogState build() {
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    final initialMap = _loadFromPrefs();
    SubscriptionPackageCatalog.setFirestorePackages(initialMap);

    if (Firebase.apps.isNotEmpty) {
      _subscribeToFirestore();
    }

    return TariffCatalogState(
      revision: 0,
      isLoading: false,
      overridesByBranch: initialMap,
    );
  }

  Map<String, List<SubscriptionPackage>> _loadFromPrefs() {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) {
        return const <String, List<SubscriptionPackage>>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <String, List<SubscriptionPackage>>{};
      final byBranch = <String, List<SubscriptionPackage>>{};
      for (final item in decoded) {
        if (item is Map) {
          final pkg = SubscriptionPackage.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (pkg.id.trim().isEmpty || pkg.branchId.trim().isEmpty) continue;
          byBranch.putIfAbsent(pkg.branchId, () => []).add(pkg);
        }
      }
      return byBranch;
    } catch (e) {
      debugPrint('Failed to read cached subscription packages: $e');
      return const <String, List<SubscriptionPackage>>{};
    }
  }

  Future<void> _persist(Map<String, List<SubscriptionPackage>> byBranch) async {
    try {
      final prefs = ref.read(sharedPrefsProvider);
      final flat = byBranch.values
          .expand((list) => list)
          .map((p) => p.toFirestoreMap())
          .toList();
      await prefs.setString(_prefsKey, jsonEncode(flat));
    } catch (e) {
      debugPrint('Failed to persist cached subscription packages: $e');
    }
  }

  void _subscribeToFirestore() {
    _sub?.cancel();
    _sub = FirebaseFirestore.instance
        .collection('subscription_packages')
        .snapshots()
        .listen(
          (snap) {
            final byBranch = <String, List<SubscriptionPackage>>{};
            for (final doc in snap.docs) {
              final data = Map<String, dynamic>.from(doc.data());
              data['id'] = doc.id;
              final pkg = SubscriptionPackage.fromJson(data);
              if (pkg.id.trim().isEmpty || pkg.branchId.trim().isEmpty) continue;
              byBranch.putIfAbsent(pkg.branchId, () => []).add(pkg);
            }
            SubscriptionPackageCatalog.setFirestorePackages(byBranch);
            unawaited(_persist(byBranch));
            state = state.copyWith(
              revision: state.revision + 1,
              isLoading: false,
              overridesByBranch: byBranch,
            );
          },
          onError: (Object e) {
            debugPrint('Error streaming subscription_packages: $e');
          },
        );
  }

  List<SubscriptionPackage> packagesForOwner(Branch branch) {
    return SubscriptionPackageCatalog.getAllPackagesForOwner(
      branch.id,
      branch.currency,
      branch.currencySymbol,
    );
  }

  Future<void> savePackage(SubscriptionPackage pkg) async {
    final cleanPkg = pkg.copyWith(id: pkg.id.trim(), name: pkg.name.trim());
    if (cleanPkg.id.isEmpty || cleanPkg.name.isEmpty) return;

    final nextMap = <String, List<SubscriptionPackage>>{
      for (final entry in state.overridesByBranch.entries)
        entry.key: List<SubscriptionPackage>.from(entry.value),
    };
    final branchList = nextMap.putIfAbsent(cleanPkg.branchId, () => []);
    final existingIdx = branchList.indexWhere((p) => p.id == cleanPkg.id);
    if (existingIdx >= 0) {
      branchList[existingIdx] = cleanPkg;
    } else {
      branchList.add(cleanPkg);
    }

    SubscriptionPackageCatalog.setFirestorePackages(nextMap);
    state = state.copyWith(
      revision: state.revision + 1,
      overridesByBranch: nextMap,
    );
    await _persist(nextMap);

    if (Firebase.apps.isNotEmpty) {
      final payload = cleanPkg.toFirestoreMap()
        ..['updatedAt'] = FieldValue.serverTimestamp();
      await FirebaseFirestore.instance
          .collection('subscription_packages')
          .doc(cleanPkg.id)
          .set(payload, SetOptions(merge: true));
    }
  }

  Future<void> resetOrDeletePackage(String packageId, String branchId) async {
    final cleanId = packageId.trim();
    if (cleanId.isEmpty) return;

    final nextMap = <String, List<SubscriptionPackage>>{
      for (final entry in state.overridesByBranch.entries)
        entry.key: List<SubscriptionPackage>.from(entry.value),
    };
    final branchList = nextMap[branchId];
    if (branchList != null) {
      branchList.removeWhere((p) => p.id == cleanId);
      if (branchList.isEmpty) {
        nextMap.remove(branchId);
      }
    }

    SubscriptionPackageCatalog.setFirestorePackages(nextMap);
    state = state.copyWith(
      revision: state.revision + 1,
      overridesByBranch: nextMap,
    );
    await _persist(nextMap);

    if (Firebase.apps.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('subscription_packages')
          .doc(cleanId)
          .delete();
    }
  }
}
