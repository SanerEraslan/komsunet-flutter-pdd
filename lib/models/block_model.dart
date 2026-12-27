// P-2.3 – BlockModel (blocks koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class BlockModel {
  final String id;
  final String siteId;
  final String name;
  final int floorCount;
  final int apartmentCount;
  final DateTime createdAt;

  const BlockModel({
    required this.id,
    required this.siteId,
    required this.name,
    required this.floorCount,
    this.apartmentCount = 0,
    required this.createdAt,
  });

  factory BlockModel.fromMap(Map<String, dynamic> map, String id) {
    return BlockModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      floorCount: (map['floorCount'] as num?)?.toInt() ?? 1,
      apartmentCount: (map['apartmentCount'] as num?)?.toInt() ?? 0,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'name': name,
        'floorCount': floorCount,
        'apartmentCount': apartmentCount,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  BlockModel copyWith({
    String? name,
    int? floorCount,
    int? apartmentCount,
  }) {
    return BlockModel(
      id: id,
      siteId: siteId,
      name: name ?? this.name,
      floorCount: floorCount ?? this.floorCount,
      apartmentCount: apartmentCount ?? this.apartmentCount,
      createdAt: createdAt,
    );
  }
}
