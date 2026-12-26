// P-2.1 – RoleModel (roles koleksiyonu)
import 'package:cloud_firestore/cloud_firestore.dart';

class RoleModel {
  final String id;
  final String name;
  final String description;
  final List<String> permissions;
  final DateTime createdAt;

  const RoleModel({
    required this.id,
    required this.name,
    required this.description,
    required this.permissions,
    required this.createdAt,
  });

  factory RoleModel.fromMap(Map<String, dynamic> map, String id) {
    return RoleModel(
      id: id,
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      permissions: List<String>.from(map['permissions'] as List? ?? const []),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'description': description,
        'permissions': permissions,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
