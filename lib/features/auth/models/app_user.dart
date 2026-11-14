import 'dart:typed_data';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_user.freezed.dart';
part 'app_user.g.dart';

enum UserRole { parent, coach, owner, admin, superAdmin }

extension AppUserRoleX on AppUser {
  bool get isSuperAdmin => role == UserRole.superAdmin;
  bool get isOwnerOrSuperAdmin => role == UserRole.owner || role == UserRole.superAdmin;
}

@freezed
abstract class AppUser with _$AppUser {
  const factory AppUser({
    required String id,
    required String name,
    required UserRole role,
    String? phone,
    String? loginId,
    @Default('cityswim') String organizationId,
    @Default('kyiv') String branchId,
    @Default(['kyiv']) List<String> branchIds,
    @Default('https://ui-avatars.com/api/?name=User') String avatarUrl,
    @JsonKey(includeFromJson: false, includeToJson: false) Uint8List? avatarBytes,
  }) = _AppUser;

  factory AppUser.fromJson(Map<String, dynamic> json) => _$AppUserFromJson(json);
}
