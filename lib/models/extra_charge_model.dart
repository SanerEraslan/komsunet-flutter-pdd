// Ek odeme / ariza odeme istemi modeli (extra_charges koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class ExtraChargeModel {
  static const List<String> categories = [
    'repair',
    'damage',
    'renovation',
    'other',
  ];

  final String id;
  final String siteId;
  final String title;
  final String? description;
  final String category; // repair, damage, renovation, other
  final double amount;
  final DateTime dueDate;
  final String targetApartmentId; // 'all' veya tek apartmentId
  final String? targetApartmentLabel;
  final String? maintenanceRequestId;
  final String? maintenanceRequestTitle;
  final String status; // open, cancelled
  final String createdBy;
  final DateTime createdAt;

  const ExtraChargeModel({
    required this.id,
    required this.siteId,
    required this.title,
    this.description,
    required this.category,
    required this.amount,
    required this.dueDate,
    required this.targetApartmentId,
    this.targetApartmentLabel,
    this.maintenanceRequestId,
    this.maintenanceRequestTitle,
    this.status = 'open',
    required this.createdBy,
    required this.createdAt,
  });

  bool get isOpen => status == 'open';
  bool get isCancelled => status == 'cancelled';
  bool get isSiteWide => targetApartmentId == 'all';

  bool targetsApartment(String? apartmentId) {
    if (isSiteWide) return true;
    final trimmed = apartmentId?.trim() ?? '';
    return trimmed.isNotEmpty && targetApartmentId == trimmed;
  }

  String get categoryDisplayName => categoryLabel(category);

  static String categoryLabel(String category) {
    switch (category) {
      case 'repair':
        return 'Arıza / Onarım';
      case 'damage':
        return 'Hasar Bedeli';
      case 'renovation':
        return 'Tadilat / Yenileme';
      default:
        return 'Diğer Ek Ödeme';
    }
  }

  factory ExtraChargeModel.fromMap(Map<String, dynamic> map, String id) {
    return ExtraChargeModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      category: map['category'] as String? ?? 'other',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      dueDate: (map['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      targetApartmentId: map['targetApartmentId'] as String? ?? 'all',
      targetApartmentLabel: map['targetApartmentLabel'] as String?,
      maintenanceRequestId: map['maintenanceRequestId'] as String?,
      maintenanceRequestTitle: map['maintenanceRequestTitle'] as String?,
      status: map['status'] as String? ?? 'open',
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'title': title,
        'description': description,
        'category': category,
        'amount': amount,
        'dueDate': Timestamp.fromDate(dueDate),
        'targetApartmentId': targetApartmentId,
        if (targetApartmentLabel != null)
          'targetApartmentLabel': targetApartmentLabel,
        if (maintenanceRequestId != null)
          'maintenanceRequestId': maintenanceRequestId,
        if (maintenanceRequestTitle != null)
          'maintenanceRequestTitle': maintenanceRequestTitle,
        'status': status,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
