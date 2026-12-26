// P-5.6 – NotificationRepository (güvenli clear, yarış korumalı canlı dinleme ve rol bazlı bildirim)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/notification_model.dart';
import 'repository_exception.dart';

class NotificationRepository extends ChangeNotifier {
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  List<NotificationModel> _personal = [];
  List<NotificationModel> _roleBroadcast = [];
  List<NotificationModel> _allBroadcast = [];
  List<NotificationModel> _notifications = [];

  StreamSubscription? _personalSub;
  StreamSubscription? _roleSub;
  StreamSubscription? _allSub;

  String? _currentUserId;
  String? _activeScopeKey;
  bool _isLoading = false;
  String? _error;

  bool _isDisposed = false;
  int _loadGeneration = 0;

  List<NotificationModel> get notifications => _notifications;
  bool get isLoading => _isLoading;
  String? get error => _error;

  int get unreadCount {
    final uid = _currentUserId;
    if (uid == null || uid.isEmpty) {
      return _notifications.where((n) => !n.isRead).length;
    }
    return _notifications.where((n) => !n.isReadBy(uid)).length;
  }

  NotificationRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _cancelSubscriptions() async {
    final personalSub = _personalSub;
    final roleSub = _roleSub;
    final allSub = _allSub;
    _personalSub = null;
    _roleSub = null;
    _allSub = null;
    await Future.wait<void>([
      if (personalSub != null) personalSub.cancel(),
      if (roleSub != null) roleSub.cancel(),
      if (allSub != null) allSub.cancel(),
    ]);
  }

  void _rebuildMerged({bool finishLoading = false}) {
    final byId = <String, NotificationModel>{};
    for (final n in _personal) {
      byId[n.id] = n;
    }
    for (final n in _roleBroadcast) {
      byId[n.id] = n;
    }
    for (final n in _allBroadcast) {
      byId[n.id] = n;
    }
    _notifications = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (finishLoading) {
      _isLoading = false;
    }
    _safeNotify();
  }

  Future<void> clear() async {
    _loadGeneration++;
    _activeScopeKey = null;
    _currentUserId = null;
    _personal = [];
    _roleBroadcast = [];
    _allBroadcast = [];
    _notifications = [];
    _error = null;
    _isLoading = false;
    _safeNotify();
    await _cancelSubscriptions();
  }

  Future<void> loadNotifications(
    String userId, {
    String? siteId,
    String? roleId,
  }) async {
    final trimmedUserId = userId.trim();
    if (trimmedUserId.isEmpty) {
      await clear();
      return;
    }

    final trimmedSiteId = siteId?.trim();
    final trimmedRoleId = roleId?.trim();
    final hasSite = trimmedSiteId != null && trimmedSiteId.isNotEmpty;
    final hasDistinctRole = hasSite &&
        trimmedRoleId != null &&
        trimmedRoleId.isNotEmpty &&
        trimmedRoleId != 'all';

    final scopeKey =
        '$trimmedUserId|${trimmedSiteId ?? ''}|${trimmedRoleId ?? ''}';
    final gen = ++_loadGeneration;
    final scopeChanged = _activeScopeKey != scopeKey;

    if (scopeChanged) {
      _personal = [];
      _roleBroadcast = [];
      _allBroadcast = [];
      _notifications = [];
    } else if (!hasSite) {
      _roleBroadcast = [];
      _allBroadcast = [];
    } else if (!hasDistinctRole) {
      _roleBroadcast = [];
    }

    _activeScopeKey = scopeKey;
    _currentUserId = trimmedUserId;
    _isLoading = true;
    _error = null;
    _safeNotify();

    await _cancelSubscriptions();
    if (_isDisposed || gen != _loadGeneration) return;

    final expectedStreams = 1 + (hasSite ? 1 : 0) + (hasDistinctRole ? 1 : 0);
    final loadedStreams = <String>{};
    final streamErrors = <String, String>{};

    void handleSnapshot(String key, void Function() applyData) {
      if (_isDisposed || gen != _loadGeneration) return;
      applyData();
      loadedStreams.add(key);
      streamErrors.remove(key);
      _error = streamErrors.isEmpty ? null : streamErrors.values.first;
      _rebuildMerged(finishLoading: loadedStreams.length >= expectedStreams);
    }

    void handleError(String key, Object e) {
      if (_isDisposed || gen != _loadGeneration) return;
      debugPrint('Notification stream error ($key): $e');
      loadedStreams.add(key);
      streamErrors[key] = e.toString();
      _error = streamErrors.values.first;
      _isLoading = false;
      _safeNotify();
    }

    _personalSub = _firestore
        .collection('notifications')
        .where('userId', isEqualTo: trimmedUserId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'personal',
            () => _personal = snap.docs
                .map((d) => NotificationModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('personal', e),
        );

    if (hasSite) {
      if (hasDistinctRole) {
        _roleSub = _firestore
            .collection('notifications')
            .where('siteId', isEqualTo: trimmedSiteId)
            .where('targetRole', isEqualTo: trimmedRoleId)
            .snapshots()
            .listen(
              (snap) => handleSnapshot(
                'role',
                () => _roleBroadcast = snap.docs
                    .map((d) => NotificationModel.fromMap(d.data(), d.id))
                    .toList(),
              ),
              onError: (Object e) => handleError('role', e),
            );
      }

      _allSub = _firestore
          .collection('notifications')
          .where('siteId', isEqualTo: trimmedSiteId)
          .where('targetRole', isEqualTo: 'all')
          .snapshots()
          .listen(
            (snap) => handleSnapshot(
              'all',
              () => _allBroadcast = snap.docs
                  .map((d) => NotificationModel.fromMap(d.data(), d.id))
                  .toList(),
            ),
            onError: (Object e) => handleError('all', e),
          );
    }
  }

  Future<void> markAsRead(String notificationId, {String? userId}) async {
    final trimmedId = notificationId.trim();
    if (trimmedId.isEmpty) return;

    NotificationModel? target;
    for (final n in _notifications) {
      if (n.id == trimmedId) {
        target = n;
        break;
      }
    }

    final uid = (userId ?? _currentUserId)?.trim();
    if (target != null && target.isBroadcast) {
      if (uid == null || uid.isEmpty || target.readBy.contains(uid)) return;
      await _firestore.collection('notifications').doc(trimmedId).update({
        'readBy': FieldValue.arrayUnion([uid]),
      });
      return;
    }

    if (target != null && target.isRead) return;

    await _firestore
        .collection('notifications')
        .doc(trimmedId)
        .update({'isRead': true});
  }

  Future<void> markAllAsRead({String? userId}) async {
    final uid = (userId ?? _currentUserId)?.trim();
    if (uid == null || uid.isEmpty) return;

    final unread = _notifications.where((n) => !n.isReadBy(uid)).toList();
    if (unread.isEmpty) return;

    var failedCount = 0;
    await Future.wait(
      unread.map((n) async {
        try {
          await markAsRead(n.id, userId: uid);
        } catch (e) {
          failedCount++;
          debugPrint('markAsRead failed for ${n.id}: $e');
        }
      }),
    );

    if (failedCount > 0) {
      if (failedCount == unread.length) {
        throw const RepositoryException(
          'Bildirimler okundu olarak işaretlenemedi.',
        );
      }
      throw RepositoryException(
        '$failedCount bildirim okundu olarak işaretlenemedi.',
      );
    }
  }

  Future<void> notifyUser({
    required String siteId,
    required String userId,
    required String title,
    required String body,
    String type = 'general',
  }) async {
    final trimmedSiteId = siteId.trim();
    final trimmedUserId = userId.trim();
    final cleanTitle = _truncate(title, 160);
    final cleanBody = _truncate(body, 1000);
    final cleanType = type.trim().isEmpty ? 'general' : type.trim();
    if (trimmedSiteId.isEmpty ||
        trimmedUserId.isEmpty ||
        (cleanTitle.isEmpty && cleanBody.isEmpty)) {
      return;
    }
    final model = NotificationModel(
      id: '',
      siteId: trimmedSiteId,
      userId: trimmedUserId,
      title: cleanTitle,
      body: cleanBody,
      isRead: false,
      type: cleanType,
      createdAt: DateTime.now(),
    );
    await _firestore.collection('notifications').add(model.toMap());
  }

  Future<void> notifyRole({
    required String siteId,
    required String targetRole, // 'admin', 'resident', 'staff', 'guard', 'all'
    required String title,
    required String body,
    String type = 'general',
  }) async {
    final trimmedSiteId = siteId.trim();
    final trimmedRole = targetRole.trim();
    final cleanTitle = _truncate(title, 160);
    final cleanBody = _truncate(body, 1000);
    final cleanType = type.trim().isEmpty ? 'general' : type.trim();
    if (trimmedSiteId.isEmpty ||
        trimmedRole.isEmpty ||
        (cleanTitle.isEmpty && cleanBody.isEmpty)) {
      return;
    }
    final model = NotificationModel(
      id: '',
      siteId: trimmedSiteId,
      userId: '',
      title: cleanTitle,
      body: cleanBody,
      isRead: false,
      targetRole: trimmedRole,
      readBy: const [],
      type: cleanType,
      createdAt: DateTime.now(),
    );
    await _firestore.collection('notifications').add(model.toMap());
  }

  Future<void> notifyUserSafe({
    required String siteId,
    required String userId,
    required String title,
    required String body,
    String type = 'general',
  }) async {
    try {
      await notifyUser(
        siteId: siteId,
        userId: userId,
        title: title,
        body: body,
        type: type,
      );
    } catch (e) {
      debugPrint('notifyUserSafe failed: $e');
    }
  }

  Future<void> notifyRoleSafe({
    required String siteId,
    required String targetRole,
    required String title,
    required String body,
    String type = 'general',
  }) async {
    try {
      await notifyRole(
        siteId: siteId,
        targetRole: targetRole,
        title: title,
        body: body,
        type: type,
      );
    } catch (e) {
      debugPrint('notifyRoleSafe failed: $e');
    }
  }

  String _truncate(String value, int maxLen) {
    final trimmed = value.trim();
    if (maxLen <= 0 || trimmed.isEmpty) return '';
    if (trimmed.length <= maxLen) return trimmed;
    if (maxLen == 1) return '…';
    var cut = maxLen - 1;
    final lastUnit = trimmed.codeUnitAt(cut - 1);
    if (lastUnit >= 0xD800 && lastUnit <= 0xDBFF) {
      cut -= 1;
    }
    return '${trimmed.substring(0, cut)}…';
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    unawaited(_cancelSubscriptions());
    super.dispose();
  }
}