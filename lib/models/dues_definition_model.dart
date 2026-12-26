// P-2.6 – DuesDefinitionModel (dues_definitions koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class DuesDefinitionModel {
  final String id;
  final String siteId;
  final String title;
  final String? description;
  final double amount;
  final int periodMonth;
  final int periodYear;
  final DateTime dueDate;
  final String createdBy;
  final DateTime createdAt;

  const DuesDefinitionModel({
    required this.id,
    required this.siteId,
    required this.title,
    this.description,
    required this.amount,
    required this.periodMonth,
    required this.periodYear,
    required this.dueDate,
    required this.createdBy,
    required this.createdAt,
  });

  factory DuesDefinitionModel.fromMap(Map<String, dynamic> map, String id) {
    return DuesDefinitionModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      periodMonth: (map['periodMonth'] as num?)?.toInt() ?? 1,
      periodYear: (map['periodYear'] as num?)?.toInt() ?? 2026,
      dueDate: (map['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'title': title,
        'description': description,
        'amount': amount,
        'periodMonth': periodMonth,
        'periodYear': periodYear,
        'dueDate': Timestamp.fromDate(dueDate),
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
