// P-5.5 – CommunityRepository (güvenli clear, yarış korumalı canlı dinleme ve topluluk yönetimi)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/announcement_model.dart';
import '../models/facility_model.dart';
import '../models/poll_model.dart';
import '../models/poll_vote_model.dart';
import '../models/reservation_model.dart';
import 'repository_exception.dart';

class CommunityRepository extends ChangeNotifier {
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  List<AnnouncementModel> _announcements = [];
  List<PollModel> _polls = [];
  List<PollVoteModel> _pollVotes = [];
  List<FacilityModel> _facilities = [];
  List<ReservationModel> _reservations = [];
  String? _loadedSiteId;
  String? _loadedUserId;
  String? _loadedRoleId;
  String? _loadedApartmentId;
  bool _isLoading = false;
  String? _error;

  bool _isDisposed = false;
  int _loadGeneration = 0;

  StreamSubscription? _announcementsSub;
  StreamSubscription? _pollsSub;
  StreamSubscription? _pollVotesSub;
  StreamSubscription? _facilitiesSub;
  StreamSubscription? _reservationsSub;

  List<AnnouncementModel> get announcements => _announcements;
  List<PollModel> get polls => _polls;
  List<PollVoteModel> get pollVotes => _pollVotes;
  List<FacilityModel> get facilities => _facilities;
  List<ReservationModel> get reservations => _reservations;
  bool get isLoading => _isLoading;
  String? get error => _error;

  CommunityRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _cancelSubscriptions() async {
    final announcementsSub = _announcementsSub;
    final pollsSub = _pollsSub;
    final pollVotesSub = _pollVotesSub;
    final facilitiesSub = _facilitiesSub;
    final reservationsSub = _reservationsSub;
    _announcementsSub = null;
    _pollsSub = null;
    _pollVotesSub = null;
    _facilitiesSub = null;
    _reservationsSub = null;
    await Future.wait<void>([
      if (announcementsSub != null) announcementsSub.cancel(),
      if (pollsSub != null) pollsSub.cancel(),
      if (pollVotesSub != null) pollVotesSub.cancel(),
      if (facilitiesSub != null) facilitiesSub.cancel(),
      if (reservationsSub != null) reservationsSub.cancel(),
    ]);
  }

  Future<void> clear() async {
    _loadGeneration++;
    _loadedSiteId = null;
    _loadedUserId = null;
    _loadedRoleId = null;
    _loadedApartmentId = null;
    _announcements = [];
    _polls = [];
    _pollVotes = [];
    _facilities = [];
    _reservations = [];
    _isLoading = false;
    _error = null;
    _safeNotify();
    await _cancelSubscriptions();
  }

  Future<void> loadAll(
    String siteId, {
    String? userId,
    String? roleId,
    String? apartmentId,
  }) async {
    final trimmedSiteId = siteId.trim();
    if (trimmedSiteId.isEmpty) {
      await clear();
      return;
    }

    String? effectiveUserId = userId?.trim();
    if ((effectiveUserId == null || effectiveUserId.isEmpty) &&
        _firestoreOverride == null) {
      effectiveUserId = FirebaseAuth.instance.currentUser?.uid;
    }
    final uid = (effectiveUserId != null && effectiveUserId.isNotEmpty)
        ? effectiveUserId
        : null;
    final effectiveRole = roleId?.trim();
    final rawAptId = apartmentId?.trim();
    final aptId = (rawAptId != null && rawAptId.isNotEmpty) ? rawAptId : null;

    final gen = ++_loadGeneration;
    if (_loadedSiteId != trimmedSiteId) {
      _announcements = [];
      _polls = [];
      _pollVotes = [];
      _facilities = [];
      _reservations = [];
      _loadedSiteId = trimmedSiteId;
      _loadedUserId = uid;
      _loadedRoleId = effectiveRole;
      _loadedApartmentId = aptId;
    } else {
      if (_loadedUserId != uid) {
        _pollVotes = [];
        _loadedUserId = uid;
      }
      if (_loadedRoleId != effectiveRole || _loadedApartmentId != aptId) {
        _reservations = [];
        _loadedRoleId = effectiveRole;
        _loadedApartmentId = aptId;
      }
    }

    _isLoading = true;
    _error = null;
    _safeNotify();

    await _cancelSubscriptions();
    if (_isDisposed || gen != _loadGeneration) return;

    final loadedStreams = <String>{};
    final streamErrors = <String, String>{};

    void handleSnapshot(String key, void Function() applyData) {
      if (_isDisposed || gen != _loadGeneration) return;
      applyData();
      loadedStreams.add(key);
      streamErrors.remove(key);
      _error = streamErrors.isEmpty ? null : streamErrors.values.first;
      if (loadedStreams.length >= 5) {
        _isLoading = false;
      }
      _safeNotify();
    }

    void handleError(String key, Object e) {
      if (_isDisposed || gen != _loadGeneration) return;
      loadedStreams.add(key);
      streamErrors[key] = e.toString();
      _error = streamErrors.values.first;
      if (loadedStreams.length >= 5) {
        _isLoading = false;
      }
      _safeNotify();
    }

    _announcementsSub = _firestore
        .collection('announcements')
        .where('siteId', isEqualTo: trimmedSiteId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'announcements',
            () => _announcements = snap.docs
                .map((d) => AnnouncementModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('announcements', e),
        );

    _pollsSub = _firestore
        .collection('polls')
        .where('siteId', isEqualTo: trimmedSiteId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'polls',
            () => _polls = snap.docs
                .map((d) => PollModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('polls', e),
        );

    if (uid == null) {
      _pollVotes = [];
      loadedStreams.add('pollVotes');
      if (loadedStreams.length >= 5) {
        _isLoading = false;
      }
    } else {
      _pollVotesSub = _firestore
          .collection('poll_votes')
          .where('siteId', isEqualTo: trimmedSiteId)
          .where('userId', isEqualTo: uid)
          .snapshots()
          .listen(
            (snap) => handleSnapshot(
              'pollVotes',
              () => _pollVotes = snap.docs
                  .map((d) => PollVoteModel.fromMap(d.data(), d.id))
                  .toList(),
            ),
            onError: (Object e) => handleError('pollVotes', e),
          );
    }

    _facilitiesSub = _firestore
        .collection('facilities')
        .where('siteId', isEqualTo: trimmedSiteId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'facilities',
            () => _facilities = snap.docs
                .map((d) => FacilityModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('facilities', e),
        );

    if (effectiveRole == 'admin') {
      _reservationsSub = _firestore
          .collection('reservations')
          .where('siteId', isEqualTo: trimmedSiteId)
          .snapshots()
          .listen(
            (snap) => handleSnapshot(
              'reservations',
              () => _reservations = snap.docs
                  .map((d) => ReservationModel.fromMap(d.data(), d.id))
                  .toList(),
            ),
            onError: (Object e) => handleError('reservations', e),
          );
    } else if (effectiveRole == 'resident' && aptId != null) {
      _reservationsSub = _firestore
          .collection('reservations')
          .where('siteId', isEqualTo: trimmedSiteId)
          .where('apartmentId', isEqualTo: aptId)
          .snapshots()
          .listen(
            (snap) => handleSnapshot(
              'reservations',
              () => _reservations = snap.docs
                  .map((d) => ReservationModel.fromMap(d.data(), d.id))
                  .toList(),
            ),
            onError: (Object e) => handleError('reservations', e),
          );
    } else {
      _reservations = [];
      loadedStreams.add('reservations');
      if (loadedStreams.length >= 5) {
        _isLoading = false;
      }
    }
  }

  PollVoteModel? getUserVote(String pollId, String userId) {
    if (pollId.isEmpty || userId.isEmpty) return null;
    for (final v in _pollVotes) {
      if (v.pollId == pollId && v.userId == userId) {
        return v;
      }
    }
    return null;
  }

  bool hasUserVoted(String pollId, String userId) =>
      getUserVote(pollId, userId) != null;

  PollModel? _findPoll(String pollId) {
    for (final p in _polls) {
      if (p.id == pollId) return p;
    }
    return null;
  }

  Map<String, int> getVoteCountsForPoll(String pollId) {
    final poll = _findPoll(pollId);
    if (poll != null &&
        (poll.optionCounts.isNotEmpty || poll.totalVotes > 0)) {
      return Map<String, int>.from(poll.optionCounts);
    }
    final counts = <String, int>{};
    for (final v in _pollVotes) {
      if (v.pollId != pollId) continue;
      counts[v.optionId] = (counts[v.optionId] ?? 0) + 1;
    }
    return counts;
  }

  int getTotalVotesForPoll(String pollId) {
    final poll = _findPoll(pollId);
    if (poll != null &&
        (poll.totalVotes > 0 || poll.optionCounts.isNotEmpty)) {
      if (poll.totalVotes > 0) return poll.totalVotes;
      return poll.optionCounts.values.fold(0, (acc, v) => acc + v);
    }
    var total = 0;
    for (final v in _pollVotes) {
      if (v.pollId == pollId) total++;
    }
    return total;
  }

  Future<void> createAnnouncement(AnnouncementModel model) async {
    await _firestore.collection('announcements').add(model.toMap());
  }

  Future<void> createPoll(PollModel model) async {
    final data = model.toMap();
    final counts = <String, int>{};
    final rawCounts = data['optionCounts'];
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        if (key is String && value is num) {
          counts[key] = value.toInt();
        }
      });
    }
    for (final opt in model.options) {
      if (opt is Map) {
        final optId = (opt['id'] as String?)?.trim() ?? '';
        if (optId.isNotEmpty &&
            optId.length <= 128 &&
            !const {'__proto__', 'constructor', 'prototype'}.contains(optId)) {
          counts.putIfAbsent(optId, () => 0);
        }
      }
    }
    data['optionCounts'] = counts;
    await _firestore.collection('polls').add(data);
  }

  Future<void> togglePollActive(String pollId, bool isActive) async {
    if (pollId.trim().isEmpty) return;
    await _firestore
        .collection('polls')
        .doc(pollId)
        .update({'isActive': isActive});
  }

  Future<void> deletePoll(String pollId) async {
    if (pollId.trim().isEmpty) return;
    await _firestore.collection('polls').doc(pollId).delete();
  }

  Future<void> votePoll(PollVoteModel vote) async {
    final voteId = vote.id.trim();
    final pollId = vote.pollId.trim();
    final optionId = vote.optionId.trim();
    final userId = vote.userId.trim();
    if (voteId.isEmpty ||
        pollId.isEmpty ||
        optionId.isEmpty ||
        userId.isEmpty) {
      throw const RepositoryException('Geçersiz oy bilgisi.');
    }
    if (optionId.length > 128 ||
        const {'__proto__', 'constructor', 'prototype'}.contains(optionId)) {
      throw const RepositoryException('Geçersiz anket seçeneği.');
    }
    if (voteId != '${pollId}_$userId') {
      throw const RepositoryException('Geçersiz oy kimliği.');
    }
    if (_pollVotes.any(
      (v) => v.id == voteId || (v.pollId == pollId && v.userId == userId),
    )) {
      throw const RepositoryException('Bu ankette zaten oy kullandınız.');
    }

    final gen = _loadGeneration;
    final voteRef = _firestore.collection('poll_votes').doc(voteId);
    final pollRef = _firestore.collection('polls').doc(pollId);

    Map<String, int> updatedCounts = {};
    int updatedTotal = 0;

    await _firestore.runTransaction((tx) async {
      final voteSnap = await tx.get(voteRef);
      if (voteSnap.exists) {
        throw const RepositoryException('Bu ankette zaten oy kullandınız.');
      }

      final pollSnap = await tx.get(pollRef);
      final pollData = pollSnap.data();
      if (!pollSnap.exists || pollData == null) {
        throw const RepositoryException('Anket bulunamadı.');
      }

      final isActive = pollData['isActive'] as bool? ?? false;
      if (!isActive) {
        throw const RepositoryException('Bu anket oylamaya kapatılmıştır.');
      }

      final expiresAt = (pollData['expiresAt'] as Timestamp?)?.toDate();
      if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
        throw const RepositoryException(
          'Bu anketin oy kullanma süresi dolmuştur.',
        );
      }

      if (pollData['siteId'] != vote.siteId) {
        throw const RepositoryException('Bu anket sitenize ait değil.');
      }

      final rawOptions = pollData['options'];
      if (rawOptions is List && rawOptions.isNotEmpty) {
        final isValidOption = rawOptions.any(
          (opt) => opt is Map && opt['id'] == optionId,
        );
        if (!isValidOption) {
          throw const RepositoryException('Geçersiz anket seçeneği.');
        }
      }

      final rawCounts = pollData['optionCounts'];
      final newCounts = <String, int>{};
      if (rawCounts is Map) {
        rawCounts.forEach((key, value) {
          if (key is String && value is num) {
            newCounts[key] = value.toInt();
          }
        });
      }
      final currentTotal = pollData['totalVotes'] is num
          ? (pollData['totalVotes'] as num).toInt()
          : 0;

      newCounts[optionId] = (newCounts[optionId] ?? 0) + 1;
      final newTotal = currentTotal + 1;

      updatedCounts = newCounts;
      updatedTotal = newTotal;

      final votePayload = <String, dynamic>{
        ...vote.toMap(),
        'counted': true,
      };

      tx.set(voteRef, votePayload);
      tx.update(pollRef, {
        'optionCounts': newCounts,
        'totalVotes': newTotal,
      });
    });

    if (_isDisposed || gen != _loadGeneration) return;

    final savedVote = PollVoteModel(
      id: voteId,
      pollId: pollId,
      siteId: vote.siteId,
      userId: userId,
      apartmentId: vote.apartmentId,
      optionId: optionId,
      votedAt: vote.votedAt,
      counted: true,
    );
    if (!_pollVotes.any((v) => v.id == voteId)) {
      _pollVotes = [..._pollVotes, savedVote];
    }
    _polls = _polls
        .map(
          (p) => p.id == pollId
              ? p.copyWith(
                  optionCounts: updatedCounts,
                  totalVotes: updatedTotal,
                )
              : p,
        )
        .toList();
    _safeNotify();
  }

  Future<void> createFacility(FacilityModel model) async {
    await _firestore.collection('facilities').add(model.toMap());
  }

  Future<void> toggleFacilityActive(String facilityId, bool isActive) async {
    if (facilityId.trim().isEmpty) return;
    await _firestore
        .collection('facilities')
        .doc(facilityId)
        .update({'isActive': isActive});
  }

  Future<void> deleteFacility(String facilityId) async {
    if (facilityId.trim().isEmpty) return;
    await _firestore.collection('facilities').doc(facilityId).delete();
  }

  bool _overlaps(
    DateTime aStart,
    DateTime aEnd,
    DateTime bStart,
    DateTime bEnd,
  ) {
    return aStart.isBefore(bEnd) && aEnd.isAfter(bStart);
  }

  int _sumGuests(
    List<ReservationModel> list, {
    required String facilityId,
    required DateTime startTime,
    required DateTime endTime,
    required String status,
    String? excludeReservationId,
  }) {
    var total = 0;
    for (final r in list) {
      if (r.id == excludeReservationId) continue;
      if (r.facilityId != facilityId) continue;
      if (r.status != status) continue;
      if (_overlaps(startTime, endTime, r.startTime, r.endTime)) {
        total += r.guestCount;
      }
    }
    return total;
  }

  int getConfirmedGuestCount({
    required String facilityId,
    required DateTime startTime,
    required DateTime endTime,
    String? excludeReservationId,
  }) {
    return _sumGuests(
      _reservations,
      facilityId: facilityId,
      startTime: startTime,
      endTime: endTime,
      status: 'confirmed',
      excludeReservationId: excludeReservationId,
    );
  }

  int getPendingGuestCount({
    required String facilityId,
    required DateTime startTime,
    required DateTime endTime,
    String? excludeReservationId,
  }) {
    return _sumGuests(
      _reservations,
      facilityId: facilityId,
      startTime: startTime,
      endTime: endTime,
      status: 'pending',
      excludeReservationId: excludeReservationId,
    );
  }

  Future<FacilityModel> _fetchFacility(String facilityId) async {
    if (facilityId.trim().isEmpty) {
      throw const RepositoryException('Seçilen ortak alan bulunamadı.');
    }
    for (final f in _facilities) {
      if (f.id == facilityId) return f;
    }
    final doc = await _firestore.collection('facilities').doc(facilityId).get();
    final data = doc.data();
    if (!doc.exists || data == null) {
      throw const RepositoryException('Seçilen ortak alan bulunamadı.');
    }
    return FacilityModel.fromMap(data, doc.id);
  }

  Future<List<ReservationModel>> _fetchFacilityReservations(
    String facilityId, {
    String? siteId,
  }) async {
    var query = _firestore
        .collection('reservations')
        .where('facilityId', isEqualTo: facilityId);
    final trimmedSiteId = siteId?.trim() ?? '';
    if (trimmedSiteId.isNotEmpty) {
      query = query.where('siteId', isEqualTo: trimmedSiteId);
    }
    final snap = await query.get();
    return snap.docs
        .map((d) => ReservationModel.fromMap(d.data(), d.id))
        .toList();
  }

  Future<void> _ensureCapacityAvailable({
    required FacilityModel facility,
    required DateTime startTime,
    required DateTime endTime,
    required int guestCount,
    String? excludeReservationId,
  }) async {
    if (!facility.isActive) {
      throw const RepositoryException(
        'Bu ortak alan şu anda rezervasyona kapalı.',
      );
    }
    if (guestCount < 1) {
      throw const RepositoryException('Kişi sayısı en az 1 olmalıdır.');
    }
    if (guestCount > facility.maxCapacity) {
      throw RepositoryException(
        'Kişi sayısı tesisin maksimum kapasitesini (${facility.maxCapacity} kişi) aşamaz.',
      );
    }

    final latest = await _fetchFacilityReservations(
      facility.id,
      siteId: facility.siteId,
    );
    final used = _sumGuests(
      latest,
      facilityId: facility.id,
      startTime: startTime,
      endTime: endTime,
      status: 'confirmed',
      excludeReservationId: excludeReservationId,
    );
    final remaining = facility.maxCapacity - used;
    if (guestCount > remaining) {
      throw RepositoryException(
        remaining <= 0
            ? 'Seçilen saat aralığında boş kontenjan kalmamış (Kapasite: ${facility.maxCapacity} kişi).'
            : 'Yetersiz kontenjan. Bu saat aralığında en fazla $remaining kişilik yer var.',
      );
    }
  }

  Future<void> createReservation(
    ReservationModel model, {
    bool isAdmin = false,
  }) async {
    if (model.startTime.isBefore(DateTime.now())) {
      throw const RepositoryException('Başlangıç saati geçmişte olamaz.');
    }
    if (!model.endTime.isAfter(model.startTime)) {
      throw const RepositoryException(
        'Bitiş saati başlangıç saatinden sonra olmalıdır.',
      );
    }
    final facility = await _fetchFacility(model.facilityId);
    if (!facility.isActive) {
      throw const RepositoryException(
        'Bu ortak alan şu anda rezervasyona kapalı.',
      );
    }
    if (model.guestCount < 1) {
      throw const RepositoryException('Kişi sayısı en az 1 olmalıdır.');
    }
    if (model.guestCount > facility.maxCapacity) {
      throw RepositoryException(
        'Kişi sayısı tesisin maksimum kapasitesini (${facility.maxCapacity} kişi) aşamaz.',
      );
    }
    if (isAdmin) {
      await _ensureCapacityAvailable(
        facility: facility,
        startTime: model.startTime,
        endTime: model.endTime,
        guestCount: model.guestCount,
      );
    }
    await _firestore.collection('reservations').add(model.toMap());
  }

  Future<void> reviewReservation({
    required String reservationId,
    required String status, // 'confirmed' veya 'rejected'
    required String reviewerId,
    String? adminNote,
  }) async {
    if (reservationId.trim().isEmpty) {
      throw const RepositoryException('Geçersiz rezervasyon kimliği.');
    }
    if (status != 'confirmed' && status != 'rejected') {
      throw const RepositoryException('Geçersiz rezervasyon durumu.');
    }

    final doc =
        await _firestore.collection('reservations').doc(reservationId).get();
    final data = doc.data();
    if (!doc.exists || data == null) {
      throw const RepositoryException('Rezervasyon bulunamadı.');
    }
    final target = ReservationModel.fromMap(data, doc.id);

    if (target.status != 'pending') {
      throw const RepositoryException(
        'Sadece onay bekleyen rezervasyonlar işlem görebilir.',
      );
    }

    if (status == 'confirmed') {
      final facility = await _fetchFacility(target.facilityId);
      await _ensureCapacityAvailable(
        facility: facility,
        startTime: target.startTime,
        endTime: target.endTime,
        guestCount: target.guestCount,
        excludeReservationId: target.id,
      );
    }

    final trimmedNote = adminNote?.trim();
    await _firestore.collection('reservations').doc(reservationId).update({
      'status': status,
      'reviewedBy': reviewerId,
      'adminNote':
          (trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null,
      'reviewedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> cancelReservation(String reservationId) async {
    if (reservationId.trim().isEmpty) return;
    await _firestore.collection('reservations').doc(reservationId).update({
      'status': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    unawaited(_cancelSubscriptions());
    super.dispose();
  }
}