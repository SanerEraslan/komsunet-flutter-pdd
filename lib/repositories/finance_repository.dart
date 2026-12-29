// P-5.3 – FinanceRepository (güvenli clear, yarış korumalı canlı dinleme ve yeniden ödeme bildirimi)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/utils/finance_calculator.dart';
import '../models/dues_definition_model.dart';
import '../models/extra_charge_model.dart';
import '../models/expense_model.dart';
import '../models/payment_model.dart';
import 'repository_exception.dart';

class FinanceRepository extends ChangeNotifier {
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  List<DuesDefinitionModel> _dues = [];
  List<PaymentModel> _payments = [];
  List<ExpenseModel> _expenses = [];
  List<ExtraChargeModel> _extraCharges = [];
  List<ExtraChargeModel> _siteWideExtraCharges = [];
  List<ExtraChargeModel> _aptExtraCharges = [];
  bool _isLoading = false;
  String? _error;

  bool _isDisposed = false;
  int _loadGeneration = 0;
  String? _activeSiteId;
  String? _activeApartmentId;

  StreamSubscription? _duesSub;
  StreamSubscription? _paymentsSub;
  StreamSubscription? _expensesSub;
  StreamSubscription? _extraAllSub;
  StreamSubscription? _extraAptSub;

  List<DuesDefinitionModel> get dues => _dues;
  List<PaymentModel> get payments => _payments;
  List<ExpenseModel> get expenses => _expenses;
  List<ExtraChargeModel> get extraCharges => _extraCharges;
  bool get isLoading => _isLoading;
  String? get error => _error;

  double get totalIncome => FinanceCalculator.totalIncome(_payments);
  double get duesIncome => FinanceCalculator.totalIncome(_payments.where((p) => !p.isExtraCharge).toList());
  double get extraChargeIncome => FinanceCalculator.totalIncome(_payments.where((p) => p.isExtraCharge).toList());
  double get totalExpense => FinanceCalculator.totalExpense(_expenses);
  double get netBalance => FinanceCalculator.netBalance(_payments, _expenses);

  double remainingDebtForApartment(String apartmentId) {
    final aptPayments =
        _payments.where((p) => p.apartmentId == apartmentId && !p.isExtraCharge).toList();
    return FinanceCalculator.remainingDebt(_dues, aptPayments);
  }
  double extraDebtForApartment(String apartmentId) {
    final aptPayments = _payments
        .where((p) => p.apartmentId == apartmentId && p.isExtraCharge)
        .toList();
    return FinanceCalculator.totalExtraDebt(
      _extraCharges,
      aptPayments,
      apartmentId: apartmentId,
    );
  }

  double remainingForDues(DuesDefinitionModel dues, String apartmentId) {
    return FinanceCalculator.remainingForDues(
      dues,
      _payments,
      apartmentId: apartmentId,
    );
  }

  PaymentModel? latestPaymentForDues(String duesId, {String? apartmentId}) {
    return FinanceCalculator.latestPaymentForDues(
      _payments,
      duesId,
      apartmentId: apartmentId,
    );
  }

  bool hasPendingPaymentForDues(String duesId, {String? apartmentId}) {
    return FinanceCalculator.hasPendingPaymentForDues(
      _payments,
      duesId,
      apartmentId: apartmentId,
    );
  }

  bool canSubmitPaymentForDues(DuesDefinitionModel dues, String apartmentId) {
    return FinanceCalculator.canSubmitPaymentForDues(
      dues,
      _payments,
      apartmentId: apartmentId,
    );
  }

  String duesStatus(DuesDefinitionModel dues, String apartmentId) {
    return FinanceCalculator.duesStatus(
      dues,
      _payments,
      apartmentId: apartmentId,
    );
  }

  FinanceRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _cancelSubscriptions() async {
    final duesSub = _duesSub;
    final paymentsSub = _paymentsSub;
    final expensesSub = _expensesSub;
    final extraAllSub = _extraAllSub;
    final extraAptSub = _extraAptSub;
    _duesSub = null;
    _paymentsSub = null;
    _expensesSub = null;
    _extraAllSub = null;
    _extraAptSub = null;
    await Future.wait<void>([
      if (duesSub != null) duesSub.cancel(),
      if (paymentsSub != null) paymentsSub.cancel(),
      if (expensesSub != null) expensesSub.cancel(),
      if (extraAllSub != null) extraAllSub.cancel(),
      if (extraAptSub != null) extraAptSub.cancel(),
    ]);
  }

  Future<void> clear() async {
    _loadGeneration++;
    _activeSiteId = null;
    _activeApartmentId = null;
    _dues = [];
    _payments = [];
    _expenses = [];
    _extraCharges = [];
    _siteWideExtraCharges = [];
    _aptExtraCharges = [];
    _isLoading = false;
    _error = null;
    _safeNotify();
    await _cancelSubscriptions();
  }

  Future<void> loadAll(String siteId, {String? apartmentId}) async {
    final trimmedSiteId = siteId.trim();
    if (trimmedSiteId.isEmpty) {
      await clear();
      return;
    }

    final normalizedAptId =
        (apartmentId != null && apartmentId.trim().isNotEmpty)
            ? apartmentId.trim()
            : null;
    final gen = ++_loadGeneration;
    final scopeChanged = _activeSiteId != trimmedSiteId ||
        _activeApartmentId != normalizedAptId;

    if (scopeChanged) {
      _dues = [];
      _payments = [];
      _expenses = [];
      _extraCharges = [];
      _siteWideExtraCharges = [];
      _aptExtraCharges = [];
    }
    _activeSiteId = trimmedSiteId;
    _activeApartmentId = normalizedAptId;
    _isLoading = true;
    _error = null;
    _safeNotify();

    await _cancelSubscriptions();
    if (_isDisposed || gen != _loadGeneration) return;

    final expectedStreams = normalizedAptId != null ? 5 : 4;
    final loadedStreams = <String>{};
    final streamErrors = <String, String>{};

    void handleSnapshot(String key, void Function() applyData) {
      if (_isDisposed || gen != _loadGeneration) return;
      applyData();
      loadedStreams.add(key);
      streamErrors.remove(key);
      _error = streamErrors.isEmpty ? null : streamErrors.values.first;
      if (loadedStreams.length >= expectedStreams) {
        _isLoading = false;
      }
      _safeNotify();
    }

    void handleError(String key, Object e) {
      if (_isDisposed || gen != _loadGeneration) return;
      loadedStreams.add(key);
      streamErrors[key] = e.toString();
      _error = streamErrors.values.first;
      if (loadedStreams.length >= expectedStreams) {
        _isLoading = false;
      }
      _safeNotify();
    }

    final paymentsQuery = normalizedAptId != null
        ? _firestore
            .collection('payments')
            .where('siteId', isEqualTo: trimmedSiteId)
            .where('apartmentId', isEqualTo: normalizedAptId)
        : _firestore
            .collection('payments')
            .where('siteId', isEqualTo: trimmedSiteId);

    _duesSub = _firestore
        .collection('dues_definitions')
        .where('siteId', isEqualTo: trimmedSiteId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'dues',
            () => _dues = snap.docs
                .map((d) => DuesDefinitionModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('dues', e),
        );

    _paymentsSub = paymentsQuery.snapshots().listen(
          (snap) => handleSnapshot(
            'payments',
            () => _payments = snap.docs
                .map((d) => PaymentModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('payments', e),
        );

    _expensesSub = _firestore
        .collection('expenses')
        .where('siteId', isEqualTo: trimmedSiteId)
        .snapshots()
        .listen(
          (snap) => handleSnapshot(
            'expenses',
            () => _expenses = snap.docs
                .map((d) => ExpenseModel.fromMap(d.data(), d.id))
                .toList(),
          ),
          onError: (Object e) => handleError('expenses', e),
        );

    void syncExtraCharges() {
      final merged = <String, ExtraChargeModel>{};
      for (final c in _siteWideExtraCharges) {
        merged[c.id] = c;
      }
      for (final c in _aptExtraCharges) {
        merged[c.id] = c;
      }
      _extraCharges = merged.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    final extraAllQuery = normalizedAptId != null
        ? _firestore
            .collection('extra_charges')
            .where('siteId', isEqualTo: trimmedSiteId)
            .where('targetApartmentId', isEqualTo: 'all')
        : _firestore
            .collection('extra_charges')
            .where('siteId', isEqualTo: trimmedSiteId);

    _extraAllSub = extraAllQuery.snapshots().listen(
          (snap) => handleSnapshot(
            'extra_all',
            () {
              _siteWideExtraCharges = snap.docs
                  .map((d) => ExtraChargeModel.fromMap(d.data(), d.id))
                  .toList();
              syncExtraCharges();
            },
          ),
          onError: (Object e) => handleError('extra_all', e),
        );

    if (normalizedAptId != null) {
      _extraAptSub = _firestore
          .collection('extra_charges')
          .where('siteId', isEqualTo: trimmedSiteId)
          .where('targetApartmentId', isEqualTo: normalizedAptId)
          .snapshots()
          .listen(
            (snap) => handleSnapshot(
              'extra_apt',
              () {
                _aptExtraCharges = snap.docs
                    .map((d) => ExtraChargeModel.fromMap(d.data(), d.id))
                    .toList();
                syncExtraCharges();
              },
            ),
            onError: (Object e) => handleError('extra_apt', e),
          );
    }
  }

  Future<void> createDuesDefinition(DuesDefinitionModel model) async {
    final siteId = model.siteId.trim();
    if (siteId.isEmpty) {
      throw const RepositoryException('Site bilgisi boş olamaz.');
    }
    if (!model.amount.isFinite || model.amount <= 0) {
      throw const RepositoryException('Aidat tutarı 0\'dan büyük olmalıdır.');
    }
    if (model.periodMonth < 1 || model.periodMonth > 12) {
      throw const RepositoryException('Aidat ayı 1 ile 12 arasında olmalıdır.');
    }
    if (model.periodYear < 2000 || model.periodYear > 2100) {
      throw const RepositoryException('Geçersiz aidat yılı.');
    }

    final monthStr = model.periodMonth.toString().padLeft(2, '0');
    final docId = '${siteId}_${model.periodYear}_$monthStr';
    final dupMessage =
        '$monthStr/${model.periodYear} dönemi için zaten aidat tanımlanmış. Arıza vb. ek ödemeler için ayrı ödeme istemi oluşturun.';

    final existsInMemory = _dues.any(
      (d) =>
          d.siteId == siteId &&
          d.periodYear == model.periodYear &&
          d.periodMonth == model.periodMonth,
    );
    if (existsInMemory) {
      throw RepositoryException(dupMessage);
    }

    // Eski rastgele ID'li kayıtlar dahil aynı ay/yıl kontrolü (tek alanlı sorgu, index gerekmez)
    final existingSnap = await _firestore
        .collection('dues_definitions')
        .where('siteId', isEqualTo: siteId)
        .get();
    final hasSamePeriod = existingSnap.docs.any((d) {
      final data = d.data();
      return (data['periodYear'] as num?)?.toInt() == model.periodYear &&
          (data['periodMonth'] as num?)?.toInt() == model.periodMonth;
    });
    if (hasSamePeriod) {
      throw RepositoryException(dupMessage);
    }

    final docRef = _firestore.collection('dues_definitions').doc(docId);
    final payload = Map<String, dynamic>.from(model.toMap())..['siteId'] = siteId;
    try {
      await _firestore.runTransaction((tx) async {
        final current = await tx.get(docRef);
        if (current.exists) {
          throw RepositoryException(dupMessage);
        }
        tx.set(docRef, payload);
      });
    } on FirebaseException catch (e) {
      if (e.code == 'already-exists') {
        throw RepositoryException(dupMessage);
      }
      rethrow;
    }
  }

  Future<void> submitPayment(PaymentModel model) async {
    if (model.siteId.trim().isEmpty) {
      throw const RepositoryException('Site bilgisi boş olamaz.');
    }
    if (!model.amount.isFinite || model.amount <= 0) {
      throw const RepositoryException(
        'Ödeme tutarı 0\'dan büyük olmalıdır.',
      );
    }
    if (model.amount > 10000000) {
      throw const RepositoryException(
        'Ödeme tutarı en fazla 10.000.000 TL olabilir.',
      );
    }
    await _firestore.collection('payments').add(model.toMap());
  }

  Future<void> resubmitPayment({
    required PaymentModel rejectedPayment,
    required String userId,
    double? amount,
    String? receiptUrl,
  }) async {
    if (!rejectedPayment.isRejected) {
      throw const RepositoryException(
        'Sadece reddedilen ödemeler için yeniden bildirim yapılabilir.',
      );
    }

    final submitAmount = amount ?? rejectedPayment.amount;
    if (!submitAmount.isFinite || submitAmount <= 0) {
      throw const RepositoryException(
        'Ödeme tutarı 0\'dan büyük olmalıdır.',
      );
    }
    if (submitAmount > 10000000) {
      throw const RepositoryException(
        'Ödeme tutarı en fazla 10.000.000 TL olabilir.',
      );
    }

    if (rejectedPayment.duesId.isNotEmpty &&
        hasPendingPaymentForDues(
          rejectedPayment.duesId,
          apartmentId: rejectedPayment.apartmentId,
        )) {
      throw const RepositoryException(
        'Bu aidat için zaten onay bekleyen bir ödeme bildiriminiz var.',
      );
    }

    final normalizedReceipt = receiptUrl == null
        ? rejectedPayment.receiptUrl
        : (receiptUrl.trim().isEmpty ? null : receiptUrl.trim());

    final newPayment = PaymentModel(
      id: '',
      siteId: rejectedPayment.siteId,
      duesId: rejectedPayment.duesId,
      apartmentId: rejectedPayment.apartmentId,
      userId: userId,
      amount: submitAmount,
      receiptUrl: normalizedReceipt,
      status: 'pending',
      adminNote: null,
      reviewedBy: null,
      paidAt: DateTime.now(),
      reviewedAt: null,
      previousPaymentId: rejectedPayment.id,
    );

    await submitPayment(newPayment);
  }

  Future<void> reviewPayment({
    required String paymentId,
    required String status,
    required String reviewerId,
    String? adminNote,
  }) async {
    final trimmedId = paymentId.trim();
    if (trimmedId.isEmpty) {
      throw const RepositoryException('Geçersiz ödeme kimliği.');
    }
    if (status != 'approved' && status != 'rejected') {
      throw const RepositoryException('Geçersiz ödeme durumu.');
    }
    final trimmedNote = adminNote?.trim();
    final paymentRef = _firestore.collection('payments').doc(trimmedId);
    await _firestore.runTransaction((tx) async {
      final doc = await tx.get(paymentRef);
      final data = doc.data();
      if (!doc.exists || data == null) {
        throw const RepositoryException('Ödeme kaydı bulunamadı.');
      }
      final currentStatus =
          (data['status'] as String? ?? 'pending').trim().toLowerCase();
      if (currentStatus != 'pending') {
        throw const RepositoryException(
          'Sadece onay bekleyen ödemeler işlem görebilir.',
        );
      }
      tx.update(paymentRef, {
        'status': status,
        'reviewedBy': reviewerId,
        'adminNote': (trimmedNote != null && trimmedNote.isNotEmpty)
            ? trimmedNote
            : null,
        'reviewedAt': Timestamp.fromDate(DateTime.now()),
      });
    });
  }

  Future<void> addExpense(ExpenseModel model) async {
    if (model.siteId.trim().isEmpty) {
      throw const RepositoryException('Site bilgisi boş olamaz.');
    }
    if (!model.amount.isFinite || model.amount <= 0) {
      throw const RepositoryException('Gider tutarı 0\'dan büyük olmalıdır.');
    }
    await _firestore.collection('expenses').add(model.toMap());
  }

  @override
  void dispose() {
    _isDisposed = true;
    _loadGeneration++;
    unawaited(_cancelSubscriptions());
    super.dispose();
  }

  Future<String> createExtraCharge(ExtraChargeModel model) async {
    final siteId = model.siteId.trim();
    final title = model.title.trim();
    final targetAptId = model.targetApartmentId.trim();
    if (siteId.isEmpty) {
      throw const RepositoryException('Site bilgisi boş olamaz.');
    }
    if (title.isEmpty || title.length > 160) {
      throw const RepositoryException('Başlık 1 ile 160 karakter arasında olmalıdır.');
    }
    if (!ExtraChargeModel.categories.contains(model.category)) {
      throw const RepositoryException('Geçersiz ek ödeme kategorisi.');
    }
    if (!model.amount.isFinite || model.amount <= 0 || model.amount > 10000000) {
      throw const RepositoryException('Tutar 0\'dan büyük ve geçerli olmalıdır.');
    }
    if (targetAptId.isEmpty) {
      throw const RepositoryException('Hedef daire bilgisi boş olamaz.');
    }
    if (model.createdBy.trim().isEmpty) {
      throw const RepositoryException('Oluşturan kullanıcı bilgisi boş olamaz.');
    }
    final payload = Map<String, dynamic>.from(model.toMap())
      ..['siteId'] = siteId
      ..['title'] = title
      ..['targetApartmentId'] = targetAptId
      ..['status'] = 'open';
    final ref = await _firestore.collection('extra_charges').add(payload);
    return ref.id;
  }

  Future<void> cancelExtraCharge(String chargeId) async {
    final trimmed = chargeId.trim();
    if (trimmed.isEmpty) return;
    await _firestore.collection('extra_charges').doc(trimmed).update({
      'status': 'cancelled',
    });
  }

  Future<void> submitExtraChargePayment(PaymentModel model) async {
    final siteId = model.siteId.trim();
    final extraId = model.extraChargeId?.trim() ?? '';
    final aptId = model.apartmentId.trim();
    if (siteId.isEmpty) {
      throw const RepositoryException('Site bilgisi boş olamaz.');
    }
    if (extraId.isEmpty) {
      throw const RepositoryException('Ek ödeme istemi bulunamadı.');
    }
    if (aptId.isEmpty) {
      throw const RepositoryException('Daire bilgisi boş olamaz.');
    }
    if (!model.amount.isFinite || model.amount <= 0 || model.amount > 10000000) {
      throw const RepositoryException('Ödeme tutarı 0\'dan büyük olmalıdır.');
    }

    final chargeSnap =
        await _firestore.collection('extra_charges').doc(extraId).get();
    final chargeData = chargeSnap.data();
    if (!chargeSnap.exists || chargeData == null) {
      throw const RepositoryException('Ek ödeme istemi bulunamadı.');
    }
    if ((chargeData['siteId'] as String? ?? '').trim() != siteId) {
      throw const RepositoryException('Ek ödeme istemi bu siteye ait değil.');
    }
    if ((chargeData['status'] as String? ?? 'open') != 'open') {
      throw const RepositoryException('Bu ek ödeme istemi iptal edilmiş.');
    }
    final targetApt = (chargeData['targetApartmentId'] as String? ?? 'all').trim();
    if (targetApt != 'all' && targetApt != aptId) {
      throw const RepositoryException('Bu ek ödeme istemi dairenize tanımlı değil.');
    }

    final payload = Map<String, dynamic>.from(model.toMap())
      ..['siteId'] = siteId
      ..['duesId'] = ''
      ..['chargeType'] = 'extra'
      ..['extraChargeId'] = extraId;
    await _firestore.collection('payments').add(payload);
  }
}
