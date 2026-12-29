// Ek odeme / ariza odeme istemi yonetim ve odeme bildirim ekrani
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../core/utils/finance_calculator.dart';
import '../../models/apartment_model.dart';
import '../../models/block_model.dart';
import '../../models/extra_charge_model.dart';
import '../../models/maintenance_request_model.dart';
import '../../models/payment_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/status_chip.dart';
import 'payment_submit_screen.dart';

const double _amountEpsilon = 0.009;

double? _parseCurrencyAmount(String raw) {
  final normalized = raw.trim().replaceAll(' ', '');
  if (normalized.isEmpty) return null;
  String cleaned = normalized;
  if (cleaned.contains(',') && cleaned.contains('.')) {
    cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
  } else if (cleaned.contains(',')) {
    cleaned = cleaned.replaceAll(',', '.');
  }
  final value = double.tryParse(cleaned);
  if (value == null || !value.isFinite || value <= 0 || value > 10000000) {
    return null;
  }
  return double.parse(value.toStringAsFixed(2));
}

String _formatApartmentLabel(
  ApartmentModel apt,
  Map<String, BlockModel> blockMap,
) {
  final blockName = blockMap[apt.blockId]?.name.trim() ?? '';
  final prefix = blockName.isNotEmpty ? '$blockName • ' : '';
  return '${prefix}Daire ${apt.doorNumber} (Kat ${apt.floor})';
}

class ExtraChargesScreen extends StatefulWidget {
  final MaintenanceRequestModel? initialMaintenanceRequest;
  final bool openCreateOnStart;

  const ExtraChargesScreen({
    super.key,
    this.initialMaintenanceRequest,
    this.openCreateOnStart = false,
  });

  @override
  State<ExtraChargesScreen> createState() => _ExtraChargesScreenState();
}

class _ExtraChargesScreenState extends State<ExtraChargesScreen> {
  bool _isRefreshing = false;
  bool _didOpenInitialDialog = false;
  String _filter = 'all';
  final Set<String> _busyChargeIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadData();
      if (!mounted) return;
      final isAdmin = AppScope.read(context).authRepository.isAdmin;
      if (widget.openCreateOnStart && isAdmin && !_didOpenInitialDialog) {
        _didOpenInitialDialog = true;
        await _showCreateDialog(
          initialRequest: widget.initialMaintenanceRequest,
        );
      }
    });
  }

  Future<void> _loadData({bool force = false}) async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null || user.siteId.trim().isEmpty) return;

    if (force && mounted) setState(() => _isRefreshing = true);
    try {
      final isAdmin = appState.authRepository.isAdmin;
      final futures = <Future<void>>[
        appState.financeRepository.loadAll(
          user.siteId,
          apartmentId: isAdmin ? null : user.apartmentId,
        ),
      ];
      if (isAdmin) {
        futures.add(appState.adminRepository.loadBlocks(user.siteId));
        futures.add(appState.adminRepository.loadApartments(user.siteId));
        futures.add(appState.adminRepository.loadUsers(user.siteId));
      } else if (user.apartmentId != null &&
          user.apartmentId!.trim().isNotEmpty) {
        futures.add(
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim()),
        );
      }
      await Future.wait(futures);
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    } finally {
      if (force && mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _showCreateDialog({
    MaintenanceRequestModel? initialRequest,
  }) async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null || !appState.authRepository.isAdmin) return;

    final created = await showDialog<ExtraChargeModel>(
      context: context,
      builder: (_) => _CreateExtraChargeDialog(
        siteId: user.siteId,
        createdBy: user.id,
        apartments: appState.adminRepository.apartments,
        blocks: appState.adminRepository.blocks,
        requests: appState.maintenanceRepository.requests,
        initialRequest: initialRequest,
      ),
    );
    if (created == null || !mounted) return;

    try {
      await appState.financeRepository.createExtraCharge(created);
      if (!mounted) return;
      final amountText = DateFormatter.formatCurrency(created.amount);
      final bodyText =
          '${created.title} • ${created.categoryDisplayName} • Tutar: $amountText • Son ödeme: ${DateFormatter.formatDate(created.dueDate)}';
      if (created.isSiteWide) {
        await appState.notificationRepository.notifyRoleSafe(
          siteId: created.siteId,
          targetRole: 'resident',
          title: 'Yeni Ek Ödeme İstemi',
          body: bodyText,
            type: 'dues',
        );
      } else {
        final targetUsers = appState.adminRepository.users
            .where((u) => u.apartmentId == created.targetApartmentId)
            .toList();
        for (final targetUser in targetUsers) {
          await appState.notificationRepository.notifyUserSafe(
            siteId: created.siteId,
            userId: targetUser.id,
            title: 'Yeni Ek Ödeme İstemi',
            body: bodyText,
            type: 'dues',
          );
        }
      }
      if (mounted) {
        showMessage(context, 'Ek ödeme istemi oluşturuldu.');
      }
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    }
  }

  Future<void> _confirmCancelCharge(ExtraChargeModel charge) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Ek Ödeme İstemini İptal Et',
      message:
          '"${charge.title}" başlıklı ek ödeme istemi iptal edilecek. Bu işlem geri alınamaz. Devam edilsin mi?',
      confirmText: 'İptal Et',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyChargeIds.add(charge.id));
    try {
      await AppScope.read(context).financeRepository.cancelExtraCharge(charge.id);
      if (mounted) {
        showMessage(context, 'Ek ödeme istemi iptal edildi.');
      }
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyChargeIds.remove(charge.id));
    }
  }

  PaymentModel? _latestRejectedPayment(
    List<PaymentModel> payments,
    String chargeId,
    String apartmentId,
  ) {
    final rejected = payments
        .where(
          (p) =>
              p.isExtraCharge &&
              p.extraChargeId == chargeId &&
              p.apartmentId == apartmentId &&
              p.isRejected,
        )
        .toList();
    if (rejected.isEmpty) return null;
    rejected.sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return rejected.first;
  }

  Future<void> _showSubmitPaymentDialog(
    ExtraChargeModel charge,
    double remainingAmount, {
    PaymentModel? rejectedPayment,
  }) async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    final aptId = user?.apartmentId?.trim() ?? '';
    if (user == null || aptId.isEmpty) return;

    final amount = await showDialog<double>(
      context: context,
      builder: (_) => _SubmitExtraPaymentDialog(
        charge: charge,
        remainingAmount: remainingAmount,
        isResubmit: rejectedPayment != null,
      ),
    );
    if (amount == null || !mounted) return;

    setState(() => _busyChargeIds.add(charge.id));
    try {
      final payment = PaymentModel(
        id: '',
        siteId: user.siteId,
        duesId: '',
        apartmentId: aptId,
        userId: user.id,
        amount: amount,
        status: 'pending',
        paidAt: DateTime.now(),
        previousPaymentId: rejectedPayment?.id,
        chargeType: 'extra',
        extraChargeId: charge.id,
      );
      await appState.financeRepository.submitExtraChargePayment(payment);
      if (mounted) {
        showMessage(
          context,
          rejectedPayment != null
              ? 'Ek ödeme bildiriminiz yeniden yönetici onayına gönderildi.'
              : 'Ek ödeme bildiriminiz yönetici onayına gönderildi.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyChargeIds.remove(charge.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final financeRepo = appState.financeRepository;
    final user = authRepo.currentUser;
    final isAdmin = authRepo.isAdmin;
    final aptId = user?.apartmentId?.trim() ?? '';
    final hasApartment = aptId.isNotEmpty;
    final payments = financeRepo.payments;

    final allCharges = isAdmin
        ? financeRepo.extraCharges
        : financeRepo.extraCharges
            .where((c) => c.targetsApartment(aptId))
            .toList();

    final filterOptions = isAdmin
        ? const [
            (key: 'all', label: 'Tümü'),
            (key: 'open', label: 'Açık'),
            (key: 'cancelled', label: 'İptal'),
          ]
        : const [
            (key: 'all', label: 'Tümü'),
            (key: 'unpaid', label: 'Ödenmedi'),
            (key: 'pending', label: 'Onayda'),
            (key: 'approved', label: 'Ödendi'),
            (key: 'cancelled', label: 'İptal'),
          ];

    final filteredCharges = allCharges.where((charge) {
      if (_filter == 'all') return true;
      if (isAdmin) return charge.status == _filter;
      final status = FinanceCalculator.extraChargeStatus(
        charge,
        payments,
        apartmentId: hasApartment ? aptId : null,
      );
      return status == _filter;
    }).toList();

    final pendingExtraPaymentsCount = payments
        .where((p) => p.isExtraCharge && p.isPending)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ek Ödemeler ve Arıza İstemleri'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _isRefreshing ? null : () => _loadData(force: true),
          ),
          if (isAdmin)
            IconButton(
              tooltip: 'Ödeme Onayları',
              icon: Badge(
                isLabelVisible: pendingExtraPaymentsCount > 0,
                label: Text(
                  pendingExtraPaymentsCount > 99
                      ? '99+'
                      : '$pendingExtraPaymentsCount',
                ),
                child: const Icon(Icons.fact_check_outlined),
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PaymentSubmitScreen(),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              key: const Key('create_extra_charge_fab'),
              heroTag: 'create_extra_charge_fab',
              onPressed: _showCreateDialog,
              icon: const Icon(Icons.add),
              label: const Text('Ödeme İstemi Oluştur'),
            )
          : null,
      body: Column(
        children: [
          _buildSummaryCard(
            context,
            isAdmin: isAdmin,
            hasApartment: hasApartment,
            aptId: aptId,
            charges: allCharges,
            extraIncome: financeRepo.extraChargeIncome,
            pendingExtraPaymentsCount: pendingExtraPaymentsCount,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: filterOptions.map((opt) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(opt.label),
                    selected: _filter == opt.key,
                    onSelected: (_) => setState(() => _filter = opt.key),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: financeRepo.isLoading && allCharges.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : filteredCharges.isEmpty
                    ? RefreshIndicator(
                        onRefresh: () => _loadData(force: true),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            EmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: 'Kayıt Bulunamadı',
                              message: isAdmin
                                  ? 'Arıza, hasar veya tadilat gibi aidat dışı ödemeler için yeni istem oluşturabilirsiniz.'
                                  : 'Dairenize veya tüm siteye tanımlı ek ödeme istemi bulunmuyor.',
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _loadData(force: true),
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: filteredCharges.length,
                          itemBuilder: (context, index) {
                            final charge = filteredCharges[index];
                            return _buildChargeCard(
                              context,
                              charge: charge,
                              isAdmin: isAdmin,
                              hasApartment: hasApartment,
                              aptId: aptId,
                              payments: payments,
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context, {
    required bool isAdmin,
    required bool hasApartment,
    required String aptId,
    required List<ExtraChargeModel> charges,
    required double extraIncome,
    required int pendingExtraPaymentsCount,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (isAdmin) {
      final openCount = charges.where((c) => c.isOpen).length;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Card(
          color: colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Açık Ek Ödeme İstemi',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      '$openCount kayıt',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tahsil Edilen Ek Ödeme',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      DateFormatter.formatCurrency(extraIncome),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
                if (pendingExtraPaymentsCount > 0)
                  StatusChip(
                    label: '$pendingExtraPaymentsCount onay bekliyor',
                    color: Colors.orange,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!hasApartment) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Hesabınıza henüz daire atanmadığı için yalnızca tüm siteye açık ek ödemeler listelenir.',
            ),
          ),
        ),
      );
    }

    final extraDebt = AppScope.of(context)
        .financeRepository
        .extraDebtForApartment(aptId);
    final hasDebt = extraDebt > _amountEpsilon;
    final bg = hasDebt ? colorScheme.errorContainer : colorScheme.primaryContainer;
    final fg =
        hasDebt ? colorScheme.onErrorContainer : colorScheme.onPrimaryContainer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kalan Ek Ödeme / Arıza Borcunuz',
                    style: textTheme.labelSmall?.copyWith(color: fg),
                  ),
                  Text(
                    DateFormatter.formatCurrency(extraDebt),
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: fg,
                    ),
                  ),
                ],
              ),
              Text(
                'Aylık aidat borcunuzdan ayrıdır',
                style: textTheme.bodySmall?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChargeCard(
    BuildContext context, {
    required ExtraChargeModel charge,
    required bool isAdmin,
    required bool hasApartment,
    required String aptId,
    required List<PaymentModel> payments,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isBusy = _busyChargeIds.contains(charge.id);

    final String statusLabel;
    final Color statusColor;
    double paidAmount = 0.0;
    double remainingAmount = 0.0;
    PaymentModel? rejectedPayment;

    if (isAdmin) {
      if (charge.isCancelled) {
        statusLabel = 'İptal Edildi';
        statusColor = Colors.grey;
      } else {
        statusLabel = 'Açık';
        statusColor = Colors.deepPurple;
      }
      paidAmount = FinanceCalculator.paidAmountForExtraCharge(
        payments,
        charge.id,
      );
    } else {
      final status = FinanceCalculator.extraChargeStatus(
        charge,
        payments,
        apartmentId: hasApartment ? aptId : null,
      );
      if (hasApartment) {
        paidAmount = FinanceCalculator.paidAmountForExtraCharge(
          payments,
          charge.id,
          apartmentId: aptId,
        );
        remainingAmount = FinanceCalculator.remainingForExtraCharge(
          charge,
          payments,
          apartmentId: aptId,
        );
        rejectedPayment = _latestRejectedPayment(payments, charge.id, aptId);
      }
      switch (status) {
        case 'approved':
          statusLabel = 'Ödendi';
          statusColor = Colors.green;
          break;
        case 'pending':
          statusLabel = 'Onayda';
          statusColor = Colors.orange;
          break;
        case 'cancelled':
          statusLabel = 'İptal Edildi';
          statusColor = Colors.grey;
          break;
        default:
          statusLabel = 'Ödenmedi';
          statusColor = Colors.red;
      }
    }

    final pendingCountForCharge = isAdmin
        ? payments
            .where(
              (p) =>
                  p.isExtraCharge &&
                  p.extraChargeId == charge.id &&
                  p.isPending,
            )
            .length
        : 0;

    final canResidentPay = !isAdmin &&
        hasApartment &&
        charge.isOpen &&
        remainingAmount > _amountEpsilon &&
        !FinanceCalculator.hasPendingPaymentForExtraCharge(
          payments,
          charge.id,
          apartmentId: aptId,
        );

    final targetLabel = charge.isSiteWide
        ? 'Tüm Daireler'
        : (charge.targetApartmentLabel?.trim().isNotEmpty == true
            ? charge.targetApartmentLabel!.trim()
            : 'Seçili Daire');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    charge.title,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(label: statusLabel, color: statusColor),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusChip(
                  label: charge.categoryDisplayName,
                  color: Colors.teal,
                ),
                StatusChip(
                  label: targetLabel,
                  color: Colors.indigo,
                ),
                if (pendingCountForCharge > 0)
                  StatusChip(
                    label: '$pendingCountForCharge ödeme onayda',
                    color: Colors.orange,
                  ),
              ],
            ),
            if (charge.description != null &&
                charge.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                charge.description!.trim(),
                style: textTheme.bodyMedium,
              ),
            ],
            if (charge.maintenanceRequestTitle != null &&
                charge.maintenanceRequestTitle!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.build_outlined,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'İlgili arıza: ${charge.maintenanceRequestTitle!.trim()}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(
                  'Tutar: ${DateFormatter.formatCurrency(charge.amount)}',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Son ödeme: ${DateFormatter.formatDate(charge.dueDate)}',
                  style: textTheme.bodyMedium,
                ),
                if (paidAmount > _amountEpsilon)
                  Text(
                    'Tahsil edilen: ${DateFormatter.formatCurrency(paidAmount)}',
                    style: textTheme.bodySmall?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (!isAdmin &&
                    hasApartment &&
                    charge.isOpen &&
                    remainingAmount > _amountEpsilon)
                  Text(
                    'Kalan: ${DateFormatter.formatCurrency(remainingAmount)}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (!isAdmin &&
                rejectedPayment != null &&
                rejectedPayment.adminNote != null &&
                rejectedPayment.adminNote!.trim().isNotEmpty &&
                canResidentPay) ...[
              const SizedBox(height: 8),
              Text(
                'Son red gerekçesi: ${rejectedPayment.adminNote!.trim()}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            if (isAdmin && charge.isOpen) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (pendingCountForCharge > 0)
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PaymentSubmitScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: const Text('Ödemeleri İncele'),
                    ),
                  OutlinedButton.icon(
                    onPressed: isBusy ? null : () => _confirmCancelCharge(charge),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('İptal Et'),
                  ),
                ],
              ),
            ],
            if (canResidentPay) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: isBusy
                      ? null
                      : () => _showSubmitPaymentDialog(
                            charge,
                            remainingAmount,
                            rejectedPayment: rejectedPayment,
                          ),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: Text(
                    rejectedPayment != null
                        ? 'Tekrar Ödeme Bildir'
                        : 'Ödeme Bildir',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateExtraChargeDialog extends StatefulWidget {
  final String siteId;
  final String createdBy;
  final List<ApartmentModel> apartments;
  final List<BlockModel> blocks;
  final List<MaintenanceRequestModel> requests;
  final MaintenanceRequestModel? initialRequest;

  const _CreateExtraChargeDialog({
    required this.siteId,
    required this.createdBy,
    required this.apartments,
    required this.blocks,
    required this.requests,
    this.initialRequest,
  });

  @override
  State<_CreateExtraChargeDialog> createState() =>
      _CreateExtraChargeDialogState();
}

class _CreateExtraChargeDialogState extends State<_CreateExtraChargeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  final _amountController = TextEditingController();

  late String _category;
  late String _targetApartmentId;
  late String _selectedRequestId;
  late DateTime _dueDate;

  late final Map<String, BlockModel> _blockMap;
  late final List<ApartmentModel> _uniqueApartments;
  late final List<MaintenanceRequestModel> _uniqueRequests;

  @override
  void initState() {
    super.initState();
    _blockMap = {for (final b in widget.blocks) b.id: b};

    final aptMap = <String, ApartmentModel>{};
    for (final a in widget.apartments) {
      aptMap[a.id] = a;
    }
    _uniqueApartments = aptMap.values.toList()
      ..sort((a, b) => a.doorNumber.compareTo(b.doorNumber));

    final reqMap = <String, MaintenanceRequestModel>{};
    if (widget.initialRequest != null) {
      reqMap[widget.initialRequest!.id] = widget.initialRequest!;
    }
    for (final r in widget.requests) {
      reqMap[r.id] = r;
    }
    _uniqueRequests = reqMap.values.toList();

    final initialReq = widget.initialRequest;
    _category = 'repair';
    final defaultTitle = initialReq != null
        ? 'Arıza Bedeli: ${initialReq.title}'
        : '';
    _titleController = TextEditingController(
      text: defaultTitle.length > 160
          ? defaultTitle.substring(0, 160)
          : defaultTitle,
    );
    _descController = TextEditingController(
      text: initialReq?.description ?? '',
    );
    _selectedRequestId = initialReq?.id ?? '';
    _targetApartmentId = (initialReq != null &&
            _uniqueApartments.any((a) => a.id == initialReq.apartmentId))
        ? initialReq.apartmentId
        : 'all';
    _dueDate = DateTime.now().add(const Duration(days: 15));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parseCurrencyAmount(_amountController.text);
    if (amount == null) return;

    String? targetLabel;
    if (_targetApartmentId == 'all') {
      targetLabel = 'Tüm Daireler';
    } else {
      for (final apt in _uniqueApartments) {
        if (apt.id == _targetApartmentId) {
          targetLabel = _formatApartmentLabel(apt, _blockMap);
          break;
        }
      }
    }

    String? reqId;
    String? reqTitle;
    if (_selectedRequestId.isNotEmpty) {
      for (final r in _uniqueRequests) {
        if (r.id == _selectedRequestId) {
          reqId = r.id;
          reqTitle = r.title;
          break;
        }
      }
    }

    final desc = _descController.text.trim();
    Navigator.of(context).pop(
      ExtraChargeModel(
        id: '',
        siteId: widget.siteId,
        title: _titleController.text.trim(),
        description: desc.isEmpty ? null : desc,
        category: _category,
        amount: amount,
        dueDate: _dueDate,
        targetApartmentId: _targetApartmentId,
        targetApartmentLabel: targetLabel,
        maintenanceRequestId: reqId,
        maintenanceRequestTitle: reqTitle,
        status: 'open',
        createdBy: widget.createdBy,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeTarget = (_targetApartmentId == 'all' ||
            _uniqueApartments.any((a) => a.id == _targetApartmentId))
        ? _targetApartmentId
        : 'all';
    final safeReq = (_selectedRequestId.isEmpty ||
            _uniqueRequests.any((r) => r.id == _selectedRequestId))
        ? _selectedRequestId
        : '';

    return AlertDialog(
      title: const Text('Ek Ödeme / Arıza İstemi'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    labelText: 'Kategori',
                  ),
                  items: ExtraChargeModel.categories
                      .map(
                        (cat) => DropdownMenuItem<String>(
                          value: cat,
                          child: Text(ExtraChargeModel.categoryLabel(cat)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _category = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  maxLength: 160,
                  decoration: const InputDecoration(
                    labelText: 'Başlık',
                    hintText: 'Örn. Asansör kart arızası onarım payı',
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Başlık zorunludur.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Tutar (₺)',
                    hintText: 'Örn. 450,00',
                  ),
                  validator: (val) {
                    if (_parseCurrencyAmount(val ?? '') == null) {
                      return 'Geçerli bir tutar girin.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: safeTarget,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Hedef Daire',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: 'all',
                      child: Text('Tüm Daireler'),
                    ),
                    ..._uniqueApartments.map(
                      (apt) => DropdownMenuItem<String>(
                        value: apt.id,
                        child: Text(
                          _formatApartmentLabel(apt, _blockMap),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() => _targetApartmentId = val ?? 'all');
                  },
                ),
                if (_uniqueRequests.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: safeReq,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'İlgili Arıza Talebi (Opsiyonel)',
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Bağlantı yok'),
                      ),
                      ..._uniqueRequests.map(
                        (r) => DropdownMenuItem<String>(
                          value: r.id,
                          child: Text(
                            r.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() => _selectedRequestId = val ?? '');
                    },
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama (Opsiyonel)',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDueDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(
                    'Son Ödeme: ${DateFormatter.formatDate(_dueDate)}',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Oluştur'),
        ),
      ],
    );
  }
}

class _SubmitExtraPaymentDialog extends StatefulWidget {
  final ExtraChargeModel charge;
  final double remainingAmount;
  final bool isResubmit;

  const _SubmitExtraPaymentDialog({
    required this.charge,
    required this.remainingAmount,
    required this.isResubmit,
  });

  @override
  State<_SubmitExtraPaymentDialog> createState() =>
      _SubmitExtraPaymentDialogState();
}

class _SubmitExtraPaymentDialogState extends State<_SubmitExtraPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.remainingAmount.toStringAsFixed(2).replaceAll('.', ','),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parseCurrencyAmount(_amountController.text);
    if (amount == null) return;
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isResubmit
            ? 'Ek Ödeme Bildirimini Yenile'
            : 'Ek Ödeme Bildir',
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.charge.title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Kalan tutar: ${DateFormatter.formatCurrency(widget.remainingAmount)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Ödenen Tutar (₺)',
              ),
              validator: (val) {
                final parsed = _parseCurrencyAmount(val ?? '');
                if (parsed == null) return 'Geçerli bir tutar girin.';
                if (parsed > widget.remainingAmount + _amountEpsilon) {
                  return 'Tutar kalan borçtan büyük olamaz.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Gönder'),
        ),
      ],
    );
  }
}
