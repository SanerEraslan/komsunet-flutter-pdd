// P-5.4 – MaintenanceRepository (güvenli clear, yarış korumalı canlı dinleme ve staff sorgu uyumu)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/maintenance_log_model.dart';
import '../models/maintenance_request_model.dart';

class MaintenanceRepository extends ChangeNotifier {
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  List<MaintenanceRequestModel> _requests = [];
  bool _isLoading = false;
  String? _error;

  bool _isDisposed = false;
  int _loadGeneration = 0;
  String? _activeScopeKey;

  StreamSubscription? _requestsSub;

  List<MaintenanceRequestModel> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => _error;

  MaintenanceRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _cancelSubscription() async {
    final sub = _requestsSub;
    _requestsSub = null;
    await sub?.cancel();
  }

  Future<void> clear() async {
    _loadGeneration++;
    _activeScopeKey = null;
    _requests = [];
    _isLoading = false;
    _error = null;
    _safeNotify();
    await _cancelSubscription();
  }

  List<MaintenanceRequestModel> filterRequests({String? status, String? query}) {
    return _requests.where((r) {
      if (status != null && status.isNotEmpty && r.status != status) {
        return false;
      }
      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        if (!r.title.toLowerCase().contains(q) &&
            !r.description.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> loadRequests(
    String siteId, {
    String? apartmentId,
    String? assignedTo,
  }) async {
    final trimmedSiteId = siteId.trim();
    if (trimmedSiteId.isEmpty) {
      await clear();
      return;
    }

    final normalizedAptId =
        (apartmentId != null && apartmentId.trim().isNotEmpty)
            ? apartmentId.trim()
            : null;
    final normalizedAssignedTo =
        (assignedTo != null && assignedTo.trim().isNotEmpty)
            ? assignedTo.trim()
            : null;

    final scopeKey =
        '$trimmedSiteId|${normalizedAptId ?? ''}|${normalizedAssignedTo ?? ''}';
    final gen = ++_loadGeneration;

    if (_activeScopeKey != scopeKey) {
      _requests = [];
    }
    _activeScopeKey = scopeKey;
    _isLoading = true;
    _error = null;
    _safeNotify();

    await _cancelSubscription();
    if (_isDisposed || gen != _loadGeneration) return;

    final query = normalizedAptId != null
        ? _firestore
            .collection('maintenance_requests')
            .where('siteId', isEqualTo: trimmedSiteId)
            .where('apartmentId', isEqualTo: normalizedAptId)
        : normalizedAssignedTo != null
            ? _firestore
                .collection('maintenance_requests')
                .where('siteId', isEqualTo: trimmedSiteId)
                .where('assignedTo', isEqualTo: normalizedAssignedTo)
            : _firestore
                .collection('maintenance_requests')
                .where('siteId', isEqualTo: trimmedSiteId);

    _requestsSub = query.snapshots().listen(
      (snap) {
        if (_isDisposed || gen != _loadGeneration) return;
        _requests = snap.docs
            .map((d) => MaintenanceRequestModel.fromMap(d.data(), d.id))
            .toList();
        _isLoading = false;
        _error = null;
        _safeNotify();
      },
      onError: (Object e) {
        if (_isDisposed || gen != _loadGeneration) return;
        _error = e.toString();
        _isLoading = false;
        _safeNotify();
      },
    );
  }

  Future<void> createRequest(MaintenanceRequestModel model) async {
    await _firestore.collection('maintenance_requests').add(model.toMap());
  }

  Future<List<MaintenanceLogModel>> fetchLogs(
    String requestId, {
    String? siteId,
  }) async {
    final trimmedReqId = requestId.trim();
    if (trimmedReqId.isEmpty) return [];
    final resolvedSiteId = _resolveSiteId(trimmedReqId, siteId);
    var query = _firestore
        .collection('maintenance_logs')
        .where('requestId', isEqualTo: trimmedReqId);
    if (resolvedSiteId.isNotEmpty) {
      query = query.where('siteId', isEqualTo: resolvedSiteId);
    }
    final snap = await query.get();
    final logs = snap.docs
        .map((d) => MaintenanceLogModel.fromMap(d.data(), d.id))
        .toList();
    logs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return logs;
  }

  String _resolvePreviousStatus(String requestId, String? fallback) {
    for (final req in _requests) {
      if (req.id == requestId) return req.status;
    }
    return fallback ?? 'open';
  }

  String _resolveSiteId(String requestId, String? fallback) {
    final trimmed = fallback?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    for (final req in _requests) {
      if (req.id == requestId && req.siteId.trim().isNotEmpty) {
        return req.siteId.trim();
      }
    }
    return '';
  }

  Future<void> assignStaff({
    required String requestId,
    required String staffId,
    required String actorId,
    String? siteId,
    String? previousStatus,
    String? assigneeRole,
    String? assigneeName,
  }) async {
    final resolvedSiteId = _resolveSiteId(requestId, siteId);
    final prevStatus = _resolvePreviousStatus(requestId, previousStatus);
    final roleLabel = assigneeRole == 'guard'
        ? 'Güvenlik görevlisi'
        : 'Teknik personel';
    final cleanAssigneeName = assigneeName?.trim() ?? '';
    final logNote = cleanAssigneeName.isNotEmpty
        ? '$roleLabel atandı: $cleanAssigneeName.'
        : '$roleLabel atandı.';
    final now = DateTime.now();
    final batch = _firestore.batch();
    final reqRef = _firestore.collection('maintenance_requests').doc(requestId);
    batch.update(reqRef, {
      'assignedTo': staffId,
      'status': 'assigned',
      'updatedAt': Timestamp.fromDate(now),
    });
    final logRef = _firestore.collection('maintenance_logs').doc();
    batch.set(
      logRef,
      MaintenanceLogModel(
        id: logRef.id,
        siteId: resolvedSiteId,
        requestId: requestId,
        actorId: actorId,
        previousStatus: prevStatus,
        newStatus: 'assigned',
        note: logNote,
        createdAt: now,
      ).toMap(),
    );
    await batch.commit();
  }

  Future<void> updateStatus({
    required String requestId,
    required String newStatus,
    required String actorId,
    required String note,
    String? siteId,
    String? previousStatus,
  }) async {
    final resolvedSiteId = _resolveSiteId(requestId, siteId);
    final prevStatus = _resolvePreviousStatus(requestId, previousStatus);
    final cleanNote =
        note.trim().isEmpty ? 'Durum güncellendi.' : note.trim();
    final now = DateTime.now();
    final batch = _firestore.batch();
    final reqRef = _firestore.collection('maintenance_requests').doc(requestId);
    batch.update(reqRef, {
      'status': newStatus,
      'updatedAt': Timestamp.fromDate(now),
    });
    final logRef = _firestore.collection('maintenance_logs').doc();
    batch.set(
      logRef,
      MaintenanceLogModel(
        id: logRef.id,
        siteId: resolvedSiteId,
        requestId: requestId,
        actorId: actorId,
        previousStatus: prevStatus,
        newStatus: newStatus,
        note: cleanNote,
        createdAt: now,
      ).toMap(),
    );
    await batch.commit();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    unawaited(_cancelSubscription());
    super.dispose();
  }
}