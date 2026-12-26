// P-2.17 – AdminInviteModel (tek kullanımlık kurulum / yönetici davet kodu)
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminInviteModel {
  final String code; // Doküman ID'si
  final String siteId;
  final String roleId;
  final String note;
  final String createdBy;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool used;
  final String? usedBy;
  final DateTime? usedAt;
  final bool revoked;

  const AdminInviteModel({
    required this.code,
    required this.siteId,
    this.roleId = 'admin',
    this.note = '',
    required this.createdBy,
    required this.createdAt,
    required this.expiresAt,
    this.used = false,
    this.usedBy,
    this.usedAt,
    this.revoked = false,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isUsable => !used && !revoked && !isExpired;

  String get statusLabel {
    if (used) return 'Kullanıldı';
    if (revoked) return 'İptal Edildi';
    if (isExpired) return 'Süresi Doldu';
    return 'Geçerli';
  }

  factory AdminInviteModel.fromMap(Map<String, dynamic> map, String code) {
    return AdminInviteModel(
      code: code,
      siteId: map['siteId'] as String? ?? '',
      roleId: map['roleId'] as String? ?? 'admin',
      note: map['note'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      expiresAt: (map['expiresAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      used: map['used'] as bool? ?? false,
      usedBy: map['usedBy'] as String?,
      usedAt: (map['usedAt'] as Timestamp?)?.toDate(),
      revoked: map['revoked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'siteId': siteId,
        'roleId': roleId,
        'note': note,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
        'expiresAt': Timestamp.fromDate(expiresAt),
        'used': used,
        'usedBy': usedBy,
        'usedAt': usedAt != null ? Timestamp.fromDate(usedAt!) : null,
        'revoked': revoked,
      };
}