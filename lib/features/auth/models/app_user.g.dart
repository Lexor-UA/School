// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_user.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AppUser _$AppUserFromJson(Map<String, dynamic> json) => _AppUser(
  id: json['id'] as String,
  name: json['name'] as String,
  role: $enumDecode(_$UserRoleEnumMap, json['role']),
  phone: json['phone'] as String?,
  loginId: json['loginId'] as String?,
  organizationId: json['organizationId'] as String? ?? 'cityswim',
  branchId: json['branchId'] as String? ?? 'kyiv',
  branchIds:
      (json['branchIds'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const ['kyiv'],
  avatarUrl:
      json['avatarUrl'] as String? ?? 'https://ui-avatars.com/api/?name=User',
);

Map<String, dynamic> _$AppUserToJson(_AppUser instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'role': _$UserRoleEnumMap[instance.role]!,
  'phone': instance.phone,
  'loginId': instance.loginId,
  'organizationId': instance.organizationId,
  'branchId': instance.branchId,
  'branchIds': instance.branchIds,
  'avatarUrl': instance.avatarUrl,
};

const _$UserRoleEnumMap = {
  UserRole.parent: 'parent',
  UserRole.coach: 'coach',
  UserRole.owner: 'owner',
  UserRole.admin: 'admin',
  UserRole.superAdmin: 'superAdmin',
};
