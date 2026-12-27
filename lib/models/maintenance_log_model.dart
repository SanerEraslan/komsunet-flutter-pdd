// P-2.10 – MaintenanceLogModel (maintenance_logs koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class MaintenanceLogModel {
  final String id;
  final String siteId;
  final String requestId;
  final String actorId;
  final String previousStatus;
  final String newStatus;
  final String note;
  final DateTime createdAt;

  const MaintenanceLogModel({
    required this.id,
    this.siteId = '',
    required this.requestId,
    required this.actorId,
    required this.previousStatus,
    required this.newStatus,
    required this.note,
    required this.createdAt,
  });

  factory MaintenanceLogModel.fromMap(Map<String, dynamic> map, String id) {
    return MaintenanceLogModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      requestId: map['requestId'] as String? ?? '',
      actorId: map['actorId'] as String? ?? '',
      previousStatus: map['previousStatus'] as String? ?? '',
      newStatus: map['newStatus'] as String? ?? '',
      note: map['note'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'requestId': requestId,
        'actorId': actorId,
        'previousStatus': previousStatus,
        'newStatus': newStatus,
        'note': note,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
