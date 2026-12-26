// P-2.15 – ReservationModel (reservations koleksiyonu – kişi sayısı ve onay desteği)
import 'package:cloud_firestore/cloud_firestore.dart';

class ReservationModel {
  final String id;
  final String siteId;
  final String facilityId;
  final String userId;
  final String apartmentId;
  final DateTime startTime;
  final DateTime endTime;
  final int guestCount;
  final String status; // pending, confirmed, rejected, cancelled
  final String? reviewedBy;
  final String? adminNote;
  final DateTime? reviewedAt;
  final DateTime createdAt;

  const ReservationModel({
    required this.id,
    required this.siteId,
    required this.facilityId,
    required this.userId,
    required this.apartmentId,
    required this.startTime,
    required this.endTime,
    this.guestCount = 1,
    required this.status,
    this.reviewedBy,
    this.adminNote,
    this.reviewedAt,
    required this.createdAt,
  });

  factory ReservationModel.fromMap(Map<String, dynamic> map, String id) {
    return ReservationModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      facilityId: map['facilityId'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String? ?? '',
      startTime: (map['startTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      endTime: (map['endTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      guestCount: (map['guestCount'] as num?)?.toInt() ?? 1,
      status: map['status'] as String? ?? 'pending',
      reviewedBy: map['reviewedBy'] as String?,
      adminNote: map['adminNote'] as String?,
      reviewedAt: (map['reviewedAt'] as Timestamp?)?.toDate(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'facilityId': facilityId,
        'userId': userId,
        'apartmentId': apartmentId,
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(endTime),
        'guestCount': guestCount,
        'status': status,
        if (reviewedBy != null) 'reviewedBy': reviewedBy,
        if (adminNote != null) 'adminNote': adminNote,
        if (reviewedAt != null) 'reviewedAt': Timestamp.fromDate(reviewedAt!),
        'createdAt': Timestamp.fromDate(createdAt),
      };
}