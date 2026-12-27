// P-2.13 – PollVoteModel (poll_votes koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class PollVoteModel {
  final String id;
  final String pollId;
  final String siteId;
  final String userId;
  final String apartmentId;
  final String optionId;
  final DateTime votedAt;
  final bool counted;

  const PollVoteModel({
    required this.id,
    required this.pollId,
    required this.siteId,
    required this.userId,
    required this.apartmentId,
    required this.optionId,
    required this.votedAt,
    this.counted = false,
  });

  factory PollVoteModel.fromMap(Map<String, dynamic> map, String id) {
    return PollVoteModel(
      id: id,
      pollId: map['pollId'] as String? ?? '',
      siteId: map['siteId'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String? ?? '',
      optionId: map['optionId'] as String? ?? '',
      votedAt: (map['votedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      counted: map['counted'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'pollId': pollId,
        'siteId': siteId,
        'userId': userId,
        'apartmentId': apartmentId,
        'optionId': optionId,
        'votedAt': Timestamp.fromDate(votedAt),
        'counted': counted,
      };
}