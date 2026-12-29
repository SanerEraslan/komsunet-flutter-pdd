// P-2.7 – PaymentModel (payments koleksiyonu – yeniden ödeme bildirimi desteği)
import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentModel {
  final String id;
  final String siteId;
  final String duesId;
  final String apartmentId;
  final String userId;
  final double amount;
  final String? receiptUrl;
  final String status; // pending, approved, rejected
  final String? adminNote;
  final String? reviewedBy;
  final DateTime paidAt;
  final DateTime? reviewedAt;
  final String? previousPaymentId;
  final String chargeType; // dues, extra
  final String? extraChargeId;

  const PaymentModel({
    required this.id,
    required this.siteId,
    required this.duesId,
    required this.apartmentId,
    required this.userId,
    required this.amount,
    this.receiptUrl,
    required this.status,
    this.adminNote,
    this.reviewedBy,
    required this.paidAt,
    this.reviewedAt,
    this.previousPaymentId,
    this.chargeType = 'dues',
    this.extraChargeId,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
  bool get canResubmit => isRejected;
  bool get isExtraCharge => chargeType == 'extra';

  factory PaymentModel.fromMap(Map<String, dynamic> map, String id) {
    return PaymentModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      duesId: map['duesId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      receiptUrl: map['receiptUrl'] as String?,
      status: map['status'] as String? ?? 'pending',
      adminNote: map['adminNote'] as String?,
      reviewedBy: map['reviewedBy'] as String?,
      paidAt: (map['paidAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      reviewedAt: (map['reviewedAt'] as Timestamp?)?.toDate(),
      previousPaymentId: map['previousPaymentId'] as String?,
      chargeType: map['chargeType'] as String? ?? 'dues',
      extraChargeId: map['extraChargeId'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'duesId': duesId,
        'apartmentId': apartmentId,
        'userId': userId,
        'amount': amount,
        'receiptUrl': receiptUrl,
        'status': status,
        'adminNote': adminNote,
        'reviewedBy': reviewedBy,
        'paidAt': Timestamp.fromDate(paidAt),
        'reviewedAt':
            reviewedAt != null ? Timestamp.fromDate(reviewedAt!) : null,
        if (previousPaymentId != null) 'previousPaymentId': previousPaymentId,
        'chargeType': chargeType,
        if (extraChargeId != null) 'extraChargeId': extraChargeId,
      };
}