// P-2.2 – SiteModel (sites koleksiyonu: aktiflik, abonelik/kota ve özet sayaç desteği)
import 'package:cloud_firestore/cloud_firestore.dart';

class SiteModel {
  final String id;
  final String name;
  final String address;
  final String city;
  final bool isActive;
  final String plan; // 'trial' | 'standard' | 'pro' | 'enterprise'
  final int maxApartments;
  final int maxUsers;
  final DateTime? subscriptionExpiresAt;
  final int apartmentCount;
  final DateTime createdAt;

  const SiteModel({
    required this.id,
    required this.name,
    required this.address,
    required this.city,
    this.isActive = false,
    this.plan = 'standard',
    this.maxApartments = 100,
    this.maxUsers = 300,
    this.subscriptionExpiresAt,
    this.apartmentCount = 0,
    required this.createdAt,
  });

  bool get isSubscriptionExpired {
    final expiresAt = subscriptionExpiresAt;
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt);
  }

  bool get isAccessible => isActive && !isSubscriptionExpired;

  int? get daysUntilSubscriptionExpiry {
    final expiresAt = subscriptionExpiresAt;
    if (expiresAt == null) return null;
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final expiryDay = DateTime.utc(expiresAt.year, expiresAt.month, expiresAt.day);
    return expiryDay.difference(today).inDays;
  }

  bool get isSubscriptionExpiringSoon {
    if (!isActive || isSubscriptionExpired) return false;
    final days = daysUntilSubscriptionExpiry;
    return days != null && days >= 0 && days <= 7;
  }

  String get planLabel {
    switch (plan) {
      case 'trial':
        return 'Deneme';
      case 'pro':
        return 'Pro';
      case 'enterprise':
        return 'Kurumsal';
      default:
        return 'Standart';
    }
  }

  factory SiteModel.fromMap(Map<String, dynamic> map, String id) {
    return SiteModel(
      id: id,
      name: map['name'] as String? ?? '',
      address: map['address'] as String? ?? '',
      city: map['city'] as String? ?? '',
      isActive: map['isActive'] as bool? ?? false,
      plan: map['plan'] as String? ?? 'standard',
      maxApartments: (map['maxApartments'] as num?)?.toInt() ?? 100,
      maxUsers: (map['maxUsers'] as num?)?.toInt() ?? 300,
      subscriptionExpiresAt:
          (map['subscriptionExpiresAt'] as Timestamp?)?.toDate(),
      apartmentCount: (map['apartmentCount'] as num?)?.toInt() ?? 0,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'address': address,
        'city': city,
        'isActive': isActive,
        'plan': plan,
        'maxApartments': maxApartments,
        'maxUsers': maxUsers,
        'subscriptionExpiresAt': subscriptionExpiresAt != null
            ? Timestamp.fromDate(subscriptionExpiresAt!)
            : null,
        'apartmentCount': apartmentCount,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  SiteModel copyWith({
    String? name,
    String? address,
    String? city,
    bool? isActive,
    String? plan,
    int? maxApartments,
    int? maxUsers,
    DateTime? subscriptionExpiresAt,
    bool clearSubscriptionExpiry = false,
    int? apartmentCount,
  }) {
    return SiteModel(
      id: id,
      name: name ?? this.name,
      address: address ?? this.address,
      city: city ?? this.city,
      isActive: isActive ?? this.isActive,
      plan: plan ?? this.plan,
      maxApartments: maxApartments ?? this.maxApartments,
      maxUsers: maxUsers ?? this.maxUsers,
      subscriptionExpiresAt: clearSubscriptionExpiry
          ? null
          : (subscriptionExpiresAt ?? this.subscriptionExpiresAt),
      apartmentCount: apartmentCount ?? this.apartmentCount,
      createdAt: createdAt,
    );
  }
}
