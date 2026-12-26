// P-5.2 – AdminRepository (oturum temizliği, yarış koruması, site/blok ve tam super_admin platform yönetimi)
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/admin_invite_model.dart';
import '../models/apartment_model.dart';
import '../models/audit_log_model.dart';
import '../models/block_model.dart';
import '../models/platform_announcement_model.dart';
import '../models/site_model.dart';
import '../models/user_model.dart';
import 'repository_exception.dart';

class AdminRepository extends ChangeNotifier {
  static const String _inviteAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  List<SiteModel> _sites = [];
  List<BlockModel> _blocks = [];
  List<ApartmentModel> _apartments = [];
  List<UserModel> _users = [];
  List<AuditLogModel> _auditLogs = [];
  List<AdminInviteModel> _adminInvites = [];
  List<PlatformAnnouncementModel> _platformAnnouncements = [];

  int _loadingCount = 0;
  String? _error;

  bool _isDisposed = false;
  int _sitesGeneration = 0;
  int _blocksGeneration = 0;
  int _apartmentsGeneration = 0;
  int _usersGeneration = 0;
  int _auditLogsGeneration = 0;
  int _invitesGeneration = 0;
  int _announcementsGeneration = 0;
  String? _activeBlocksSiteId;

  List<SiteModel> get sites => _sites;
  List<BlockModel> get blocks => _blocks;
  List<ApartmentModel> get apartments => _apartments;
  List<UserModel> get users => _users;
  List<AuditLogModel> get auditLogs => _auditLogs;
  List<AdminInviteModel> get adminInvites => _adminInvites;
  List<PlatformAnnouncementModel> get platformAnnouncements =>
      _platformAnnouncements;
  bool get isLoading => _loadingCount > 0;
  String? get error => _error;

  AdminRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  void clear() {
    _sitesGeneration++;
    _blocksGeneration++;
    _apartmentsGeneration++;
    _usersGeneration++;
    _auditLogsGeneration++;
    _invitesGeneration++;
    _announcementsGeneration++;
    _activeBlocksSiteId = null;
    _loadingCount = 0;
    _sites = [];
    _blocks = [];
    _apartments = [];
    _users = [];
    _auditLogs = [];
    _adminInvites = [];
    _platformAnnouncements = [];
    _error = null;
    _safeNotify();
  }

  String _generateInviteCode() {
    final rng = Random.secure();
    String chunk(int len) => List.generate(
          len,
          (_) => _inviteAlphabet[rng.nextInt(_inviteAlphabet.length)],
        ).join();
    return 'KN-${chunk(4)}-${chunk(4)}-${chunk(4)}-${chunk(4)}';
  }

  Future<void> _logAuditSafe({
    String? actorId,
    String? actorName,
    required String action,
    required String targetType,
    required String targetId,
    String? siteId,
    required String summary,
  }) async {
    final trimmedActorId = actorId?.trim() ?? '';
    if (trimmedActorId.isEmpty) return;
    final gen = _auditLogsGeneration;
    try {
      final docRef = _firestore.collection('audit_logs').doc();
      final log = AuditLogModel(
        id: docRef.id,
        actorId: trimmedActorId,
        actorName: (actorName?.trim().isNotEmpty ?? false)
            ? actorName!.trim()
            : 'Platform Yöneticisi',
        action: action,
        targetType: targetType,
        targetId: targetId,
        siteId: (siteId != null && siteId.trim().isNotEmpty)
            ? siteId.trim()
            : null,
        summary: summary,
        createdAt: DateTime.now(),
      );
      await docRef.set(log.toMap());
      if (_isDisposed || gen != _auditLogsGeneration) return;
      _auditLogs = [log, ..._auditLogs];
      _safeNotify();
    } on Object catch (e) {
      debugPrint('Audit log write skipped: $e');
    }
  }

  Future<void> loadSites() async {
    final gen = ++_sitesGeneration;
    _loadingCount++;
    _error = null;
    _safeNotify();
    try {
      final snap = await _firestore.collection('sites').get();
      if (_isDisposed || gen != _sitesGeneration) return;
      _sites = snap.docs.map((d) => SiteModel.fromMap(d.data(), d.id)).toList();
    } catch (e) {
      if (_isDisposed || gen != _sitesGeneration) return;
      _error = e.toString();
    } finally {
      if (!_isDisposed && gen == _sitesGeneration) {
        _loadingCount = _loadingCount > 0 ? _loadingCount - 1 : 0;
        _safeNotify();
      }
    }
  }

  Future<SiteModel> createSite({
    required String name,
    required String address,
    required String city,
    String plan = 'standard',
    int maxApartments = 100,
    int maxUsers = 300,
    DateTime? subscriptionExpiresAt,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedName = name.trim();
    final trimmedAddress = address.trim();
    final trimmedCity = city.trim();
    if (trimmedName.isEmpty) {
      throw const RepositoryException('Lütfen site adını giriniz.');
    }
    if (maxApartments < 1 || maxUsers < 1) {
      throw const RepositoryException('Kota değerleri en az 1 olmalıdır.');
    }

    final gen = _sitesGeneration;
    final docRef = _firestore.collection('sites').doc();
    final site = SiteModel(
      id: docRef.id,
      name: trimmedName,
      address: trimmedAddress,
      city: trimmedCity,
      isActive: true,
      plan: plan,
      maxApartments: maxApartments,
      maxUsers: maxUsers,
      subscriptionExpiresAt: subscriptionExpiresAt,
      apartmentCount: 0,
      createdAt: DateTime.now(),
    );
    await docRef.set(site.toMap());
    if (_isDisposed || gen != _sitesGeneration) return site;
    _sites = [..._sites, site];
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'site_created',
      targetType: 'site',
      targetId: site.id,
      siteId: site.id,
      summary: '"${site.name}" sitesi oluşturuldu (${site.planLabel}).',
    );
    return site;
  }

  Future<void> updateSite({
    required String siteId,
    required String name,
    required String address,
    required String city,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = siteId.trim();
    final trimmedName = name.trim();
    final trimmedAddress = address.trim();
    final trimmedCity = city.trim();
    if (trimmedId.isEmpty) {
      throw const RepositoryException('Site ID boş olamaz.');
    }
    if (trimmedName.isEmpty) {
      throw const RepositoryException('Lütfen site adını giriniz.');
    }

    final gen = _sitesGeneration;
    await _firestore.collection('sites').doc(trimmedId).update({
      'name': trimmedName,
      'address': trimmedAddress,
      'city': trimmedCity,
    });
    if (_isDisposed || gen != _sitesGeneration) return;
    _sites = _sites
        .map(
          (s) => s.id == trimmedId
              ? s.copyWith(
                  name: trimmedName,
                  address: trimmedAddress,
                  city: trimmedCity,
                )
              : s,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'site_updated',
      targetType: 'site',
      targetId: trimmedId,
      siteId: trimmedId,
      summary: '"$trimmedName" site bilgileri güncellendi.',
    );
  }

  Future<void> setSiteActive(
    String siteId, {
    required bool isActive,
    String? siteName,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = siteId.trim();
    if (trimmedId.isEmpty) return;
    final gen = _sitesGeneration;
    await _firestore
        .collection('sites')
        .doc(trimmedId)
        .update({'isActive': isActive});
    if (_isDisposed || gen != _sitesGeneration) return;
    _sites = _sites
        .map((s) => s.id == trimmedId ? s.copyWith(isActive: isActive) : s)
        .toList();
    _safeNotify();

    final label = (siteName?.trim().isNotEmpty ?? false)
        ? siteName!.trim()
        : trimmedId;
    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: isActive ? 'site_activated' : 'site_suspended',
      targetType: 'site',
      targetId: trimmedId,
      siteId: trimmedId,
      summary: isActive
          ? '"$label" sitesi tekrar aktif edildi.'
          : '"$label" sitesi pasife alındı (erişim donduruldu).',
    );
  }

  Future<void> updateSiteSubscription({
    required String siteId,
    required String plan,
    required int maxApartments,
    required int maxUsers,
    DateTime? subscriptionExpiresAt,
    String? siteName,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = siteId.trim();
    if (trimmedId.isEmpty) {
      throw const RepositoryException('Site ID boş olamaz.');
    }
    if (maxApartments < 1 || maxUsers < 1) {
      throw const RepositoryException('Kota değerleri en az 1 olmalıdır.');
    }
    final gen = _sitesGeneration;
    await _firestore.collection('sites').doc(trimmedId).update({
      'plan': plan,
      'maxApartments': maxApartments,
      'maxUsers': maxUsers,
      'subscriptionExpiresAt': subscriptionExpiresAt != null
          ? Timestamp.fromDate(subscriptionExpiresAt)
          : null,
    });
    if (_isDisposed || gen != _sitesGeneration) return;
    _sites = _sites
        .map(
          (s) => s.id == trimmedId
              ? s.copyWith(
                  plan: plan,
                  maxApartments: maxApartments,
                  maxUsers: maxUsers,
                  subscriptionExpiresAt: subscriptionExpiresAt,
                  clearSubscriptionExpiry: subscriptionExpiresAt == null,
                )
              : s,
        )
        .toList();
    _safeNotify();

    final label = (siteName?.trim().isNotEmpty ?? false)
        ? siteName!.trim()
        : trimmedId;
    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'site_subscription_updated',
      targetType: 'site',
      targetId: trimmedId,
      siteId: trimmedId,
      summary:
          '"$label" paket/kota güncellendi: $plan, $maxApartments daire, $maxUsers kullanıcı.',
    );
  }

  Future<void> loadBlocks(String siteId) async {
    final trimmedSiteId = siteId.trim();
    final gen = ++_blocksGeneration;
    if (trimmedSiteId.isEmpty) {
      _activeBlocksSiteId = null;
      _blocks = [];
      _safeNotify();
      return;
    }

    final snap = await _firestore
        .collection('blocks')
        .where('siteId', isEqualTo: trimmedSiteId)
        .get();
    if (_isDisposed || gen != _blocksGeneration) return;
    _activeBlocksSiteId = trimmedSiteId;
    _blocks = snap.docs.map((d) => BlockModel.fromMap(d.data(), d.id)).toList();
    _safeNotify();
  }

  Future<BlockModel> createBlock({
    required String siteId,
    required String name,
    required int floorCount,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedSiteId = siteId.trim();
    final trimmedName = name.trim();
    if (trimmedSiteId.isEmpty) {
      throw const RepositoryException('Lütfen bir site seçiniz.');
    }
    if (trimmedName.isEmpty) {
      throw const RepositoryException('Lütfen blok adını giriniz.');
    }
    if (floorCount < 1) {
      throw const RepositoryException('Kat sayısı en az 1 olmalıdır.');
    }

    final gen = _blocksGeneration;
    final docRef = _firestore.collection('blocks').doc();
    final block = BlockModel(
      id: docRef.id,
      siteId: trimmedSiteId,
      name: trimmedName,
      floorCount: floorCount,
      createdAt: DateTime.now(),
    );
    await docRef.set(block.toMap());
    if (_isDisposed || gen != _blocksGeneration) return block;
    if (_activeBlocksSiteId == trimmedSiteId) {
      _blocks = [..._blocks, block];
      _safeNotify();
    }

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'block_created',
      targetType: 'block',
      targetId: block.id,
      siteId: trimmedSiteId,
      summary: '"$trimmedName" ($floorCount kat) bloku eklendi.',
    );
    return block;
  }

  Future<void> updateBlock({
    required String blockId,
    required String name,
    required int floorCount,
    String? siteId,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = blockId.trim();
    final trimmedName = name.trim();
    if (trimmedId.isEmpty) {
      throw const RepositoryException('Blok ID boş olamaz.');
    }
    if (trimmedName.isEmpty) {
      throw const RepositoryException('Lütfen blok adını giriniz.');
    }
    if (floorCount < 1) {
      throw const RepositoryException('Kat sayısı en az 1 olmalıdır.');
    }

    final gen = _blocksGeneration;
    await _firestore.collection('blocks').doc(trimmedId).update({
      'name': trimmedName,
      'floorCount': floorCount,
    });
    if (_isDisposed || gen != _blocksGeneration) return;
    _blocks = _blocks
        .map(
          (b) => b.id == trimmedId
              ? BlockModel(
                  id: b.id,
                  siteId: b.siteId,
                  name: trimmedName,
                  floorCount: floorCount,
                  createdAt: b.createdAt,
                )
              : b,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'block_updated',
      targetType: 'block',
      targetId: trimmedId,
      siteId: siteId,
      summary: '"$trimmedName" ($floorCount kat) bloku güncellendi.',
    );
  }

  Future<void> deleteBlock(
    String blockId, {
    String? blockName,
    String? siteId,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = blockId.trim();
    if (trimmedId.isEmpty) return;
    final gen = _blocksGeneration;
    await _firestore.collection('blocks').doc(trimmedId).delete();
    if (_isDisposed || gen != _blocksGeneration) return;
    _blocks = _blocks.where((b) => b.id != trimmedId).toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'block_deleted',
      targetType: 'block',
      targetId: trimmedId,
      siteId: siteId,
      summary: '"${blockName ?? trimmedId}" bloku silindi.',
    );
  }

  Future<void> loadApartments(String siteId) async {
    final trimmedSiteId = siteId.trim();
    final gen = ++_apartmentsGeneration;
    if (trimmedSiteId.isEmpty) {
      _apartments = [];
      _safeNotify();
      return;
    }

    final snap = await _firestore
        .collection('apartments')
        .where('siteId', isEqualTo: trimmedSiteId)
        .get();
    if (_isDisposed || gen != _apartmentsGeneration) return;
    _apartments =
        snap.docs.map((d) => ApartmentModel.fromMap(d.data(), d.id)).toList();
    _safeNotify();
  }

  Future<void> loadApartmentById(String apartmentId) async {
    final trimmedId = apartmentId.trim();
    final gen = ++_apartmentsGeneration;
    if (trimmedId.isEmpty) {
      _apartments = [];
      _safeNotify();
      return;
    }

    final doc = await _firestore.collection('apartments').doc(trimmedId).get();
    if (_isDisposed || gen != _apartmentsGeneration) return;
    final data = doc.data();
    _apartments = (!doc.exists || data == null)
        ? []
        : [ApartmentModel.fromMap(data, doc.id)];
    _safeNotify();
  }

  Future<void> loadUsers(String siteId) async {
    final trimmedSiteId = siteId.trim();
    final gen = ++_usersGeneration;
    if (trimmedSiteId.isEmpty) {
      _users = [];
      _error = null;
      _safeNotify();
      return;
    }

    _loadingCount++;
    _error = null;
    _safeNotify();
    try {
      final snap = await _firestore
          .collection('users')
          .where('siteId', isEqualTo: trimmedSiteId)
          .get();
      if (_isDisposed || gen != _usersGeneration) return;
      _users = snap.docs.map((d) => UserModel.fromMap(d.data(), d.id)).toList();
    } catch (e) {
      if (_isDisposed || gen != _usersGeneration) return;
      _error = e.toString();
    } finally {
      if (!_isDisposed && gen == _usersGeneration) {
        _loadingCount = _loadingCount > 0 ? _loadingCount - 1 : 0;
        _safeNotify();
      }
    }
  }

  Future<void> loadAllUsers() async {
    final gen = ++_usersGeneration;
    _loadingCount++;
    _error = null;
    _safeNotify();
    try {
      final snap = await _firestore.collection('users').get();
      if (_isDisposed || gen != _usersGeneration) return;
      _users = snap.docs.map((d) => UserModel.fromMap(d.data(), d.id)).toList();
    } catch (e) {
      if (_isDisposed || gen != _usersGeneration) return;
      _error = e.toString();
    } finally {
      if (!_isDisposed && gen == _usersGeneration) {
        _loadingCount = _loadingCount > 0 ? _loadingCount - 1 : 0;
        _safeNotify();
      }
    }
  }

  Future<void> promoteToSiteAdmin(
    String userId, {
    String? userName,
    String? siteId,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = userId.trim();
    if (trimmedId.isEmpty) return;
    final gen = _usersGeneration;
    final userRef = _firestore.collection('users').doc(trimmedId);
    final doc = await userRef.get();
    final data = doc.data();
    if (!doc.exists || data == null) {
      throw const RepositoryException('Kullanıcı bulunamadı.');
    }
    final currentRole =
        (data['roleId'] as String? ?? 'resident').trim().toLowerCase();
    if (currentRole == 'staff' || currentRole == 'guard') {
      throw const RepositoryException(
        'Teknik personel ve güvenlik görevlileri site yöneticisi olarak atanamaz.',
      );
    }
    if (_isDisposed || gen != _usersGeneration) return;
    await userRef.update({
      'roleId': 'admin',
      'isApproved': true,
      'isActive': true,
    });
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map(
          (u) => u.id == trimmedId
              ? u.copyWith(roleId: 'admin', isApproved: true, isActive: true)
              : u,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'admin_promoted',
      targetType: 'user',
      targetId: trimmedId,
      siteId: siteId,
      summary: '"${userName ?? trimmedId}" site yöneticisi olarak atandı.',
    );
  }

  Future<void> demoteSiteAdmin(
    String userId, {
    String newRoleId = 'resident',
    String? userName,
    String? siteId,
    String? actorId,
    String? actorName,
  }) async {
    final trimmedId = userId.trim();
    final normalizedRole = newRoleId.trim().toLowerCase();
    if (trimmedId.isEmpty) return;
    if (normalizedRole != 'resident' &&
        normalizedRole != 'staff' &&
        normalizedRole != 'guard') {
      throw const RepositoryException('Geçersiz rol seçimi.');
    }
    final gen = _usersGeneration;
    await _firestore.collection('users').doc(trimmedId).update({
      'roleId': normalizedRole,
    });
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map(
          (u) => u.id == trimmedId ? u.copyWith(roleId: normalizedRole) : u,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'admin_demoted',
      targetType: 'user',
      targetId: trimmedId,
      siteId: siteId,
      summary:
          '"${userName ?? trimmedId}" yöneticilikten alındı ($normalizedRole).',
    );
  }

  Future<void> transferUserToSite({
    required String userId,
    required String targetSiteId,
    required String targetSiteName,
    required String newRoleId,
    String? userName,
    String? fromSiteName,
    required String actorId,
    required String actorName,
  }) async {
    final trimmedUserId = userId.trim();
    final trimmedTargetSiteId = targetSiteId.trim();
    final normalizedRole = newRoleId.trim().toLowerCase();
    if (trimmedUserId.isEmpty || trimmedTargetSiteId.isEmpty) {
      throw const RepositoryException('Kullanıcı ve hedef site gereklidir.');
    }
    if (normalizedRole != 'resident' &&
        normalizedRole != 'staff' &&
        normalizedRole != 'guard' &&
        normalizedRole != 'admin') {
      throw const RepositoryException('Geçersiz rol seçimi.');
    }

    final gen = _usersGeneration;
    final userRef = _firestore.collection('users').doc(trimmedUserId);
    if (normalizedRole == 'admin') {
      final doc = await userRef.get();
      final data = doc.data();
      if (!doc.exists || data == null) {
        throw const RepositoryException('Kullanıcı bulunamadı.');
      }
      final currentRole =
          (data['roleId'] as String? ?? 'resident').trim().toLowerCase();
      if (currentRole == 'staff' || currentRole == 'guard') {
        throw const RepositoryException(
          'Teknik personel ve güvenlik görevlileri site yöneticisi olarak atanamaz.',
        );
      }
      if (_isDisposed || gen != _usersGeneration) return;
    }
    await userRef.update({
      'siteId': trimmedTargetSiteId,
      'apartmentId': null,
      'roleId': normalizedRole,
    });
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map(
          (u) => u.id == trimmedUserId
              ? u.copyWith(
                  siteId: trimmedTargetSiteId,
                  roleId: normalizedRole,
                  clearApartment: true,
                )
              : u,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'user_site_transferred',
      targetType: 'user',
      targetId: trimmedUserId,
      siteId: trimmedTargetSiteId,
      summary:
          '"${userName ?? trimmedUserId}" ${fromSiteName ?? 'eski site'} -> "$targetSiteName" sitesine taşındı (rol: $normalizedRole, daire sıfırlandı).',
    );
  }

  Future<void> approveUser(String userId, {required bool approved}) async {
    if (userId.trim().isEmpty) return;
    final gen = _usersGeneration;
    await _firestore
        .collection('users')
        .doc(userId)
        .update({'isApproved': approved});
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map((u) => u.id == userId ? u.copyWith(isApproved: approved) : u)
        .toList();
    _safeNotify();
  }

  Future<void> setUserActive(
    String userId, {
    required bool isActive,
    String? userName,
    String? siteId,
    String? actorId,
    String? actorName,
  }) async {
    if (userId.trim().isEmpty) return;
    final gen = _usersGeneration;
    await _firestore
        .collection('users')
        .doc(userId)
        .update({'isActive': isActive});
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map((u) => u.id == userId ? u.copyWith(isActive: isActive) : u)
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: isActive ? 'user_activated' : 'user_suspended',
      targetType: 'user',
      targetId: userId,
      siteId: siteId,
      summary: isActive
          ? '"${userName ?? userId}" hesabı tekrar aktif edildi.'
          : '"${userName ?? userId}" hesabı pasife alındı.',
    );
  }

  Future<void> assignRole(String userId, String roleId) async {
    final trimmedId = userId.trim();
    final normalizedRole = roleId.trim().toLowerCase();
    if (trimmedId.isEmpty || normalizedRole.isEmpty) return;
    final gen = _usersGeneration;
    final userRef = _firestore.collection('users').doc(trimmedId);
    if (normalizedRole == 'admin') {
      final doc = await userRef.get();
      final data = doc.data();
      if (!doc.exists || data == null) {
        throw const RepositoryException('Kullanıcı bulunamadı.');
      }
      final currentRole =
          (data['roleId'] as String? ?? 'resident').trim().toLowerCase();
      if (currentRole == 'staff' || currentRole == 'guard') {
        throw const RepositoryException(
          'Teknik personel ve güvenlik görevlileri site yöneticisi olarak atanamaz.',
        );
      }
      if (_isDisposed || gen != _usersGeneration) return;
    }
    await userRef.update({'roleId': normalizedRole});
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map(
          (u) => u.id == trimmedId ? u.copyWith(roleId: normalizedRole) : u,
        )
        .toList();
    _safeNotify();
  }

  Future<void> assignApartment(String userId, String? apartmentId) async {
    if (userId.trim().isEmpty) return;
    final normalized = (apartmentId != null && apartmentId.trim().isNotEmpty)
        ? apartmentId.trim()
        : null;
    final gen = _usersGeneration;
    await _firestore
        .collection('users')
        .doc(userId)
        .update({'apartmentId': normalized});
    if (_isDisposed || gen != _usersGeneration) return;
    _users = _users
        .map(
          (u) => u.id == userId
              ? u.copyWith(
                  apartmentId: normalized,
                  clearApartment: normalized == null,
                )
              : u,
        )
        .toList();
    _safeNotify();
  }

  Future<void> loadAuditLogs({int limit = 100}) async {
    final gen = ++_auditLogsGeneration;
    final snap = await _firestore
        .collection('audit_logs')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    if (_isDisposed || gen != _auditLogsGeneration) return;
    _auditLogs =
        snap.docs.map((d) => AuditLogModel.fromMap(d.data(), d.id)).toList();
    _safeNotify();
  }

  Future<void> loadAdminInvites() async {
    final gen = ++_invitesGeneration;
    final snap = await _firestore
        .collection('admin_invites')
        .orderBy('createdAt', descending: true)
        .get();
    if (_isDisposed || gen != _invitesGeneration) return;
    _adminInvites = snap.docs
        .map((d) => AdminInviteModel.fromMap(d.data(), d.id))
        .toList();
    _safeNotify();
  }

  Future<AdminInviteModel> createAdminInvite({
    required String siteId,
    required int validDays,
    required String note,
    String? siteName,
    required String actorId,
    required String actorName,
  }) async {
    final trimmedSiteId = siteId.trim();
    if (trimmedSiteId.isEmpty) {
      throw const RepositoryException('Lütfen bir site seçiniz.');
    }
    if (validDays < 1 || validDays > 365) {
      throw const RepositoryException(
        'Geçerlilik süresi 1 ile 365 gün arasında olmalıdır.',
      );
    }

    final gen = _invitesGeneration;
    final code = _generateInviteCode();
    final now = DateTime.now();
    final invite = AdminInviteModel(
      code: code,
      siteId: trimmedSiteId,
      roleId: 'admin',
      note: note.trim(),
      createdBy: actorId.trim(),
      createdAt: now,
      expiresAt: now.add(Duration(days: validDays)),
    );
    await _firestore
        .collection('admin_invites')
        .doc(code)
        .set(invite.toMap());
    if (_isDisposed || gen != _invitesGeneration) return invite;
    _adminInvites = [invite, ..._adminInvites];
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'invite_created',
      targetType: 'invite',
      targetId: code,
      siteId: trimmedSiteId,
      summary:
          '"${siteName ?? trimmedSiteId}" için $validDays günlük yönetici kurulum kodu üretildi.',
    );
    return invite;
  }

  Future<void> revokeAdminInvite({
    required String code,
    String? siteId,
    required String actorId,
    required String actorName,
  }) async {
    final trimmedCode = code.trim();
    if (trimmedCode.isEmpty) return;
    final gen = _invitesGeneration;
    await _firestore
        .collection('admin_invites')
        .doc(trimmedCode)
        .update({'revoked': true});
    if (_isDisposed || gen != _invitesGeneration) return;
    _adminInvites = _adminInvites
        .map(
          (i) => i.code == trimmedCode
              ? AdminInviteModel(
                  code: i.code,
                  siteId: i.siteId,
                  roleId: i.roleId,
                  note: i.note,
                  createdBy: i.createdBy,
                  createdAt: i.createdAt,
                  expiresAt: i.expiresAt,
                  used: i.used,
                  usedBy: i.usedBy,
                  usedAt: i.usedAt,
                  revoked: true,
                )
              : i,
        )
        .toList();
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'invite_revoked',
      targetType: 'invite',
      targetId: trimmedCode,
      siteId: siteId,
      summary: 'Yönetici kurulum kodu iptal edildi ($trimmedCode).',
    );
  }

  Future<void> loadPlatformAnnouncements({int limit = 50}) async {
    final gen = ++_announcementsGeneration;
    final snap = await _firestore
        .collection('platform_announcements')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    if (_isDisposed || gen != _announcementsGeneration) return;
    _platformAnnouncements = snap.docs
        .map((d) => PlatformAnnouncementModel.fromMap(d.data(), d.id))
        .toList();
    _safeNotify();
  }

  Future<PlatformAnnouncementModel> recordPlatformAnnouncement({
    required String title,
    required String body,
    required List<String> targetSiteIds,
    required String actorId,
    required String actorName,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    if (trimmedTitle.isEmpty || trimmedBody.isEmpty) {
      throw const RepositoryException('Başlık ve mesaj boş bırakılamaz.');
    }

    final gen = _announcementsGeneration;
    final docRef = _firestore.collection('platform_announcements').doc();
    final announcement = PlatformAnnouncementModel(
      id: docRef.id,
      title: trimmedTitle,
      body: trimmedBody,
      createdBy: actorId.trim(),
      createdByName: actorName.trim().isNotEmpty
          ? actorName.trim()
          : 'Platform Yöneticisi',
      recipientSiteCount: targetSiteIds.length,
      targetSiteIds: targetSiteIds,
      createdAt: DateTime.now(),
    );
    await docRef.set(announcement.toMap());
    if (_isDisposed || gen != _announcementsGeneration) return announcement;
    _platformAnnouncements = [announcement, ..._platformAnnouncements];
    _safeNotify();

    await _logAuditSafe(
      actorId: actorId,
      actorName: actorName,
      action: 'platform_announcement_sent',
      targetType: 'announcement',
      targetId: announcement.id,
      summary:
          '"$trimmedTitle" platform duyurusu ${targetSiteIds.length} site yöneticilerine gönderildi.',
    );
    return announcement;
  }

  Future<void> addLicensePlate({
    required String apartmentId,
    required String siteId,
    required String plate,
    bool reloadSingle = false,
  }) async {
    final trimmedApartmentId = apartmentId.trim();
    final normalized =
        plate.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty || trimmedApartmentId.isEmpty) return;
    final gen = _apartmentsGeneration;
    await _firestore.collection('apartments').doc(trimmedApartmentId).update({
      'licensePlates': FieldValue.arrayUnion([normalized]),
    });
    if (_isDisposed || gen != _apartmentsGeneration) return;
    if (reloadSingle) {
      await loadApartmentById(trimmedApartmentId);
    } else if (siteId.trim().isNotEmpty) {
      await loadApartments(siteId);
    }
  }

  Future<void> removeLicensePlate({
    required String apartmentId,
    required String siteId,
    required String plate,
    bool reloadSingle = false,
  }) async {
    final trimmedApartmentId = apartmentId.trim();
    if (trimmedApartmentId.isEmpty || plate.isEmpty) return;
    final gen = _apartmentsGeneration;
    await _firestore.collection('apartments').doc(trimmedApartmentId).update({
      'licensePlates': FieldValue.arrayRemove([plate]),
    });
    if (_isDisposed || gen != _apartmentsGeneration) return;
    if (reloadSingle) {
      await loadApartmentById(trimmedApartmentId);
    } else if (siteId.trim().isNotEmpty) {
      await loadApartments(siteId);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sitesGeneration++;
    _blocksGeneration++;
    _apartmentsGeneration++;
    _usersGeneration++;
    _auditLogsGeneration++;
    _invitesGeneration++;
    _announcementsGeneration++;
    super.dispose();
  }
}
