// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'subscription.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Subscription {

 String get id; String get userId; int get totalClasses; int get remainingClasses; bool get isActive; String? get serviceName; DateTime? get expiryDate; String? get ownerName; String get organizationId; String get branchId; String get currency; String get currencySymbol; bool get pendingApproval; String? get paymentDocId; DateTime? get frozenUntil; DateTime? get freezeStartDate; String? get freezeReason;
/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SubscriptionCopyWith<Subscription> get copyWith => _$SubscriptionCopyWithImpl<Subscription>(this as Subscription, _$identity);

  /// Serializes this Subscription to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Subscription;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Subscription&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.totalClasses, _this.totalClasses) || other.totalClasses == _this.totalClasses)&&(identical(other.remainingClasses, _this.remainingClasses) || other.remainingClasses == _this.remainingClasses)&&(identical(other.isActive, _this.isActive) || other.isActive == _this.isActive)&&(identical(other.serviceName, _this.serviceName) || other.serviceName == _this.serviceName)&&(identical(other.expiryDate, _this.expiryDate) || other.expiryDate == _this.expiryDate)&&(identical(other.ownerName, _this.ownerName) || other.ownerName == _this.ownerName)&&(identical(other.organizationId, _this.organizationId) || other.organizationId == _this.organizationId)&&(identical(other.branchId, _this.branchId) || other.branchId == _this.branchId)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.currencySymbol, _this.currencySymbol) || other.currencySymbol == _this.currencySymbol)&&(identical(other.pendingApproval, _this.pendingApproval) || other.pendingApproval == _this.pendingApproval)&&(identical(other.paymentDocId, _this.paymentDocId) || other.paymentDocId == _this.paymentDocId)&&(identical(other.frozenUntil, _this.frozenUntil) || other.frozenUntil == _this.frozenUntil)&&(identical(other.freezeStartDate, _this.freezeStartDate) || other.freezeStartDate == _this.freezeStartDate)&&(identical(other.freezeReason, _this.freezeReason) || other.freezeReason == _this.freezeReason));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Subscription;
  return Object.hash(runtimeType,_this.id,_this.userId,_this.totalClasses,_this.remainingClasses,_this.isActive,_this.serviceName,_this.expiryDate,_this.ownerName,_this.organizationId,_this.branchId,_this.currency,_this.currencySymbol,_this.pendingApproval,_this.paymentDocId,_this.frozenUntil,_this.freezeStartDate,_this.freezeReason);
}

@override
String toString() {
  final _this = this as Subscription;
  return 'Subscription(id: ${_this.id}, userId: ${_this.userId}, totalClasses: ${_this.totalClasses}, remainingClasses: ${_this.remainingClasses}, isActive: ${_this.isActive}, serviceName: ${_this.serviceName}, expiryDate: ${_this.expiryDate}, ownerName: ${_this.ownerName}, organizationId: ${_this.organizationId}, branchId: ${_this.branchId}, currency: ${_this.currency}, currencySymbol: ${_this.currencySymbol}, pendingApproval: ${_this.pendingApproval}, paymentDocId: ${_this.paymentDocId}, frozenUntil: ${_this.frozenUntil}, freezeStartDate: ${_this.freezeStartDate}, freezeReason: ${_this.freezeReason})';
}


}

/// @nodoc
abstract mixin class $SubscriptionCopyWith<$Res>  {
  factory $SubscriptionCopyWith(Subscription value, $Res Function(Subscription) _then) = _$SubscriptionCopyWithImpl;
@useResult
$Res call({
 String id, String userId, int totalClasses, int remainingClasses, bool isActive, String? serviceName, DateTime? expiryDate, String? ownerName, String organizationId, String branchId, String currency, String currencySymbol, bool pendingApproval, String? paymentDocId, DateTime? frozenUntil, DateTime? freezeStartDate, String? freezeReason
});




}
/// @nodoc
class _$SubscriptionCopyWithImpl<$Res>
    implements $SubscriptionCopyWith<$Res> {
  _$SubscriptionCopyWithImpl(this._self, this._then);

  final Subscription _self;
  final $Res Function(Subscription) _then;

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? userId = null,Object? totalClasses = null,Object? remainingClasses = null,Object? isActive = null,Object? serviceName = freezed,Object? expiryDate = freezed,Object? ownerName = freezed,Object? organizationId = null,Object? branchId = null,Object? currency = null,Object? currencySymbol = null,Object? pendingApproval = null,Object? paymentDocId = freezed,Object? frozenUntil = freezed,Object? freezeStartDate = freezed,Object? freezeReason = freezed,}) {
  return _then(Subscription(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,totalClasses: null == totalClasses ? _self.totalClasses : totalClasses // ignore: cast_nullable_to_non_nullable
as int,remainingClasses: null == remainingClasses ? _self.remainingClasses : remainingClasses // ignore: cast_nullable_to_non_nullable
as int,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,serviceName: freezed == serviceName ? _self.serviceName : serviceName // ignore: cast_nullable_to_non_nullable
as String?,expiryDate: freezed == expiryDate ? _self.expiryDate : expiryDate // ignore: cast_nullable_to_non_nullable
as DateTime?,ownerName: freezed == ownerName ? _self.ownerName : ownerName // ignore: cast_nullable_to_non_nullable
as String?,organizationId: null == organizationId ? _self.organizationId : organizationId // ignore: cast_nullable_to_non_nullable
as String,branchId: null == branchId ? _self.branchId : branchId // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,currencySymbol: null == currencySymbol ? _self.currencySymbol : currencySymbol // ignore: cast_nullable_to_non_nullable
as String,pendingApproval: null == pendingApproval ? _self.pendingApproval : pendingApproval // ignore: cast_nullable_to_non_nullable
as bool,paymentDocId: freezed == paymentDocId ? _self.paymentDocId : paymentDocId // ignore: cast_nullable_to_non_nullable
as String?,frozenUntil: freezed == frozenUntil ? _self.frozenUntil : frozenUntil // ignore: cast_nullable_to_non_nullable
as DateTime?,freezeStartDate: freezed == freezeStartDate ? _self.freezeStartDate : freezeStartDate // ignore: cast_nullable_to_non_nullable
as DateTime?,freezeReason: freezed == freezeReason ? _self.freezeReason : freezeReason // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [Subscription].
extension SubscriptionPatterns on Subscription {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Subscription value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Subscription value)  $default,){
final _that = this;
switch (_that) {
case _Subscription():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Subscription value)?  $default,){
final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String userId,  int totalClasses,  int remainingClasses,  bool isActive,  String? serviceName,  DateTime? expiryDate,  String? ownerName,  String organizationId,  String branchId,  String currency,  String currencySymbol,  bool pendingApproval,  String? paymentDocId,  DateTime? frozenUntil,  DateTime? freezeStartDate,  String? freezeReason)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that.id,_that.userId,_that.totalClasses,_that.remainingClasses,_that.isActive,_that.serviceName,_that.expiryDate,_that.ownerName,_that.organizationId,_that.branchId,_that.currency,_that.currencySymbol,_that.pendingApproval,_that.paymentDocId,_that.frozenUntil,_that.freezeStartDate,_that.freezeReason);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String userId,  int totalClasses,  int remainingClasses,  bool isActive,  String? serviceName,  DateTime? expiryDate,  String? ownerName,  String organizationId,  String branchId,  String currency,  String currencySymbol,  bool pendingApproval,  String? paymentDocId,  DateTime? frozenUntil,  DateTime? freezeStartDate,  String? freezeReason)  $default,) {final _that = this;
switch (_that) {
case _Subscription():
return $default(_that.id,_that.userId,_that.totalClasses,_that.remainingClasses,_that.isActive,_that.serviceName,_that.expiryDate,_that.ownerName,_that.organizationId,_that.branchId,_that.currency,_that.currencySymbol,_that.pendingApproval,_that.paymentDocId,_that.frozenUntil,_that.freezeStartDate,_that.freezeReason);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String userId,  int totalClasses,  int remainingClasses,  bool isActive,  String? serviceName,  DateTime? expiryDate,  String? ownerName,  String organizationId,  String branchId,  String currency,  String currencySymbol,  bool pendingApproval,  String? paymentDocId,  DateTime? frozenUntil,  DateTime? freezeStartDate,  String? freezeReason)?  $default,) {final _that = this;
switch (_that) {
case _Subscription() when $default != null:
return $default(_that.id,_that.userId,_that.totalClasses,_that.remainingClasses,_that.isActive,_that.serviceName,_that.expiryDate,_that.ownerName,_that.organizationId,_that.branchId,_that.currency,_that.currencySymbol,_that.pendingApproval,_that.paymentDocId,_that.frozenUntil,_that.freezeStartDate,_that.freezeReason);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Subscription implements Subscription {
  const _Subscription({required this.id, required this.userId, required this.totalClasses, required this.remainingClasses, required this.isActive, this.serviceName, this.expiryDate, this.ownerName, this.organizationId = 'cityswim', this.branchId = 'kyiv', this.currency = 'UAH', this.currencySymbol = '₴', this.pendingApproval = false, this.paymentDocId, this.frozenUntil, this.freezeStartDate, this.freezeReason});
  factory _Subscription.fromJson(Map<String, dynamic> json) => _$SubscriptionFromJson(json);

@override final  String id;
@override final  String userId;
@override final  int totalClasses;
@override final  int remainingClasses;
@override final  bool isActive;
@override final  String? serviceName;
@override final  DateTime? expiryDate;
@override final  String? ownerName;
@override@JsonKey() final  String organizationId;
@override@JsonKey() final  String branchId;
@override@JsonKey() final  String currency;
@override@JsonKey() final  String currencySymbol;
@override@JsonKey() final  bool pendingApproval;
@override final  String? paymentDocId;
@override final  DateTime? frozenUntil;
@override final  DateTime? freezeStartDate;
@override final  String? freezeReason;

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SubscriptionCopyWith<_Subscription> get copyWith => __$SubscriptionCopyWithImpl<_Subscription>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SubscriptionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Subscription&&(identical(other.id, id) || other.id == id)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.totalClasses, totalClasses) || other.totalClasses == totalClasses)&&(identical(other.remainingClasses, remainingClasses) || other.remainingClasses == remainingClasses)&&(identical(other.isActive, isActive) || other.isActive == isActive)&&(identical(other.serviceName, serviceName) || other.serviceName == serviceName)&&(identical(other.expiryDate, expiryDate) || other.expiryDate == expiryDate)&&(identical(other.ownerName, ownerName) || other.ownerName == ownerName)&&(identical(other.organizationId, organizationId) || other.organizationId == organizationId)&&(identical(other.branchId, branchId) || other.branchId == branchId)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.currencySymbol, currencySymbol) || other.currencySymbol == currencySymbol)&&(identical(other.pendingApproval, pendingApproval) || other.pendingApproval == pendingApproval)&&(identical(other.paymentDocId, paymentDocId) || other.paymentDocId == paymentDocId)&&(identical(other.frozenUntil, frozenUntil) || other.frozenUntil == frozenUntil)&&(identical(other.freezeStartDate, freezeStartDate) || other.freezeStartDate == freezeStartDate)&&(identical(other.freezeReason, freezeReason) || other.freezeReason == freezeReason));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,userId,totalClasses,remainingClasses,isActive,serviceName,expiryDate,ownerName,organizationId,branchId,currency,currencySymbol,pendingApproval,paymentDocId,frozenUntil,freezeStartDate,freezeReason);
}

@override
String toString() {
    return 'Subscription(id: $id, userId: $userId, totalClasses: $totalClasses, remainingClasses: $remainingClasses, isActive: $isActive, serviceName: $serviceName, expiryDate: $expiryDate, ownerName: $ownerName, organizationId: $organizationId, branchId: $branchId, currency: $currency, currencySymbol: $currencySymbol, pendingApproval: $pendingApproval, paymentDocId: $paymentDocId, frozenUntil: $frozenUntil, freezeStartDate: $freezeStartDate, freezeReason: $freezeReason)';
}


}

/// @nodoc
abstract mixin class _$SubscriptionCopyWith<$Res> implements $SubscriptionCopyWith<$Res> {
  factory _$SubscriptionCopyWith(_Subscription value, $Res Function(_Subscription) _then) = __$SubscriptionCopyWithImpl;
@override @useResult
$Res call({
 String id, String userId, int totalClasses, int remainingClasses, bool isActive, String? serviceName, DateTime? expiryDate, String? ownerName, String organizationId, String branchId, String currency, String currencySymbol, bool pendingApproval, String? paymentDocId, DateTime? frozenUntil, DateTime? freezeStartDate, String? freezeReason
});




}
/// @nodoc
class __$SubscriptionCopyWithImpl<$Res>
    implements _$SubscriptionCopyWith<$Res> {
  __$SubscriptionCopyWithImpl(this._self, this._then);

  final _Subscription _self;
  final $Res Function(_Subscription) _then;

/// Create a copy of Subscription
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? userId = null,Object? totalClasses = null,Object? remainingClasses = null,Object? isActive = null,Object? serviceName = freezed,Object? expiryDate = freezed,Object? ownerName = freezed,Object? organizationId = null,Object? branchId = null,Object? currency = null,Object? currencySymbol = null,Object? pendingApproval = null,Object? paymentDocId = freezed,Object? frozenUntil = freezed,Object? freezeStartDate = freezed,Object? freezeReason = freezed,}) {
  return _then(_Subscription(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,totalClasses: null == totalClasses ? _self.totalClasses : totalClasses // ignore: cast_nullable_to_non_nullable
as int,remainingClasses: null == remainingClasses ? _self.remainingClasses : remainingClasses // ignore: cast_nullable_to_non_nullable
as int,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,serviceName: freezed == serviceName ? _self.serviceName : serviceName // ignore: cast_nullable_to_non_nullable
as String?,expiryDate: freezed == expiryDate ? _self.expiryDate : expiryDate // ignore: cast_nullable_to_non_nullable
as DateTime?,ownerName: freezed == ownerName ? _self.ownerName : ownerName // ignore: cast_nullable_to_non_nullable
as String?,organizationId: null == organizationId ? _self.organizationId : organizationId // ignore: cast_nullable_to_non_nullable
as String,branchId: null == branchId ? _self.branchId : branchId // ignore: cast_nullable_to_non_nullable
as String,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,currencySymbol: null == currencySymbol ? _self.currencySymbol : currencySymbol // ignore: cast_nullable_to_non_nullable
as String,pendingApproval: null == pendingApproval ? _self.pendingApproval : pendingApproval // ignore: cast_nullable_to_non_nullable
as bool,paymentDocId: freezed == paymentDocId ? _self.paymentDocId : paymentDocId // ignore: cast_nullable_to_non_nullable
as String?,frozenUntil: freezed == frozenUntil ? _self.frozenUntil : frozenUntil // ignore: cast_nullable_to_non_nullable
as DateTime?,freezeStartDate: freezed == freezeStartDate ? _self.freezeStartDate : freezeStartDate // ignore: cast_nullable_to_non_nullable
as DateTime?,freezeReason: freezed == freezeReason ? _self.freezeReason : freezeReason // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
