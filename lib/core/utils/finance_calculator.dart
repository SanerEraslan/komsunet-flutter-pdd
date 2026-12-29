// P-3.2 – Gelir, gider, net bakiye ve aidat bazlı ödeme/yeniden bildirim hesaplamaları
import '../../models/dues_definition_model.dart';
import '../../models/extra_charge_model.dart';
import '../../models/expense_model.dart';
import '../../models/payment_model.dart';

class FinanceCalculator {
  FinanceCalculator._();

  static int _toKurus(double value) {
    if (!value.isFinite) return 0;
    return (value * 100).round();
  }

  static double _fromKurus(int kurus) => kurus == 0 ? 0.0 : kurus / 100.0;

  static double totalIncome(List<PaymentModel> payments) {
    final kurus = payments
        .where((p) => p.isApproved && p.amount.isFinite && p.amount > 0)
        .fold<int>(0, (sum, p) => sum + _toKurus(p.amount));
    return _fromKurus(kurus);
  }

  static double totalExpense(List<ExpenseModel> expenses) {
    final kurus = expenses
        .where((e) => e.amount.isFinite && e.amount > 0)
        .fold<int>(0, (sum, e) => sum + _toKurus(e.amount));
    return _fromKurus(kurus);
  }

  static double netBalance(
    List<PaymentModel> payments,
    List<ExpenseModel> expenses,
  ) {
    return _fromKurus(
      _toKurus(totalIncome(payments)) - _toKurus(totalExpense(expenses)),
    );
  }

  static double remainingDebt(
    List<DuesDefinitionModel> dues,
    List<PaymentModel> apartmentPayments,
  ) {
    final totalDuesKurus = dues
        .where((d) => d.amount.isFinite && d.amount > 0)
        .fold<int>(0, (sum, d) => sum + _toKurus(d.amount));
    final duesOnlyPayments = apartmentPayments.where((p) => !p.isExtraCharge).toList();
    final totalPaidKurus = _toKurus(totalIncome(duesOnlyPayments));
    final remainingKurus = totalDuesKurus - totalPaidKurus;
    return remainingKurus > 0 ? _fromKurus(remainingKurus) : 0.0;
  }

  static List<PaymentModel> _paymentsForDues(
    List<PaymentModel> payments,
    String duesId, {
    String? apartmentId,
  }) {
    return payments.where((p) {
      if (p.isExtraCharge) return false;
      if (p.duesId != duesId) return false;
      if (apartmentId != null && apartmentId.isNotEmpty) {
        return p.apartmentId == apartmentId;
      }
      return true;
    }).toList();
  }

  static double paidAmountForDues(
    List<PaymentModel> payments,
    String duesId, {
    String? apartmentId,
  }) {
    return totalIncome(
      _paymentsForDues(payments, duesId, apartmentId: apartmentId),
    );
  }

  static double remainingForDues(
    DuesDefinitionModel dues,
    List<PaymentModel> payments, {
    String? apartmentId,
  }) {
    final paid = paidAmountForDues(
      payments,
      dues.id,
      apartmentId: apartmentId,
    );
    final remainingKurus = _toKurus(dues.amount) - _toKurus(paid);
    return remainingKurus > 0 ? _fromKurus(remainingKurus) : 0.0;
  }

  static bool hasPendingPaymentForDues(
    List<PaymentModel> payments,
    String duesId, {
    String? apartmentId,
  }) {
    return _paymentsForDues(
      payments,
      duesId,
      apartmentId: apartmentId,
    ).any((p) => p.isPending);
  }

  static PaymentModel? latestPaymentForDues(
    List<PaymentModel> payments,
    String duesId, {
    String? apartmentId,
  }) {
    final filtered = _paymentsForDues(
      payments,
      duesId,
      apartmentId: apartmentId,
    );
    if (filtered.isEmpty) return null;
    filtered.sort((a, b) {
      final timeCompare = b.paidAt.compareTo(a.paidAt);
      if (timeCompare != 0) return timeCompare;
      return b.id.compareTo(a.id);
    });
    return filtered.first;
  }

  static bool canSubmitPaymentForDues(
    DuesDefinitionModel dues,
    List<PaymentModel> payments, {
    String? apartmentId,
  }) {
    final remaining = remainingForDues(
      dues,
      payments,
      apartmentId: apartmentId,
    );
    if (remaining <= 0) return false;
    return !hasPendingPaymentForDues(
      payments,
      dues.id,
      apartmentId: apartmentId,
    );
  }

  static String duesStatus(
    DuesDefinitionModel dues,
    List<PaymentModel> payments, {
    String? apartmentId,
  }) {
    final remaining = remainingForDues(
      dues,
      payments,
      apartmentId: apartmentId,
    );
    if (dues.amount > 0 && remaining <= 0) return 'approved';
    if (hasPendingPaymentForDues(
      payments,
      dues.id,
      apartmentId: apartmentId,
    )) {
      return 'pending';
    }
    final latest = latestPaymentForDues(
      payments,
      dues.id,
      apartmentId: apartmentId,
    );
    if (latest != null && latest.isRejected) return 'rejected';
    return 'unpaid';
  }

  static List<PaymentModel> _paymentsForExtraCharge(
    List<PaymentModel> payments,
    String extraChargeId, {
    String? apartmentId,
  }) {
    return payments.where((p) {
      if (!p.isExtraCharge) return false;
      if (p.extraChargeId != extraChargeId) return false;
      if (apartmentId != null && apartmentId.isNotEmpty) {
        return p.apartmentId == apartmentId;
      }
      return true;
    }).toList();
  }

  static double paidAmountForExtraCharge(
    List<PaymentModel> payments,
    String extraChargeId, {
    String? apartmentId,
  }) {
    return totalIncome(
      _paymentsForExtraCharge(payments, extraChargeId, apartmentId: apartmentId),
    );
  }

  static double remainingForExtraCharge(
    ExtraChargeModel charge,
    List<PaymentModel> payments, {
    String? apartmentId,
  }) {
    if (charge.isCancelled) return 0.0;
    final paid = paidAmountForExtraCharge(
      payments,
      charge.id,
      apartmentId: apartmentId,
    );
    final remainingKurus = _toKurus(charge.amount) - _toKurus(paid);
    return remainingKurus > 0 ? _fromKurus(remainingKurus) : 0.0;
  }

  static bool hasPendingPaymentForExtraCharge(
    List<PaymentModel> payments,
    String extraChargeId, {
    String? apartmentId,
  }) {
    return _paymentsForExtraCharge(
      payments,
      extraChargeId,
      apartmentId: apartmentId,
    ).any((p) => p.isPending);
  }

  static String extraChargeStatus(
    ExtraChargeModel charge,
    List<PaymentModel> payments, {
    String? apartmentId,
  }) {
    if (charge.isCancelled) return 'cancelled';
    final remaining = remainingForExtraCharge(
      charge,
      payments,
      apartmentId: apartmentId,
    );
    if (charge.amount > 0 && remaining <= 0) return 'approved';
    if (hasPendingPaymentForExtraCharge(
      payments,
      charge.id,
      apartmentId: apartmentId,
    )) {
      return 'pending';
    }
    return 'unpaid';
  }

  static double totalExtraDebt(
    List<ExtraChargeModel> charges,
    List<PaymentModel> apartmentPayments, {
    required String apartmentId,
  }) {
    int totalKurus = 0;
    for (final c in charges) {
      if (!c.isOpen || !c.targetsApartment(apartmentId)) continue;
      if (!c.amount.isFinite || c.amount <= 0) continue;
      totalKurus += _toKurus(
        remainingForExtraCharge(c, apartmentPayments, apartmentId: apartmentId),
      );
    }
    return totalKurus > 0 ? _fromKurus(totalKurus) : 0.0;
  }
}
