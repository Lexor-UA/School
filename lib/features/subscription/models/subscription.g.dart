// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Subscription _$SubscriptionFromJson(Map<String, dynamic> json) =>
    _Subscription(
      id: json['id'] as String,
      userId: json['userId'] as String,
      totalClasses: (json['totalClasses'] as num).toInt(),
      remainingClasses: (json['remainingClasses'] as num).toInt(),
      isActive: json['isActive'] as bool,
      serviceName: json['serviceName'] as String?,
      expiryDate: json['expiryDate'] == null
          ? null
          : DateTime.parse(json['expiryDate'] as String),
      ownerName: json['ownerName'] as String?,
      organizationId: json['organizationId'] as String? ?? 'cityswim',
      branchId: json['branchId'] as String? ?? 'kyiv',
      currency: json['currency'] as String? ?? 'UAH',
      currencySymbol: json['currencySymbol'] as String? ?? '₴',
      pendingApproval: json['pendingApproval'] as bool? ?? false,
      paymentDocId: json['paymentDocId'] as String?,
      frozenUntil: json['frozenUntil'] == null
          ? null
          : DateTime.parse(json['frozenUntil'] as String),
      freezeStartDate: json['freezeStartDate'] == null
          ? null
          : DateTime.parse(json['freezeStartDate'] as String),
      freezeReason: json['freezeReason'] as String?,
    );

Map<String, dynamic> _$SubscriptionToJson(_Subscription instance) =>
    <String, dynamic>{
      'id': instance.id,
      'userId': instance.userId,
      'totalClasses': instance.totalClasses,
      'remainingClasses': instance.remainingClasses,
      'isActive': instance.isActive,
      'serviceName': instance.serviceName,
      'expiryDate': instance.expiryDate?.toIso8601String(),
      'ownerName': instance.ownerName,
      'organizationId': instance.organizationId,
      'branchId': instance.branchId,
      'currency': instance.currency,
      'currencySymbol': instance.currencySymbol,
      'pendingApproval': instance.pendingApproval,
      'paymentDocId': instance.paymentDocId,
      'frozenUntil': instance.frozenUntil?.toIso8601String(),
      'freezeStartDate': instance.freezeStartDate?.toIso8601String(),
      'freezeReason': instance.freezeReason,
    };
