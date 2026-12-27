// P-5.1 – AuthRepository (oturum, kayıt, davet koduyla admin kaydı – Yol B, site aktiflik kontrolü)
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/admin_invite_model.dart';
import '../models/site_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import 'repository_exception.dart';

class AuthRepository extends ChangeNotifier {
  static final RegExp _inviteCodeRegex = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  final AuthService _authService;
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  UserModel? _currentUser;
  SiteModel? _currentSite;
  bool _isLoading = false;
  String? _error;

  bool _isDisposed = false;
  int _authGeneration = 0;
  int _refreshGeneration = 0;

  UserModel? get currentUser => _currentUser;
  SiteModel? get currentSite => _currentSite;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _currentUser != null;
  bool get isSuperAdmin => _currentUser?.roleId == 'super_admin';
  bool get isAdmin => _currentUser?.roleId == 'admin';
  bool get isResident => _currentUser?.roleId == 'resident';
  bool get isStaff => _currentUser?.roleId == 'staff';
  bool get isGuard => _currentUser?.roleId == 'guard';
  bool get isCurrentSiteActive {
    if (isSuperAdmin) return true;
    return _currentSite?.isActive ?? true;
  }

  bool get isCurrentSiteSubscriptionExpired {
    if (isSuperAdmin) return false;
    return _currentSite?.isSubscriptionExpired ?? false;
  }

  AuthRepository({AuthService? authService, FirebaseFirestore? firestore})
      : _authService = authService ?? AuthService(),
        _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _safeSignOutAuth() async {
    try {
      await _authService.signOut();
    } on Object catch (e) {
      debugPrint('Auth signOut fallback skipped: $e');
    }
  }

  Future<void> _safeDeleteAuthUser(String uid) async {
    try {
      await _authService.deleteCurrentUser(expectedUid: uid);
    } on Object catch (e) {
      debugPrint('Auth delete fallback skipped: $e');
      await _safeSignOutAuth();
    }
  }

  Future<SiteModel?> _fetchSiteSafely(String siteId) async {
    final trimmed = siteId.trim();
    if (trimmed.isEmpty) return null;
    try {
      final doc = await _firestore.collection('sites').doc(trimmed).get();
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return SiteModel.fromMap(data, doc.id);
    } on Object catch (e) {
      debugPrint('Site load skipped: $e');
      return null;
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) {
      throw const RepositoryException('Lütfen e-posta adresinizi giriniz.');
    }
    if (password.isEmpty) {
      throw const RepositoryException('Lütfen şifrenizi giriniz.');
    }

    final gen = ++_authGeneration;
    _isLoading = true;
    _error = null;
    _safeNotify();

    var authSignedIn = false;
    try {
      final cred = await _authService.signInWithEmail(
        email: trimmedEmail,
        password: password,
      );
      if (_isDisposed || gen != _authGeneration) return;

      final uid = cred.user?.uid;
      if (uid == null || uid.trim().isEmpty) {
        throw const RepositoryException('Kullanıcı ID alınamadı.');
      }
      authSignedIn = true;

      final doc = await _firestore.collection('users').doc(uid).get();
      if (_isDisposed || gen != _authGeneration) return;

      final data = doc.data();
      if (!doc.exists || data == null) {
        await _safeSignOutAuth();
        authSignedIn = false;
        throw const RepositoryException('Kullanıcı profili bulunamadı.');
      }
      final user = UserModel.fromMap(data, doc.id);
      SiteModel? site;
      if (user.roleId != 'super_admin' && user.siteId.trim().isNotEmpty) {
        site = await _fetchSiteSafely(user.siteId);
        if (_isDisposed || gen != _authGeneration) return;
      }
      _currentUser = user;
      _currentSite = site;
    } catch (e) {
      if (_isDisposed || gen != _authGeneration) return;
      if (authSignedIn) {
        await _safeSignOutAuth();
      }
      _error = e.toString();
      rethrow;
    } finally {
      if (!_isDisposed && gen == _authGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String siteId,
    String? apartmentId,
    String? requestedBlockId,
    String? requestedBlockName,
    String? requestedDoorNumber,
    String roleId = 'resident',
  }) async {
    final trimmedEmail = email.trim();
    final trimmedName = fullName.trim();
    final trimmedPhone = phone.trim();
    final trimmedSiteId = siteId.trim();

    if (trimmedEmail.isEmpty) {
      throw const RepositoryException('Lütfen e-posta adresinizi giriniz.');
    }
    if (password.isEmpty) {
      throw const RepositoryException('Lütfen bir şifre belirleyiniz.');
    }
    if (trimmedSiteId.isEmpty) {
      throw const RepositoryException('Lütfen bir site seçiniz.');
    }

    final gen = ++_authGeneration;
    _isLoading = true;
    _error = null;
    _safeNotify();

    String? createdAuthUid;
    try {
      final normalizedRole = roleId.trim().toLowerCase();
      final allowedRole =
          (normalizedRole == 'staff' || normalizedRole == 'guard')
              ? normalizedRole
              : 'resident';
      final normalizedApartmentId = allowedRole == 'resident' &&
              apartmentId != null &&
              apartmentId.trim().isNotEmpty
          ? apartmentId.trim()
          : null;
      final normalizedReqBlockId = allowedRole == 'resident' &&
              requestedBlockId != null &&
              requestedBlockId.trim().isNotEmpty
          ? requestedBlockId.trim()
          : null;
      final normalizedReqBlockName = allowedRole == 'resident' &&
              requestedBlockName != null &&
              requestedBlockName.trim().isNotEmpty
          ? requestedBlockName.trim()
          : null;
      final normalizedReqDoorNumber = allowedRole == 'resident' &&
              requestedDoorNumber != null &&
              requestedDoorNumber.trim().isNotEmpty
          ? requestedDoorNumber.trim()
          : null;

      final cred = await _authService.registerWithEmail(
        email: trimmedEmail,
        password: password,
      );
      if (_isDisposed || gen != _authGeneration) return;

      final uid = cred.user?.uid;
      if (uid == null || uid.trim().isEmpty) {
        throw const RepositoryException('Kayıt başarısız.');
      }
      createdAuthUid = uid;

      final user = UserModel(
        id: uid,
        email: trimmedEmail,
        fullName: trimmedName,
        phone: trimmedPhone,
        roleId: allowedRole,
        siteId: trimmedSiteId,
        apartmentId: normalizedApartmentId,
        requestedBlockId: normalizedReqBlockId,
        requestedBlockName: normalizedReqBlockName,
        requestedDoorNumber: normalizedReqDoorNumber,
        isApproved: false,
        isActive: true,
        createdAt: DateTime.now(),
      );
      await _firestore.collection('users').doc(uid).set(user.toMap());
      if (_isDisposed || gen != _authGeneration) return;
      _currentUser = user;
      _currentSite = null;
    } catch (e) {
      if (_isDisposed || gen != _authGeneration) return;
      final uidToDelete = createdAuthUid;
      if (uidToDelete != null) {
        await _safeDeleteAuthUser(uidToDelete);
      }
      _error = e.toString();
      rethrow;
    } finally {
      if (!_isDisposed && gen == _authGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> registerWithInvite({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String inviteCode,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedName = fullName.trim();
    final trimmedPhone = phone.trim();
    final normalizedCode = inviteCode.trim().toUpperCase();

    if (trimmedEmail.isEmpty) {
      throw const RepositoryException('Lütfen e-posta adresinizi giriniz.');
    }
    if (password.isEmpty) {
      throw const RepositoryException('Lütfen bir şifre belirleyiniz.');
    }
    if (!_inviteCodeRegex.hasMatch(normalizedCode)) {
      throw const RepositoryException(
        'Geçersiz kurulum kodu biçimi. Kodu eksiksiz giriniz.',
      );
    }

    final gen = ++_authGeneration;
    _isLoading = true;
    _error = null;
    _safeNotify();

    String? createdAuthUid;
    try {
      final cred = await _authService.registerWithEmail(
        email: trimmedEmail,
        password: password,
      );
      if (_isDisposed || gen != _authGeneration) return;

      final uid = cred.user?.uid;
      if (uid == null || uid.trim().isEmpty) {
        throw const RepositoryException('Kayıt başarısız.');
      }
      createdAuthUid = uid;

      final inviteRef =
          _firestore.collection('admin_invites').doc(normalizedCode);
      final userRef = _firestore.collection('users').doc(uid);

      final txResult = await _firestore.runTransaction((tx) async {
        final inviteDoc = await tx.get(inviteRef);
        final inviteData = inviteDoc.data();
        if (!inviteDoc.exists || inviteData == null) {
          throw const RepositoryException(
            'Kurulum kodu bulunamadı. Lütfen kodu kontrol ediniz.',
          );
        }

        final invite = AdminInviteModel.fromMap(inviteData, inviteDoc.id);
        if (invite.roleId != 'admin') {
          throw const RepositoryException(
            'Bu kurulum kodu yönetici kaydı için geçerli değil.',
          );
        }
        if (invite.used) {
          throw const RepositoryException(
            'Bu kurulum kodu daha önce kullanılmış.',
          );
        }
        if (invite.revoked) {
          throw const RepositoryException('Bu kurulum kodu iptal edilmiş.');
        }
        if (invite.isExpired) {
          throw const RepositoryException(
            'Bu kurulum kodunun geçerlilik süresi dolmuş.',
          );
        }

        final siteRef = _firestore.collection('sites').doc(invite.siteId);
        final siteDoc = await tx.get(siteRef);
        final siteData = siteDoc.data();
        if (!siteDoc.exists || siteData == null) {
          throw const RepositoryException('Koda bağlı site bulunamadı.');
        }
        final site = SiteModel.fromMap(siteData, siteDoc.id);
        if (!site.isActive) {
          throw const RepositoryException(
            'Bu kurulum koduna bağlı site şu anda pasif durumdadır.',
          );
        }
        if (site.isSubscriptionExpired) {
          throw const RepositoryException(
            'Bu kurulum koduna bağlı sitenin abonelik süresi dolmuş.',
          );
        }

        final now = DateTime.now();
        final user = UserModel(
          id: uid,
          email: trimmedEmail,
          fullName: trimmedName,
          phone: trimmedPhone,
          roleId: 'admin',
          siteId: invite.siteId,
          apartmentId: null,
          isApproved: true,
          isActive: true,
          createdAt: now,
        );

        final userData = {
          ...user.toMap(),
          'inviteCode': normalizedCode,
        };

        tx.set(userRef, userData);
        tx.update(inviteRef, {
          'used': true,
          'usedBy': uid,
          'usedAt': Timestamp.fromDate(now),
        });
        return (user: user, site: site);
      });
      if (_isDisposed || gen != _authGeneration) return;

      _currentUser = txResult.user;
      _currentSite = txResult.site;
    } catch (e) {
      if (_isDisposed || gen != _authGeneration) return;
      final uidToDelete = createdAuthUid;
      if (uidToDelete != null) {
        await _safeDeleteAuthUser(uidToDelete);
      }
      _error = e.toString();
      rethrow;
    } finally {
      if (!_isDisposed && gen == _authGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> refreshCurrentUser() async {
    final uid = _currentUser?.id;
    if (_isDisposed || uid == null || uid.isEmpty) return;

    final authGen = _authGeneration;
    final refreshGen = ++_refreshGeneration;
    final doc = await _firestore.collection('users').doc(uid).get();
    if (_isDisposed ||
        authGen != _authGeneration ||
        refreshGen != _refreshGeneration ||
        _currentUser?.id != uid) {
      return;
    }

    final data = doc.data();
    if (doc.exists && data != null) {
      final user = UserModel.fromMap(data, doc.id);
      SiteModel? site;
      if (user.roleId != 'super_admin' && user.siteId.trim().isNotEmpty) {
        site = await _fetchSiteSafely(user.siteId);
        if (_isDisposed ||
            authGen != _authGeneration ||
            refreshGen != _refreshGeneration ||
            _currentUser?.id != uid) {
          return;
        }
      }
      _currentUser = user;
      _currentSite = site;
      _safeNotify();
    }
  }

  Future<void> sendPasswordReset(String email) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) {
      throw const RepositoryException('Lütfen e-posta adresinizi giriniz.');
    }
    await _authService.sendPasswordReset(trimmedEmail);
  }

  Future<void> signOut() async {
    final gen = ++_authGeneration;
    _isLoading = true;
    _error = null;
    _safeNotify();
    try {
      await _authService.signOut();
      if (_isDisposed || gen != _authGeneration) return;
      _currentUser = null;
      _currentSite = null;
    } catch (e) {
      if (!_isDisposed && gen == _authGeneration) {
        _error = e.toString();
      }
      rethrow;
    } finally {
      if (!_isDisposed && gen == _authGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _authGeneration++;
    _refreshGeneration++;
    super.dispose();
  }
}
