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
  final String? photoUrl;
  final bool isApproved;
  final bool isActive;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.phone,
    required this.roleId,
    required this.siteId,
    this.apartmentId,
    this.photoUrl,
    required this.isApproved,
    required this.isActive,
    required this.createdAt,
  });

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    return UserModel(
      id: id,
      email: map['email'] as String? ?? '',
      fullName: map['fullName'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      roleId: map['roleId'] as String? ?? 'resident',
      siteId: map['siteId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String?,
      photoUrl: map['photoUrl'] as String?,
      isApproved: map['isApproved'] as bool? ?? false,
      isActive: map['isActive'] as bool? ?? true,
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
        'photoUrl': photoUrl,
        'isApproved': isApproved,
        'isActive': isActive,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  UserModel copyWith({
    String? roleId,
    String? siteId,
    bool? isApproved,
    bool? isActive,
    String? fullName,
    String? phone,
    String? apartmentId,
    bool clearApartment = false,
    String? photoUrl,
  }) {
    return UserModel(
      id: id,
      email: email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      roleId: roleId ?? this.roleId,
      siteId: siteId ?? this.siteId,
      apartmentId: clearApartment ? null : (apartmentId ?? this.apartmentId),
      photoUrl: photoUrl ?? this.photoUrl,
      isApproved: isApproved ?? this.isApproved,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
    );
  }
}
