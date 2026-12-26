// P-2.16 – AuditLogModel (değiştirilemez platform denetim günlüğü)
import 'package:cloud_firestore/cloud_firestore.dart';

class AuditLogModel {
  final String id;
  final String actorId;
  final String actorName;
  final String action;
  final String targetType; // 'site' | 'block' | 'user' | 'invite' | 'announcement'
  final String targetId;
  final String? siteId;
  final String summary;
  final DateTime createdAt;

  const AuditLogModel({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    required this.targetType,
    required this.targetId,
    this.siteId,
    required this.summary,
    required this.createdAt,
  });

  factory AuditLogModel.fromMap(Map<String, dynamic> map, String id) {
    return AuditLogModel(
      id: id,
      actorId: map['actorId'] as String? ?? '',
      actorName: map['actorName'] as String? ?? '',
      action: map['action'] as String? ?? '',
      targetType: map['targetType'] as String? ?? '',
      targetId: map['targetId'] as String? ?? '',
      siteId: map['siteId'] as String?,
      summary: map['summary'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'actorId': actorId,
        'actorName': actorName,
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'siteId': siteId,
        'summary': summary,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
