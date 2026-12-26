// P-2.18 – PlatformAnnouncementModel (tüm site yöneticilerine gönderilen platform duyuruları)
import 'package:cloud_firestore/cloud_firestore.dart';

class PlatformAnnouncementModel {
  final String id;
  final String title;
  final String body;
  final String createdBy;
  final String createdByName;
  final int recipientSiteCount;
  final List<String> targetSiteIds;
  final DateTime createdAt;

  const PlatformAnnouncementModel({
    required this.id,
    required this.title,
    required this.body,
    required this.createdBy,
    required this.createdByName,
    required this.recipientSiteCount,
    required this.targetSiteIds,
    required this.createdAt,
  });

  factory PlatformAnnouncementModel.fromMap(
    Map<String, dynamic> map,
    String id,
  ) {
    final rawSites = map['targetSiteIds'];
    return PlatformAnnouncementModel(
      id: id,
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      createdByName: map['createdByName'] as String? ?? '',
      recipientSiteCount: (map['recipientSiteCount'] as num?)?.toInt() ?? 0,
      targetSiteIds: rawSites is List
          ? rawSites.map((e) => e.toString()).toList()
          : const [],
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'recipientSiteCount': recipientSiteCount,
        'targetSiteIds': targetSiteIds,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}