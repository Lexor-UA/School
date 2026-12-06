// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'admin_dashboard_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(recentActions)
final recentActionsProvider = RecentActionsProvider._();

final class RecentActionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ActivityLog>>,
          List<ActivityLog>,
          Stream<List<ActivityLog>>
        >
    with
        $FutureModifier<List<ActivityLog>>,
        $StreamProvider<List<ActivityLog>> {
  RecentActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'recentActionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$recentActionsHash();

  @$internal
  @override
  $StreamProviderElement<List<ActivityLog>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ActivityLog>> create(Ref ref) {
    return recentActions(ref);
  }
}

String _$recentActionsHash() => r'80a43ab362d2e6e67dbf66f9c0676c8e09fc457d';

@ProviderFor(adminTasks)
final adminTasksProvider = AdminTasksProvider._();

final class AdminTasksProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AdminTask>>,
          List<AdminTask>,
          Stream<List<AdminTask>>
        >
    with $FutureModifier<List<AdminTask>>, $StreamProvider<List<AdminTask>> {
  AdminTasksProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'adminTasksProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$adminTasksHash();

  @$internal
  @override
  $StreamProviderElement<List<AdminTask>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<AdminTask>> create(Ref ref) {
    return adminTasks(ref);
  }
}

String _$adminTasksHash() => r'b5cc60a82d60c93f83193d8c59c5dbc0d380603e';

@ProviderFor(unpaidSubscriptionsCount)
final unpaidSubscriptionsCountProvider = UnpaidSubscriptionsCountProvider._();

final class UnpaidSubscriptionsCountProvider
    extends $FunctionalProvider<AsyncValue<int>, int, Stream<int>>
    with $FutureModifier<int>, $StreamProvider<int> {
  UnpaidSubscriptionsCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unpaidSubscriptionsCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unpaidSubscriptionsCountHash();

  @$internal
  @override
  $StreamProviderElement<int> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<int> create(Ref ref) {
    return unpaidSubscriptionsCount(ref);
  }
}

String _$unpaidSubscriptionsCountHash() =>
    r'762c07d06572900686db1ae86c5e2eb1e9076c1a';

@ProviderFor(allSubscriptions)
final allSubscriptionsProvider = AllSubscriptionsProvider._();

final class AllSubscriptionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Subscription>>,
          List<Subscription>,
          Stream<List<Subscription>>
        >
    with
        $FutureModifier<List<Subscription>>,
        $StreamProvider<List<Subscription>> {
  AllSubscriptionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'allSubscriptionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$allSubscriptionsHash();

  @$internal
  @override
  $StreamProviderElement<List<Subscription>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Subscription>> create(Ref ref) {
    return allSubscriptions(ref);
  }
}

String _$allSubscriptionsHash() => r'3862d3033942072eb043b6ffc42f8b01be57f4cd';

@ProviderFor(coaches)
final coachesProvider = CoachesProvider._();

final class CoachesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AppUser>>,
          List<AppUser>,
          Stream<List<AppUser>>
        >
    with $FutureModifier<List<AppUser>>, $StreamProvider<List<AppUser>> {
  CoachesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'coachesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$coachesHash();

  @$internal
  @override
  $StreamProviderElement<List<AppUser>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<AppUser>> create(Ref ref) {
    return coaches(ref);
  }
}

String _$coachesHash() => r'e7459fc44f805999e65ce9c0923cca626aea885c';

@ProviderFor(adminDashboard)
final adminDashboardProvider = AdminDashboardProvider._();

final class AdminDashboardProvider
    extends
        $FunctionalProvider<
          AdminDashboardState,
          AdminDashboardState,
          AdminDashboardState
        >
    with $Provider<AdminDashboardState> {
  AdminDashboardProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'adminDashboardProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$adminDashboardHash();

  @$internal
  @override
  $ProviderElement<AdminDashboardState> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AdminDashboardState create(Ref ref) {
    return adminDashboard(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AdminDashboardState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AdminDashboardState>(value),
    );
  }
}

String _$adminDashboardHash() => r'ca3e225cbb4a4047c4f966c876071f0a2de01972';
