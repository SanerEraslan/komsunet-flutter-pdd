// P-2.16 – NotificationModel (notifications koleksiyonu – kişisel ve rol bazlı canlı bildirim)
import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  final String id;
  final String siteId;
  final String userId;
  final String title;
  final String body;
  final bool isRead;
  final String? targetRole; // null: kişisel | 'admin', 'resident', 'staff', 'guard', 'all'
  final List<String> readBy;
  final String? type; // payment, reservation, dues, announcement, poll, user, maintenance, general
  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.siteId,
    required this.userId,
    required this.title,
    required this.body,
    this.isRead = false,
    this.targetRole,
    this.readBy = const [],
    this.type,
    required this.createdAt,
  });

  bool get isBroadcast => targetRole != null && targetRole!.isNotEmpty;

  bool isReadBy(String currentUserId) {
    if (isBroadcast) {
      return isRead || readBy.contains(currentUserId);
    }
    return isRead;
  }

  factory NotificationModel.fromMap(Map<String, dynamic> map, String id) {
    final rawReadBy = map['readBy'];
    final readByList = rawReadBy is List
        ? rawReadBy.whereType<String>().toList()
        : const <String>[];

    return NotificationModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      isRead: map['isRead'] as bool? ?? false,
      targetRole: map['targetRole'] as String?,
      readBy: readByList,
      type: map['type'] as String?,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'userId': userId,
        'title': title,
        'body': body,
        'isRead': isRead,
        if (targetRole != null && targetRole!.isNotEmpty)
          'targetRole': targetRole,
        if (readBy.isNotEmpty || isBroadcast) 'readBy': readBy,
        if (type != null && type!.isNotEmpty) 'type': type,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  NotificationModel copyWith({bool? isRead, List<String>? readBy}) {
    return NotificationModel(
      id: id,
      siteId: siteId,
      userId: userId,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      targetRole: targetRole,
      readBy: readBy ?? this.readBy,
      type: type,
      createdAt: createdAt,
    );
  }
}