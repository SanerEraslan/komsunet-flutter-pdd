// P-12.2 – FinanceCalculator gelir, gider, net bakiye ve kalan borç testleri
import 'package:flutter_test/flutter_test.dart';
import 'package:komsunet/core/utils/finance_calculator.dart';
import 'package:komsunet/models/dues_definition_model.dart';
import 'package:komsunet/models/expense_model.dart';
import 'package:komsunet/models/payment_model.dart';

void main() {
  final now = DateTime(2026, 12, 21);

  final samplePayments = <PaymentModel>[
    PaymentModel(id: 'p1', siteId: 's1', duesId: 'd1', apartmentId: 'a1', userId: 'u1', amount: 1000.0, status: 'approved', paidAt: now),
    PaymentModel(id: 'p2', siteId: 's1', duesId: 'd2', apartmentId: 'a1', userId: 'u1', amount: 500.0, status: 'pending', paidAt: now),
    PaymentModel(id: 'p3', siteId: 's1', duesId: 'd1', apartmentId: 'a2', userId: 'u2', amount: 1000.0, status: 'approved', paidAt: now),
    PaymentModel(id: 'p4', siteId: 's1', duesId: 'd1', apartmentId: 'a3', userId: 'u3', amount: 750.0, status: 'rejected', paidAt: now),
  ];

  final sampleExpenses = <ExpenseModel>[
    ExpenseModel(id: 'e1', siteId: 's1', title: 'Elektrik', category: 'Elektrik / Su', amount: 600.0, expenseDate: now, createdBy: 'admin1', createdAt: now),
    ExpenseModel(id: 'e2', siteId: 's1', title: 'Temizlik', category: 'Temizlik', amount: 250.5, expenseDate: now, createdBy: 'admin1', createdAt: now),
  ];

  final sampleDues = <DuesDefinitionModel>[
    DuesDefinitionModel(id: 'd1', siteId: 's1', title: 'Kasım Aidatı', amount: 1000.0, periodMonth: 11, periodYear: 2026, dueDate: now, createdBy: 'admin1', createdAt: now),
    DuesDefinitionModel(id: 'd2', siteId: 's1', title: 'Aralık Aidatı', amount: 1200.0, periodMonth: 12, periodYear: 2026, dueDate: now, createdBy: 'admin1', createdAt: now),
  ];

  group('FinanceCalculator', () {
    test('totalIncome sadece approved ödemeleri toplamalı', () {
      expect(FinanceCalculator.totalIncome(samplePayments), 2000.0);
    });
    test('totalExpense tüm giderleri toplamalı', () {
      expect(FinanceCalculator.totalExpense(sampleExpenses), 850.5);
    });
    test('netBalance = onaylı gelir - gider', () {
      expect(FinanceCalculator.netBalance(samplePayments, sampleExpenses), 1149.5);
    });
    test('remainingDebt bekleyen ödemeyi düşmeden kalan borcu hesaplamalı', () {
      final apt1Payments = samplePayments.where((p) => p.apartmentId == 'a1').toList();
      expect(FinanceCalculator.remainingDebt(sampleDues, apt1Payments), 1200.0);
    });
  });
}
