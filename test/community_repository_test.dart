// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komsunet/models/poll_model.dart';
import 'package:komsunet/models/poll_vote_model.dart';
import 'package:komsunet/models/reservation_model.dart';
import 'package:komsunet/repositories/community_repository.dart';
import 'package:komsunet/repositories/repository_exception.dart';

class _EqualityFilter {
  final Object field;
  final Object? value;

  const _EqualityFilter(this.field, this.value);
}

class _FakeDocSnapshot<T extends Object?> extends Fake
    implements DocumentSnapshot<T> {
  final String _id;
  final T? _data;

  _FakeDocSnapshot(this._id, this._data);

  @override
  String get id => _id;

  @override
  bool get exists => _data != null;

  @override
  T? data() => _data;
}

class _FakeQueryDocSnapshot extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  final String _id;
  final Map<String, dynamic> _data;

  _FakeQueryDocSnapshot(this._id, this._data);

  @override
  String get id => _id;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic> data() => Map<String, dynamic>.from(_data);
}

class _FakeQuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs;

  _FakeQuerySnapshot(this._docs);

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;
}

class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final _FakeFirestore _db;
  final String _collection;
  final String _id;

  _FakeDocRef(this._db, this._collection, this._id);

  @override
  String get id => _id;

  @override
  String get path => '$_collection/$_id';

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    final doc = _db._store[_collection]?[_id];
    return _FakeDocSnapshot<Map<String, dynamic>>(
      _id,
      doc == null ? null : Map<String, dynamic>.from(doc),
    );
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final col = _db._store[_collection];
    if (col == null || !col.containsKey(_id)) {
      throw StateError('Document not found: $path');
    }
    final next = Map<String, dynamic>.from(col[_id]!);
    data.forEach((key, value) {
      next[key.toString()] = value;
    });
    col[_id] = next;
  }

  @override
  Future<void> delete() async {
    _db._store[_collection]?.remove(_id);
  }
}

class _FakeQuery extends Fake implements Query<Map<String, dynamic>> {
  final _FakeFirestore _db;
  final String _collection;
  final List<_EqualityFilter> _filters;

  _FakeQuery(this._db, this._collection, [this._filters = const []]);

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    return _FakeQuery(
      _db,
      _collection,
      [..._filters, _EqualityFilter(field, isEqualTo)],
    );
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _matchingDocs() {
    final col =
        _db._store[_collection] ?? const <String, Map<String, dynamic>>{};
    final result = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    col.forEach((id, data) {
      final matches = _filters.every((f) => data[f.field.toString()] == f.value);
      if (matches) {
        result.add(_FakeQueryDocSnapshot(id, data));
      }
    });
    return result;
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    _db.queryGetCounts[_collection] =
        (_db.queryGetCounts[_collection] ?? 0) + 1;
    return _FakeQuerySnapshot(_matchingDocs());
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    _db.snapshotCounts[_collection] =
        (_db.snapshotCounts[_collection] ?? 0) + 1;
    late final StreamController<QuerySnapshot<Map<String, dynamic>>> controller;
    var cancelled = false;

    controller = StreamController<QuerySnapshot<Map<String, dynamic>>>(
      onListen: () {
        Future<void>.microtask(() async {
          if (cancelled || controller.isClosed) return;
          final gate = _db.delayedStreams[_collection];
          if (gate != null) {
            await gate.future;
          }
          if (cancelled || controller.isClosed) return;
          final err = _db.streamErrors[_collection];
          if (err != null) {
            controller.addError(err);
            return;
          }
          controller.add(_FakeQuerySnapshot(_matchingDocs()));
        });
      },
      onCancel: () {
        cancelled = true;
      },
    );
    return controller.stream;
  }
}

class _FakeCollectionRef extends _FakeQuery
    implements CollectionReference<Map<String, dynamic>> {
  _FakeCollectionRef(super.db, super.collection);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = (path == null || path.isEmpty) ? _db._nextId() : path;
    return _FakeDocRef(_db, _collection, id);
  }

  @override
  Future<DocumentReference<Map<String, dynamic>>> add(
    Map<String, dynamic> data,
  ) async {
    final id = _db._nextId();
    _db.seed(_collection, id, data);
    return _FakeDocRef(_db, _collection, id);
  }
}

class _FakeTransaction extends Fake implements Transaction {
  final _FakeFirestore _db;

  _FakeTransaction(this._db);

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async {
    final ref = documentReference as _FakeDocRef;
    final doc = _db._store[ref._collection]?[ref._id];
    return _FakeDocSnapshot<T>(
      ref._id,
      doc == null ? null : Map<String, dynamic>.from(doc) as T,
    );
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    final ref = documentReference as _FakeDocRef;
    _db.seed(ref._collection, ref._id, Map<String, dynamic>.from(data as Map));
    return this;
  }

  @override
  Transaction update(
    DocumentReference<Object?> documentReference,
    Map<Object, Object?> data,
  ) {
    final ref = documentReference as _FakeDocRef;
    final col = _db._store[ref._collection];
    if (col == null || !col.containsKey(ref._id)) {
      throw StateError('Document not found: ${ref.path}');
    }
    final next = Map<String, dynamic>.from(col[ref._id]!);
    data.forEach((key, value) {
      next[key.toString()] = value;
    });
    col[ref._id] = next;
    return this;
  }
}

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, Map<String, dynamic>>> _store = {};
  final Map<String, int> queryGetCounts = {};
  final Map<String, int> snapshotCounts = {};
  final Map<String, Object> streamErrors = {};
  final Map<String, Completer<void>> delayedStreams = {};
  int _autoId = 0;

  String _nextId() => 'auto_${++_autoId}';

  void seed(String collection, String id, Map<String, dynamic> data) {
    _store.putIfAbsent(collection, () => {})[id] =
        Map<String, dynamic>.from(data);
  }

  Map<String, dynamic>? getDoc(String collection, String id) {
    final data = _store[collection]?[id];
    return data == null ? null : Map<String, dynamic>.from(data);
  }

  Map<String, Map<String, dynamic>> getCollection(String collection) {
    return _store[collection] ?? const {};
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FakeCollectionRef(this, collectionPath);
  }

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    return transactionHandler(_FakeTransaction(this));
  }
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  late _FakeFirestore db;
  late CommunityRepository repo;
  late DateTime now;
  late DateTime futureStart;
  late DateTime futureEnd;

  setUp(() {
    db = _FakeFirestore();
    repo = CommunityRepository(firestore: db);
    now = DateTime.now();
    futureStart = now.add(const Duration(days: 1));
    futureEnd = futureStart.add(const Duration(hours: 2));

    db.seed('facilities', 'fac-1', {
      'siteId': 'site-1',
      'name': 'Fitness Salonu',
      'description': 'Ortak spor alanı',
      'maxCapacity': 5,
      'openTime': '09:00',
      'closeTime': '22:00',
      'isActive': true,
      'createdAt': Timestamp.fromDate(now),
    });

    db.seed('reservations', 'res-apt1', {
      'siteId': 'site-1',
      'facilityId': 'fac-1',
      'userId': 'u-1',
      'apartmentId': 'apt-1',
      'startTime': Timestamp.fromDate(futureStart),
      'endTime': Timestamp.fromDate(futureEnd),
      'guestCount': 2,
      'status': 'confirmed',
      'createdAt': Timestamp.fromDate(now),
    });

    db.seed('reservations', 'res-apt2', {
      'siteId': 'site-1',
      'facilityId': 'fac-1',
      'userId': 'u-2',
      'apartmentId': 'apt-2',
      'startTime': Timestamp.fromDate(futureStart),
      'endTime': Timestamp.fromDate(futureEnd),
      'guestCount': 3,
      'status': 'confirmed',
      'createdAt': Timestamp.fromDate(now),
    });
  });

  tearDown(() {
    repo.dispose();
  });

  group('loadAll rol bazlı filtreleme ve yükleme durumu', () {
    test('admin tüm site rezervasyonlarını görür', () async {
      await repo.loadAll('site-1', userId: 'admin-1', roleId: 'admin');
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.error, isNull);
      expect(
        repo.reservations.map((r) => r.id).toSet(),
        {'res-apt1', 'res-apt2'},
      );
      expect(db.snapshotCounts['reservations'], 1);
    });

    test('resident yalnızca kendi dairesinin rezervasyonlarını görür', () async {
      await repo.loadAll(
        'site-1',
        userId: 'u-1',
        roleId: 'resident',
        apartmentId: 'apt-1',
      );
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.error, isNull);
      expect(repo.reservations.map((r) => r.id).toList(), ['res-apt1']);
      expect(db.snapshotCounts['reservations'], 1);
    });

    test('resident apartmentId boşsa reservations dinleyicisi açılmaz', () async {
      await repo.loadAll(
        'site-1',
        userId: 'u-1',
        roleId: 'resident',
        apartmentId: '   ',
      );
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.error, isNull);
      expect(repo.reservations, isEmpty);
      expect(db.snapshotCounts['reservations'], isNull);
    });

    test('staff ve rolsuz çağrılar fail-closed çalışır', () async {
      await repo.loadAll('site-1', userId: 's-1', roleId: 'staff');
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.reservations, isEmpty);
      expect(db.snapshotCounts['reservations'], isNull);

      await repo.loadAll('site-1', userId: 'x-1');
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.reservations, isEmpty);
      expect(db.snapshotCounts['reservations'], isNull);
    });

    test('tek stream hata verince kalanlar bitmeden isLoading false olmaz', () async {
      final pollsGate = Completer<void>();
      db.streamErrors['announcements'] = StateError('boom');
      db.delayedStreams['polls'] = pollsGate;

      await repo.loadAll('site-1', userId: 'admin-1', roleId: 'admin');
      await _flush();

      expect(repo.error, isNotNull);
      expect(repo.isLoading, isTrue);

      pollsGate.complete();
      await _flush();

      expect(repo.isLoading, isFalse);
      expect(repo.error, isNotNull);
    });
  });

  group('Anket sayaçları ve oy doğrulaması', () {
    test('createPoll eksik optionCounts anahtarlarını 0 başlatır ve rezerve anahtarları atlar', () async {
      final poll = PollModel(
        id: '',
        siteId: 'site-1',
        question: 'Test anketi?',
        options: [
          {'id': 'opt_a', 'text': 'Evet'},
          {'id': 'opt_b', 'text': 'Hayır'},
          {'id': '__proto__', 'text': 'Geçersiz'},
          {'id': 'constructor', 'text': 'Geçersiz 2'},
          {'id': 'prototype', 'text': 'Geçersiz 3'},
          {'id': '', 'text': 'Boş'},
        ],
        expiresAt: futureEnd,
        createdBy: 'admin-1',
        createdAt: now,
      );

      await repo.createPoll(poll);
      final polls = db.getCollection('polls');
      expect(polls.length, 1);
      final saved = polls.values.first;
      expect(saved['optionCounts'], {'opt_a': 0, 'opt_b': 0});
    });

    test('votePoll rezerve anahtarı reddeder ve geçerli oyu atomik sayar', () async {
      db.seed('polls', 'poll-1', {
        'siteId': 'site-1',
        'question': 'Bahçe düzenlemesi?',
        'options': [
          {'id': 'opt-1', 'text': 'Evet'},
          {'id': 'opt-2', 'text': 'Hayır'},
        ],
        'expiresAt': Timestamp.fromDate(futureEnd),
        'isActive': true,
        'createdBy': 'admin-1',
        'createdAt': Timestamp.fromDate(now),
        'optionCounts': {'opt-1': 1, 'opt-2': 0},
        'totalVotes': 1,
      });

      await expectLater(
        () => repo.votePoll(
          PollVoteModel(
            id: 'poll-1_u-1',
            pollId: 'poll-1',
            siteId: 'site-1',
            userId: 'u-1',
            apartmentId: 'apt-1',
            optionId: '__proto__',
            votedAt: now,
            counted: false,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );

      await repo.votePoll(
        PollVoteModel(
          id: 'poll-1_u-1',
          pollId: 'poll-1',
          siteId: 'site-1',
          userId: 'u-1',
          apartmentId: 'apt-1',
          optionId: 'opt-1',
          votedAt: now,
          counted: false,
        ),
      );

      final voteDoc = db.getDoc('poll_votes', 'poll-1_u-1');
      final pollDoc = db.getDoc('polls', 'poll-1');
      expect(voteDoc, isNotNull);
      expect(voteDoc!['counted'], isTrue);
      expect(pollDoc!['optionCounts'], {'opt-1': 2, 'opt-2': 0});
      expect(pollDoc['totalVotes'], 2);
      expect(repo.hasUserVoted('poll-1', 'u-1'), isTrue);
    });
  });

  group('Rezervasyon oluşturma ve iptal', () {
    test('resident rezervasyonu reservations sorgusu atmadan pending oluşturur', () async {
      await repo.createReservation(
        ReservationModel(
          id: '',
          siteId: 'site-1',
          facilityId: 'fac-1',
          userId: 'u-3',
          apartmentId: 'apt-3',
          startTime: futureStart,
          endTime: futureEnd,
          guestCount: 2,
          status: 'pending',
          createdAt: now,
        ),
        isAdmin: false,
      );

      expect(db.queryGetCounts['reservations'], isNull);
      expect(db.getCollection('reservations').length, 3);
    });

    test('admin rezervasyonu çakışan onaylı kayıt kapasitesini kontrol eder', () async {
      await expectLater(
        () => repo.createReservation(
          ReservationModel(
            id: '',
            siteId: 'site-1',
            facilityId: 'fac-1',
            userId: 'admin-1',
            apartmentId: '',
            startTime: futureStart,
            endTime: futureEnd,
            guestCount: 1,
            status: 'confirmed',
            createdAt: now,
          ),
          isAdmin: true,
        ),
        throwsA(isA<RepositoryException>()),
      );
      expect(db.queryGetCounts['reservations'], 1);
    });

    test('geçmiş saat ve kapasite üstü kişi sayısı reddedilir', () async {
      await expectLater(
        () => repo.createReservation(
          ReservationModel(
            id: '',
            siteId: 'site-1',
            facilityId: 'fac-1',
            userId: 'u-1',
            apartmentId: 'apt-1',
            startTime: now.subtract(const Duration(minutes: 5)),
            endTime: futureEnd,
            guestCount: 1,
            status: 'pending',
            createdAt: now,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );

      await expectLater(
        () => repo.createReservation(
          ReservationModel(
            id: '',
            siteId: 'site-1',
            facilityId: 'fac-1',
            userId: 'u-1',
            apartmentId: 'apt-1',
            startTime: futureStart,
            endTime: futureEnd,
            guestCount: 6,
            status: 'pending',
            createdAt: now,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
    });

    test('cancelReservation status ve updatedAt alanlarını günceller', () async {
      await repo.cancelReservation('res-apt1');
      final updated = db.getDoc('reservations', 'res-apt1');
      expect(updated!['status'], 'cancelled');
      expect(updated['updatedAt'], isA<FieldValue>());
    });
  });
}