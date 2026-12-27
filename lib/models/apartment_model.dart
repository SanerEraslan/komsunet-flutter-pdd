// P-2.4 – ApartmentModel (apartments koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class ApartmentModel {
  final String id;
  final String siteId;
  final String blockId;
  final String doorNumber;
  final int floor;
  final String? ownerId;
  final String? tenantId;
  final List<String> licensePlates;
  final DateTime createdAt;

  const ApartmentModel({
    required this.id,
    required this.siteId,
    required this.blockId,
    required this.doorNumber,
    required this.floor,
    this.ownerId,
    this.tenantId,
    this.licensePlates = const [],
    required this.createdAt,
  });

  factory ApartmentModel.fromMap(Map<String, dynamic> map, String id) {
    return ApartmentModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      blockId: map['blockId'] as String? ?? '',
      doorNumber: map['doorNumber'] as String? ?? '',
      floor: (map['floor'] as num?)?.toInt() ?? 0,
      ownerId: map['ownerId'] as String?,
      tenantId: map['tenantId'] as String?,
      licensePlates: (map['licensePlates'] as List? ?? const [])
          .whereType<String>()
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'blockId': blockId,
        'doorNumber': doorNumber,
        'floor': floor,
        'ownerId': ownerId,
        'tenantId': tenantId,
        'licensePlates': licensePlates,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
