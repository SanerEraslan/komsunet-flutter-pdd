// P-5.5 – CommunityRepository (güvenli clear, yarış korumalı canlı dinleme ve topluluk yönetimi)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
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

  Future<void> loadAll(String siteId) async {
    final trimmedSiteId = siteId.trim();
    if (trimmedSiteId.isEmpty) {
      await clear();
      return;
    }

    final gen = ++_loadGeneration;
    if (_loadedSiteId != trimmedSiteId) {
      _announcements = [];
      _polls = [];
      _pollVotes = [];
      _facilities = [];
      _reservations = [];
      _loadedSiteId = trimmedSiteId;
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
      _isLoading = false;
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

    _pollVotesSub = _firestore
        .collection('poll_votes')
        .where('siteId', isEqualTo: trimmedSiteId)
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

  Map<String, int> getVoteCountsForPoll(String pollId) {
    final counts = <String, int>{};
    for (final v in _pollVotes) {
      if (v.pollId != pollId) continue;
      counts[v.optionId] = (counts[v.optionId] ?? 0) + 1;
    }
    return counts;
  }

  int getTotalVotesForPoll(String pollId) {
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
    await _firestore.collection('polls').add(model.toMap());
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
    if (vote.id.trim().isEmpty) {
      throw const RepositoryException('Geçersiz oy kimliği.');
    }
    PollModel? poll;
    for (final p in _polls) {
      if (p.id == vote.pollId) {
        poll = p;
        break;
      }
    }
    if (poll != null) {
      if (!poll.isActive) {
        throw const RepositoryException('Bu anket oylamaya kapatılmıştır.');
      }
      if (poll.expiresAt.isBefore(DateTime.now())) {
        throw const RepositoryException(
          'Bu anketin oy kullanma süresi dolmuştur.',
        );
      }
    }
    if (_pollVotes.any(
      (v) =>
          v.id == vote.id ||
          (vote.userId.isNotEmpty &&
              v.pollId == vote.pollId &&
              v.userId == vote.userId),
    )) {
      throw const RepositoryException('Bu ankette zaten oy kullandınız.');
    }

    final gen = _loadGeneration;
    await _firestore.collection('poll_votes').doc(vote.id).set(vote.toMap());

    if (_isDisposed || gen != _loadGeneration) return;
    if (!_pollVotes.any((v) => v.id == vote.id)) {
      _pollVotes = [..._pollVotes, vote];
      _safeNotify();
    }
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
    String facilityId,
  ) async {
    final snap = await _firestore
        .collection('reservations')
        .where('facilityId', isEqualTo: facilityId)
        .get();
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

    final latest = await _fetchFacilityReservations(facility.id);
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

  Future<void> createReservation(ReservationModel model) async {
    if (!model.endTime.isAfter(model.startTime)) {
      throw const RepositoryException(
        'Bitiş saati başlangıç saatinden sonra olmalıdır.',
      );
    }
    final facility = await _fetchFacility(model.facilityId);
    await _ensureCapacityAvailable(
      facility: facility,
      startTime: model.startTime,
      endTime: model.endTime,
      guestCount: model.guestCount,
    );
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
    await _firestore
        .collection('reservations')
        .doc(reservationId)
        .update({'status': 'cancelled'});
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    unawaited(_cancelSubscriptions());
    super.dispose();
  }
}