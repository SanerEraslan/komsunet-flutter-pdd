import 'package:flutter_test/flutter_test.dart';
import 'package:komsunet/core/utils/finance_calculator.dart';
import 'package:komsunet/models/dues_definition_model.dart';
import 'package:komsunet/models/extra_charge_model.dart';
import 'package:komsunet/models/payment_model.dart';

void main() {
  final now = DateTime(2026, 12, 29);

  DuesDefinitionModel makeDues() => DuesDefinitionModel(
        id: 's1_2026_12',
        siteId: 's1',
        title: 'Aralik 2026 Aidati',
        amount: 1000.0,
        periodMonth: 12,
        periodYear: 2026,
        dueDate: DateTime(2026, 12, 31),
        createdBy: 'admin1',
        createdAt: now,
      );

  ExtraChargeModel makeExtra({
    String id = 'ec1',
    String target = 'a1',
    double amount = 450.0,
    String status = 'open',
  }) =>
      ExtraChargeModel(
        id: id,
        siteId: 's1',
        title: 'Asansor ariza payi',
        category: 'repair',
        amount: amount,
        dueDate: DateTime(2027, 1, 10),
        targetApartmentId: target,
        status: status,
        createdBy: 'admin1',
        createdAt: now,
      );

  test('PaymentModel defaults chargeType to dues for legacy documents', () {
    final legacy = PaymentModel.fromMap({
      'siteId': 's1',
      'duesId': 's1_2026_12',
      'apartmentId': 'a1',
      'userId': 'u1',
      'amount': 1000,
      'status': 'approved',
    }, 'p_legacy');

    expect(legacy.chargeType, 'dues');
    expect(legacy.isExtraCharge, isFalse);
    expect(legacy.extraChargeId, isNull);
  });

  test('ExtraChargeModel round-trips toMap/fromMap and labels category', () {
    final model = makeExtra(target: 'all');
    final roundTrip = ExtraChargeModel.fromMap(model.toMap(), model.id);

    expect(roundTrip.isSiteWide, isTrue);
    expect(roundTrip.targetsApartment('a2'), isTrue);
    expect(roundTrip.categoryDisplayName, 'Arıza / Onarım');
    expect(roundTrip.amount, 450.0);
  });

  test('Extra charge payments do not reduce monthly dues remainingDebt', () {
    final dues = [makeDues()];
    final payments = [
      PaymentModel(
        id: 'p_extra',
        siteId: 's1',
        duesId: '',
        apartmentId: 'a1',
        userId: 'u1',
        amount: 450.0,
        status: 'approved',
        paidAt: now,
        chargeType: 'extra',
        extraChargeId: 'ec1',
      ),
    ];

    expect(FinanceCalculator.remainingDebt(dues, payments), 1000.0);
    expect(FinanceCalculator.duesStatus(dues.first, payments, apartmentId: 'a1'), 'unpaid');
    expect(FinanceCalculator.totalIncome(payments), 450.0);
  });

  test('Extra charge status, partial payments and totalExtraDebt work properly', () {
    final charges = [
      makeExtra(id: 'ec1', target: 'a1', amount: 450.0),
      makeExtra(id: 'ec2', target: 'a2', amount: 300.0),
      makeExtra(id: 'ec3', target: 'all', amount: 200.0),
      makeExtra(id: 'ec4', target: 'a1', amount: 500.0, status: 'cancelled'),
    ];
    final payments = [
      PaymentModel(
        id: 'p1',
        siteId: 's1',
        duesId: '',
        apartmentId: 'a1',
        userId: 'u1',
        amount: 200.0,
        status: 'approved',
        paidAt: now,
        chargeType: 'extra',
        extraChargeId: 'ec1',
      ),
      PaymentModel(
        id: 'p2',
        siteId: 's1',
        duesId: '',
        apartmentId: 'a1',
        userId: 'u1',
        amount: 250.0,
        status: 'pending',
        paidAt: now,
        chargeType: 'extra',
        extraChargeId: 'ec1',
      ),
    ];

    expect(FinanceCalculator.remainingForExtraCharge(charges[0], payments, apartmentId: 'a1'), 250.0);
    expect(FinanceCalculator.extraChargeStatus(charges[0], payments, apartmentId: 'a1'), 'pending');
    expect(FinanceCalculator.extraChargeStatus(charges[3], payments, apartmentId: 'a1'), 'cancelled');
    // a1 icin ec1 kalan (250) + ec3 (200) = 450 (ec2 baska daire, ec4 iptal)
    expect(FinanceCalculator.totalExtraDebt(charges, payments, apartmentId: 'a1'), 450.0);
  });
}
