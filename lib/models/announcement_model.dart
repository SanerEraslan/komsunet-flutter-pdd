// P-2.11 – AnnouncementModel (announcements koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class AnnouncementModel {
  final String id;
  final String siteId;
  final String title;
  final String content;
  final String category;
  final bool isPinned;
  final String createdBy;
  final DateTime createdAt;

  const AnnouncementModel({
    required this.id,
    required this.siteId,
    required this.title,
    required this.content,
    required this.category,
    this.isPinned = false,
    required this.createdBy,
    required this.createdAt,
  });

  factory AnnouncementModel.fromMap(Map<String, dynamic> map, String id) {
    return AnnouncementModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      content: map['content'] as String? ?? '',
      category: map['category'] as String? ?? 'Genel',
      isPinned: map['isPinned'] as bool? ?? false,
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'title': title,
        'content': content,
        'category': category,
        'isPinned': isPinned,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
