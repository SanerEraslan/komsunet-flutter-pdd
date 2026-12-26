// P-2.9 – MaintenanceRequestModel (maintenance_requests koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class MaintenanceRequestModel {
  final String id;
  final String siteId;
  final String apartmentId;
  final String createdBy;
  final String? assignedTo;
  final String title;
  final String description;
  final String category;
  final String priority; // low, medium, high
  final String status; // open, assigned, in_progress, resolved, cancelled
  final List<String> imageUrls;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MaintenanceRequestModel({
    required this.id,
    required this.siteId,
    required this.apartmentId,
    required this.createdBy,
    this.assignedTo,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    required this.status,
    this.imageUrls = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  factory MaintenanceRequestModel.fromMap(Map<String, dynamic> map, String id) {
    return MaintenanceRequestModel(
      id: id,
      siteId: map['siteId'] as String? ?? '',
      apartmentId: map['apartmentId'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      assignedTo: map['assignedTo'] as String?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      category: map['category'] as String? ?? 'Diğer',
      priority: map['priority'] as String? ?? 'medium',
      status: map['status'] as String? ?? 'open',
      imageUrls: List<String>.from(map['imageUrls'] as List? ?? const []),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'apartmentId': apartmentId,
        'createdBy': createdBy,
        'assignedTo': assignedTo,
        'title': title,
        'description': description,
        'category': category,
        'priority': priority,
        'status': status,
        'imageUrls': imageUrls,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  MaintenanceRequestModel copyWith({
    String? assignedTo,
    String? status,
    DateTime? updatedAt,
  }) {
    return MaintenanceRequestModel(
      id: id,
      siteId: siteId,
      apartmentId: apartmentId,
      createdBy: createdBy,
      assignedTo: assignedTo ?? this.assignedTo,
      title: title,
      description: description,
      category: category,
      priority: priority,
      status: status ?? this.status,
      imageUrls: imageUrls,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
