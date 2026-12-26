// P-2.14 – FacilityModel (facilities koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class FacilityModel {
  final String id;
  final String siteId;
  final String name;
  final String description;
  final String openTime;
  final String closeTime;
  final int maxCapacity;
  final bool isActive;
  final DateTime createdAt;

  const FacilityModel({
    required this.id,
    required this.siteId,
    required this.name,
    required this.description,
    required this.openTime,
    required this.closeTime,
    required this.maxCapacity,
    this.isActive = true,
    required this.createdAt,
  });

  factory FacilityModel.fromMap(Map<String, dynamic> map, String id) {
    return FacilityModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      openTime: map['openTime'] as String? ?? '08:00',
      closeTime: map['closeTime'] as String? ?? '22:00',
      maxCapacity: (map['maxCapacity'] as num?)?.toInt() ?? 10,
      isActive: map['isActive'] as bool? ?? true,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'name': name,
        'description': description,
        'openTime': openTime,
        'closeTime': closeTime,
        'maxCapacity': maxCapacity,
        'isActive': isActive,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}