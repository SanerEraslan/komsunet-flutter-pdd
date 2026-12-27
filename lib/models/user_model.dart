// P-2.5 – UserModel (users koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String phone;
  final String roleId;
  final String siteId;
  final String? apartmentId;
  final String? requestedBlockId;
  final String? requestedBlockName;
  final String? requestedDoorNumber;
  final String? photoUrl;
  final bool isApproved;
  final bool isActive;
  final bool everStaffOrGuard;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.phone,
    required this.roleId,
    required this.siteId,
    this.apartmentId,
    this.requestedBlockId,
    this.requestedBlockName,
    this.requestedDoorNumber,
    this.photoUrl,
    required this.isApproved,
    required this.isActive,
    this.everStaffOrGuard = false,
    required this.createdAt,
  });

  bool get isLockedOutOfAdmin =>
      everStaffOrGuard || roleId == 'staff' || roleId == 'guard';

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    final roleId = map['roleId'] as String? ?? 'resident';
    final everStaffOrGuard = (map['everStaffOrGuard'] as bool? ?? false) ||
        roleId == 'staff' ||
        roleId == 'guard';
    return UserModel(
      id: id,
      email: map['email'] as String? ?? '',
      fullName: map['fullName'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      roleId: roleId,
      siteId: map['siteId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String?,
      requestedBlockId: map['requestedBlockId'] as String?,
      requestedBlockName: map['requestedBlockName'] as String?,
      requestedDoorNumber: map['requestedDoorNumber'] as String?,
      photoUrl: map['photoUrl'] as String?,
      isApproved: map['isApproved'] as bool? ?? false,
      isActive: map['isActive'] as bool? ?? false,
      everStaffOrGuard: everStaffOrGuard,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'email': email,
        'fullName': fullName,
        'phone': phone,
        'roleId': roleId,
        'siteId': siteId,
        'apartmentId': apartmentId,
        'requestedBlockId': requestedBlockId,
        'requestedBlockName': requestedBlockName,
        'requestedDoorNumber': requestedDoorNumber,
        'photoUrl': photoUrl,
        'isApproved': isApproved,
        'isActive': isActive,
        'everStaffOrGuard':
            everStaffOrGuard || roleId == 'staff' || roleId == 'guard',
        'createdAt': Timestamp.fromDate(createdAt),
      };

  UserModel copyWith({
    String? roleId,
    String? siteId,
    bool? isApproved,
    bool? isActive,
    bool? everStaffOrGuard,
    String? fullName,
    String? phone,
    String? apartmentId,
    bool clearApartment = false,
    String? requestedBlockId,
    String? requestedBlockName,
    String? requestedDoorNumber,
    bool clearRequestedApartment = false,
    String? photoUrl,
  }) {
    final nextRoleId = roleId ?? this.roleId;
    final nextEverStaffOrGuard = this.everStaffOrGuard ||
        everStaffOrGuard == true ||
        this.roleId == 'staff' ||
        this.roleId == 'guard' ||
        nextRoleId == 'staff' ||
        nextRoleId == 'guard';
    return UserModel(
      id: id,
      email: email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      roleId: nextRoleId,
      siteId: siteId ?? this.siteId,
      apartmentId: clearApartment ? null : (apartmentId ?? this.apartmentId),
      requestedBlockId: clearRequestedApartment
          ? null
          : (requestedBlockId ?? this.requestedBlockId),
      requestedBlockName: clearRequestedApartment
          ? null
          : (requestedBlockName ?? this.requestedBlockName),
      requestedDoorNumber: clearRequestedApartment
          ? null
          : (requestedDoorNumber ?? this.requestedDoorNumber),
      photoUrl: photoUrl ?? this.photoUrl,
      isApproved: isApproved ?? this.isApproved,
      isActive: isActive ?? this.isActive,
      everStaffOrGuard: nextEverStaffOrGuard,
      createdAt: createdAt,
    );
  }
}