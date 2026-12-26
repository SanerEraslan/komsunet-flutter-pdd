// P-2.12 - PollModel (polls koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class PollModel {
  final String id;
  final String siteId;
  final String question;
  final List options;
  final DateTime expiresAt;
  final bool isActive;
  final String createdBy;
  final DateTime createdAt;

  const PollModel({
    required this.id,
    required this.siteId,
    required this.question,
    required this.options,
    required this.expiresAt,
    this.isActive = true,
    required this.createdBy,
    required this.createdAt,
  });

  factory PollModel.fromMap(Map<String, dynamic> map, String id) {
    final rawOptions = map['options'] as List? ?? const [];
    return PollModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      question: map['question'] as String? ?? '',
      options: rawOptions.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      expiresAt: (map['expiresAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isActive: map['isActive'] as bool? ?? true,
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'question': question,
        'options': options,
        'expiresAt': Timestamp.fromDate(expiresAt),
        'isActive': isActive,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
