// P-2.8 – ExpenseModel (expenses koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class ExpenseModel {
  final String id;
  final String siteId;
  final String title;
  final String category;
  final double amount;
  final DateTime expenseDate;
  final String? description;
  final String createdBy;
  final DateTime createdAt;

  const ExpenseModel({
    required this.id,
    required this.siteId,
    required this.title,
    required this.category,
    required this.amount,
    required this.expenseDate,
    this.description,
    required this.createdBy,
    required this.createdAt,
  });

  factory ExpenseModel.fromMap(Map<String, dynamic> map, String id) {
    return ExpenseModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      category: map['category'] as String? ?? 'Diğer',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      expenseDate: (map['expenseDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      description: map['description'] as String?,
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'title': title,
        'category': category,
        'amount': amount,
        'expenseDate': Timestamp.fromDate(expenseDate),
        'description': description,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
