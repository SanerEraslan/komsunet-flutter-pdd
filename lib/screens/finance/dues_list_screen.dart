// P-9.1 – Aidat listesi, filtreli özet, tahsilat ilerlemesi, bağımsız dönemli aidat tanımlama ve bildirim
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/date_formatter.dart';
import '../../core/utils/finance_calculator.dart';
import '../../core/utils/validators.dart';
import '../../models/apartment_model.dart';
import '../../models/dues_definition_model.dart';
import '../../models/payment_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';
import 'extra_charges_screen.dart';
import 'finance_report_screen.dart';
import 'payment_submit_screen.dart';

class DuesListScreen extends StatefulWidget {
  const DuesListScreen({super.key});

  @override
  State<DuesListScreen> createState() => _DuesListScreenState();
}

class _DuesListScreenState extends State<DuesListScreen> {
  static const double _amountEpsilon = 0.009;
  String _selectedFilter = 'all';
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  bool _isOverdue(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return dueDay.isBefore(today);
  }

  Future<void> _loadData({bool force = false}) async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null || user.siteId.isEmpty) return;

    final hasApartment =
        user.apartmentId != null && user.apartmentId!.isNotEmpty;
    if (authRepo.isResident && !hasApartment) return;

    final repo = appState.financeRepository;
    final hasCachedFinance = repo.dues.isNotEmpty ||
        repo.payments.isNotEmpty ||
        repo.expenses.isNotEmpty;
    final needsAdminApartments =
        authRepo.isAdmin && appState.adminRepository.apartments.isEmpty;
    if (!force && !needsAdminApartments && (repo.isLoading || hasCachedFinance)) {
      return;
    }

    if (force) setState(() => _isRefreshing = true);
    final apartmentFilter = authRepo.isResident ? user.apartmentId : null;
    try {
      await Future.wait([
        if (force || (!repo.isLoading && !hasCachedFinance))
          repo.loadAll(user.siteId, apartmentId: apartmentFilter),
        if (authRepo.isAdmin && (force || needsAdminApartments))
          appState.adminRepository.loadApartments(user.siteId),
      ]);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Aidat bilgileri yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted && force) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _showCreateDuesDialog() async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null || user.siteId.isEmpty) return;

    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateDuesDialog(
        existingDues: appState.financeRepository.dues,
      ),
    );
    if (created == true && mounted) {
      showMessage(context, 'Aidat tanımı oluşturuldu.');
    }
  }

  void _openPaymentScreen(
    BuildContext context, {
    DuesDefinitionModel? dues,
    PaymentModel? rejectedPayment,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentSubmitScreen(
          dues: dues,
          rejectedPayment: rejectedPayment,
        ),
      ),
    );
  }

  Widget _buildRefreshableEmpty({
    required IconData icon,
    required String message,
    Widget? action,
  }) {
    return RefreshIndicator(
      onRefresh: () => _loadData(force: true),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyState(icon: icon, message: message),
                    if (action != null) ...[
                      const SizedBox(height: 8),
                      action,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final financeRepo = appState.financeRepository;
    final user = authRepo.currentUser;
    final isAdmin = authRepo.isAdmin;
    final apartmentId = user?.apartmentId;
    final hasApartment = apartmentId != null && apartmentId.isNotEmpty;
    final apartments = appState.adminRepository.apartments;

    final pendingPaymentsTotal = isAdmin
        ? financeRepo.payments.where((p) => p.isPending).length
        : 0;

    final sortedDues = List<DuesDefinitionModel>.from(financeRepo.dues)
      ..sort((a, b) {
        final yearCmp = b.periodYear.compareTo(a.periodYear);
        if (yearCmp != 0) return yearCmp;
        final monthCmp = b.periodMonth.compareTo(a.periodMonth);
        if (monthCmp != 0) return monthCmp;
        return b.dueDate.compareTo(a.dueDate);
      });

    final validFilters = isAdmin
        ? const ['all', 'pending', 'overdue', 'current']
        : const ['all', 'unpaid', 'pending', 'approved'];
    final activeFilter =
        validFilters.contains(_selectedFilter) ? _selectedFilter : 'all';

    bool matchesFilter(DuesDefinitionModel dues, String filter) {
      if (filter == 'all') return true;
      if (isAdmin) {
        final hasPending =
            financeRepo.payments.any((p) => p.duesId == dues.id && p.isPending);
        final overdue = _isOverdue(dues.dueDate);
        switch (filter) {
          case 'pending':
            return hasPending;
          case 'overdue':
            return overdue;
          case 'current':
            return !overdue;
          default:
            return true;
        }
      } else {
        final status =
            hasApartment ? financeRepo.duesStatus(dues, apartmentId) : 'unpaid';
        switch (filter) {
          case 'unpaid':
            return status == 'unpaid' || status == 'rejected';
          case 'pending':
            return status == 'pending';
          case 'approved':
            return status == 'approved';
          default:
            return true;
        }
      }
    }

    final filteredDues =
        sortedDues.where((d) => matchesFilter(d, activeFilter)).toList();

    final showBlockingLoading =
        financeRepo.isLoading && financeRepo.dues.isEmpty;
    final showBlockingError =
        financeRepo.error != null && financeRepo.dues.isEmpty;

    final filterSpecs = isAdmin
        ? const [
            (key: 'all', label: 'Tümü'),
            (key: 'pending', label: 'Onay Bekleyen'),
            (key: 'overdue', label: 'Süresi Geçen'),
            (key: 'current', label: 'Güncel'),
          ]
        : const [
            (key: 'all', label: 'Tümü'),
            (key: 'unpaid', label: 'Ödenmedi'),
            (key: 'pending', label: 'Onayda'),
            (key: 'approved', label: 'Ödendi'),
          ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aidatlar'),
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
          IconButton(
            tooltip: 'Finans Raporu',
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const FinanceReportScreen(),
              ),
            ),
          ),
          IconButton(
            key: const Key('open_extra_charges_button'),
            tooltip: 'Ek Ödemeler / Arıza İstemleri',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ExtraChargesScreen(),
              ),
            ),
          ),
          if (isAdmin)
            IconButton(
              tooltip: 'Ödeme Onayları',
              icon: Badge(
                isLabelVisible: pendingPaymentsTotal > 0,
                label: Text(
                  pendingPaymentsTotal > 99 ? '99+' : '$pendingPaymentsTotal',
                ),
                child: const Icon(Icons.fact_check_outlined),
              ),
              onPressed: () => _openPaymentScreen(context),
            ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              heroTag: 'create_dues_fab',
              key: const Key('create_dues_fab'),
              onPressed: _showCreateDuesDialog,
              icon: const Icon(Icons.add),
              label: const Text('Aidat Tanımla'),
            )
          : null,
      body: showBlockingLoading
          ? const LoadingView(message: 'Aidat bilgileri yükleniyor...')
          : showBlockingError
              ? ErrorView(
                  message: financeRepo.error!,
                  onRetry: () => _loadData(force: true),
                )
              : Column(
                  children: [
                    if (authRepo.isResident && !hasApartment)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Card(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: ListTile(
                            leading: Icon(
                              Icons.info_outline,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                            title: Text(
                              'Daire Ataması Bekleniyor',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                              ),
                            ),
                            subtitle: Text(
                              'Aidat borçlarınızı ve ödeme durumunuzu görebilmek için yöneticinin hesabınıza daire ataması gerekiyor.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (sortedDues.isNotEmpty) ...[
                      _buildSummaryBanner(
                        context,
                        isAdmin: isAdmin,
                        apartmentId: apartmentId,
                        hasApartment: hasApartment,
                        sortedDues: sortedDues,
                        pendingPaymentsTotal: pendingPaymentsTotal,
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                        child: Row(
                          children: filterSpecs.map((spec) {
                            final count = sortedDues
                                .where((d) => matchesFilter(d, spec.key))
                                .length;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  count > 0
                                      ? '${spec.label} ($count)'
                                      : spec.label,
                                ),
                                selected: activeFilter == spec.key,
                                onSelected: (_) =>
                                    setState(() => _selectedFilter = spec.key),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    Expanded(
                      child: sortedDues.isEmpty
                          ? _buildRefreshableEmpty(
                              icon: Icons.receipt_long_outlined,
                              message:
                                  'Henüz tanımlanmış bir aidat bulunmuyor.',
                            )
                          : filteredDues.isEmpty
                              ? _buildRefreshableEmpty(
                                  icon: Icons.filter_alt_off_outlined,
                                  message:
                                      'Seçilen filtreye uygun aidat bulunmuyor.',
                                  action: TextButton(
                                    onPressed: () =>
                                        setState(() => _selectedFilter = 'all'),
                                    child: const Text('Tümünü Göster'),
                                  ),
                                )
                              : RefreshIndicator(
                                  onRefresh: () => _loadData(force: true),
                                  child: ListView.builder(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: EdgeInsets.fromLTRB(
                                      16,
                                      8,
                                      16,
                                      isAdmin ? 96 : 16,
                                    ),
                                    itemCount: filteredDues.length,
                                    itemBuilder: (context, index) {
                                      final dues = filteredDues[index];
                                      if (isAdmin) {
                                        return _buildAdminDuesCard(
                                          context,
                                          dues,
                                          financeRepo.payments,
                                          apartments,
                                        );
                                      }
                                      return _buildResidentDuesCard(
                                        context,
                                        dues,
                                        apartmentId,
                                      );
                                    },
                                  ),
                                ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildSummaryBanner(
    BuildContext context, {
    required bool isAdmin,
    required String? apartmentId,
    required bool hasApartment,
    required List<DuesDefinitionModel> sortedDues,
    required int pendingPaymentsTotal,
  }) {
    final financeRepo = AppScope.of(context).financeRepository;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (isAdmin) {
      final netBalance = financeRepo.netBalance;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Card(
          color: pendingPaymentsTotal > 0
              ? colorScheme.secondaryContainer
              : colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Net Site Bakiyesi',
                      style: textTheme.labelSmall?.copyWith(
                        color: pendingPaymentsTotal > 0
                            ? colorScheme.onSecondaryContainer
                            : colorScheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      DateFormatter.formatCurrency(netBalance),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: pendingPaymentsTotal > 0
                            ? colorScheme.onSecondaryContainer
                            : colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
                if (pendingPaymentsTotal > 0)
                  FilledButton.tonalIcon(
                    onPressed: () => _openPaymentScreen(context),
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: Text('$pendingPaymentsTotal Ödeme Onay Bekliyor'),
                  )
                else
                  Text(
                    'Toplam ${sortedDues.length} dönem tanımlı',
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!hasApartment) return const SizedBox.shrink();

    final totalDebt = financeRepo.remainingDebtForApartment(apartmentId!);
    final extraDebt = financeRepo.extraDebtForApartment(apartmentId);
    final overdueCount = sortedDues.where((d) {
      final remaining = financeRepo.remainingForDues(d, apartmentId);
      final status = financeRepo.duesStatus(d, apartmentId);
      return remaining > _amountEpsilon &&
          status != 'pending' &&
          _isOverdue(d.dueDate);
    }).length;

    final hasDebt = totalDebt > _amountEpsilon;
    final containerColor = hasDebt
        ? colorScheme.errorContainer
        : colorScheme.primaryContainer;
    final foregroundColor = hasDebt
        ? colorScheme.onErrorContainer
        : colorScheme.onPrimaryContainer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        color: containerColor,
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
                    'Kalan Aidat Borcunuz',
                    style: textTheme.labelSmall?.copyWith(
                      color: foregroundColor,
                    ),
                  ),
                  Text(
                    DateFormatter.formatCurrency(totalDebt),
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: foregroundColor,
                    ),
                  ),
                  if (extraDebt > _amountEpsilon) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Ek Ödeme / Arıza: ${DateFormatter.formatCurrency(extraDebt)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: foregroundColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              if (overdueCount > 0)
                Text(
                  '$overdueCount gecikmiş aidat',
                  style: textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: foregroundColor,
                  ),
                )
              else if (totalDebt <= _amountEpsilon)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: foregroundColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Borcunuz bulunmuyor',
                      style: textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: foregroundColor,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminDuesCard(
    BuildContext context,
    DuesDefinitionModel dues,
    List<PaymentModel> allPayments,
    List<ApartmentModel> apartments,
  ) {
    final financeRepo = AppScope.of(context).financeRepository;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final duesPayments = allPayments.where((p) => p.duesId == dues.id).toList();
    final pendingCount = duesPayments.where((p) => p.isPending).length;
    final approvedCount = duesPayments.where((p) => p.isApproved).length;
    final rejectedCount = duesPayments.where((p) => p.isRejected).length;
    final overdue = _isOverdue(dues.dueDate);

    var collectedAmount = 0.0;
    for (final p in duesPayments) {
      if (p.isApproved) collectedAmount += p.amount;
    }

    var cappedCollected = 0.0;
    var fullyPaidApartments = 0;
    final totalApartments = apartments.length;
    if (totalApartments > 0 && dues.amount > 0) {
      for (final apt in apartments) {
        final paidForApt = FinanceCalculator.paidAmountForDues(
          duesPayments,
          dues.id,
          apartmentId: apt.id,
        );
        cappedCollected += paidForApt.clamp(0.0, dues.amount).toDouble();
        if (financeRepo.remainingForDues(dues, apt.id) <= _amountEpsilon) {
          fullyPaidApartments++;
        }
      }
    }

    final expectedTotal = totalApartments > 0 ? dues.amount * totalApartments : 0.0;
    final collectionRatio = expectedTotal > 0
        ? (cappedCollected / expectedTotal).clamp(0.0, 1.0)
        : 0.0;
    final periodLabel =
        '${dues.periodMonth.toString().padLeft(2, '0')}/${dues.periodYear}';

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
                    dues.title,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  label: periodLabel,
                  color: Colors.indigo,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Tutar: ${DateFormatter.formatCurrency(dues.amount)}'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Son Ödeme: ${DateFormatter.formatDate(dues.dueDate)}',
                  style: overdue && (totalApartments == 0 || fullyPaidApartments < totalApartments)
                      ? TextStyle(color: colorScheme.error)
                      : null,
                ),
                if (overdue && (totalApartments == 0 || fullyPaidApartments < totalApartments))
                  const StatusChip(label: 'Süresi Geçti', color: Colors.red),
              ],
            ),
            if (dues.description != null &&
                dues.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                dues.description!.trim(),
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (totalApartments > 0 && expectedTotal > 0) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Tahsilat: ${DateFormatter.formatCurrency(collectedAmount)} / ${DateFormatter.formatCurrency(expectedTotal)}',
                      style: textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '$fullyPaidApartments/$totalApartments daire',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: collectionRatio,
                  minHeight: 8,
                  color: fullyPaidApartments >= totalApartments
                      ? Colors.green
                      : colorScheme.primary,
                ),
              ),
            ],
            const Divider(height: 20),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  'Ödemeler: $approvedCount onaylı • $pendingCount bekliyor • $rejectedCount reddedildi',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (pendingCount > 0)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _openPaymentScreen(context),
                    icon: const Icon(Icons.fact_check_outlined, size: 16),
                    label: Text('İncele ($pendingCount)'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResidentDuesCard(
    BuildContext context,
    DuesDefinitionModel dues,
    String? apartmentId,
  ) {
    final financeRepo = AppScope.of(context).financeRepository;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final hasApartment = apartmentId != null && apartmentId.isNotEmpty;

    final status =
        hasApartment ? financeRepo.duesStatus(dues, apartmentId) : 'unpaid';
    final latestPayment = hasApartment
        ? financeRepo.latestPaymentForDues(dues.id, apartmentId: apartmentId)
        : null;
    final paidAmount = hasApartment
        ? FinanceCalculator.paidAmountForDues(
            financeRepo.payments,
            dues.id,
            apartmentId: apartmentId,
          )
        : 0.0;
    final remaining = hasApartment
        ? financeRepo.remainingForDues(dues, apartmentId)
        : dues.amount;
    final rejectedCount = hasApartment
        ? financeRepo.payments
            .where(
              (p) =>
                  p.duesId == dues.id &&
                  p.apartmentId == apartmentId &&
                  p.isRejected,
            )
            .length
        : 0;
    final overdue = remaining > _amountEpsilon &&
        status != 'pending' &&
        _isOverdue(dues.dueDate);
    final periodLabel =
        '${dues.periodMonth.toString().padLeft(2, '0')}/${dues.periodYear}';

    final Widget chip;
    switch (status) {
      case 'approved':
        chip = const StatusChip(label: 'Ödendi', color: Colors.green);
        break;
      case 'pending':
        chip = const StatusChip(label: 'Onayda', color: Colors.orange);
        break;
      case 'rejected':
        chip = const StatusChip(label: 'Reddedildi', color: Colors.red);
        break;
      default:
        chip = paidAmount > 0
            ? const StatusChip(label: 'Kısmi Ödeme', color: Colors.blue)
            : overdue
                ? const StatusChip(label: 'Gecikti', color: Colors.red)
                : const StatusChip(label: 'Ödenmedi', color: Colors.grey);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: overdue
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.red.withValues(alpha: 0.45)),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dues.title,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Dönem: $periodLabel',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                chip,
              ],
            ),
            const SizedBox(height: 8),
            Text('Tutar: ${DateFormatter.formatCurrency(dues.amount)}'),
            Text(
              'Son Ödeme: ${DateFormatter.formatDate(dues.dueDate)}'
              '${overdue ? ' (Süresi geçti)' : ''}',
              style: overdue ? TextStyle(color: colorScheme.error) : null,
            ),
            if (paidAmount > _amountEpsilon && remaining > _amountEpsilon) ...[
              const SizedBox(height: 6),
              Text(
                'Ödenen: ${DateFormatter.formatCurrency(paidAmount)} • Kalan: ${DateFormatter.formatCurrency(remaining)}',
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.primary,
                ),
              ),
              if (dues.amount > 0) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (paidAmount / dues.amount).clamp(0.0, 1.0),
                    minHeight: 6,
                  ),
                ),
              ],
            ],
            if (dues.description != null &&
                dues.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                dues.description!.trim(),
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (status == 'approved' && latestPayment != null) ...[
              const SizedBox(height: 6),
              Text(
                'Onaylı ödeme: ${DateFormatter.formatCurrency(paidAmount > 0 ? paidAmount : latestPayment.amount)} • ${DateFormatter.formatDate(latestPayment.paidAt)}',
                style: textTheme.bodySmall?.copyWith(
                  color: Colors.green,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (status == 'pending' && latestPayment != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${DateFormatter.formatCurrency(latestPayment.amount)} tutarındaki'
                  '${latestPayment.previousPaymentId != null ? ' yeniden gönderilen' : ''} '
                  'ödeme bildiriminiz (${DateFormatter.formatDateTime(latestPayment.paidAt)}) yönetici onayında.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
            if (status == 'rejected' && latestPayment != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Son ödeme bildiriminiz reddedildi (${DateFormatter.formatCurrency(latestPayment.amount)} • ${DateFormatter.formatDate(latestPayment.paidAt)}).',
                      style: textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                    if (latestPayment.adminNote != null &&
                        latestPayment.adminNote!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Red Nedeni: ${latestPayment.adminNote!.trim()}',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                    if (rejectedCount > 1) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Toplam reddedilen bildirim: $rejectedCount',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!hasApartment && remaining > _amountEpsilon) ...[
              const SizedBox(height: 8),
              Text(
                'Hesabınıza atanmış bir daire bulunmadığı için ödeme bildirimi yapamazsınız.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ],
            if (hasApartment && (status == 'rejected' || status == 'unpaid')) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (status == 'rejected' && latestPayment != null)
                    FilledButton.icon(
                      key: Key('resubmit_dues_button_${dues.id}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => _openPaymentScreen(
                        context,
                        dues: dues,
                        rejectedPayment: latestPayment,
                      ),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Tekrar Ödeme Bildir'),
                    )
                  else
                    FilledButton.icon(
                      key: Key('pay_dues_button_${dues.id}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => _openPaymentScreen(context, dues: dues),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: Text(paidAmount > 0 ? 'Kalanı Öde' : 'Öde'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateDuesDialog extends StatefulWidget {
  final List<DuesDefinitionModel> existingDues;

  const _CreateDuesDialog({required this.existingDues});

  @override
  State<_CreateDuesDialog> createState() => _CreateDuesDialogState();
}

class _CreateDuesDialogState extends State<_CreateDuesDialog> {
  static const _monthNames = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _amountController = TextEditingController();
  late int _month;
  late int _year;
  late DateTime _dueDate;
  bool _isSaving = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var defaultDue = DateTime(now.year, now.month, 25);
    if (defaultDue.isBefore(today)) {
      defaultDue = DateTime(now.year, now.month + 1, 25);
    }
    _dueDate = defaultDue;
    _month = defaultDue.month;
    _year = defaultDue.year;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    if (_isSaving) return;
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 1, 1, 1);
    final lastDate = DateTime(now.year + 2, 12, 31);
    final initial = _dueDate.isBefore(firstDate)
        ? firstDate
        : (_dueDate.isAfter(lastDate) ? lastDate : _dueDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() => _serverError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    final amount = Validators.parseAmount(_amountController.text) ?? 0.0;
    if (user == null || user.siteId.isEmpty) return;
    if (amount <= 0) {
      setState(() => _serverError = 'Tutar sıfırdan büyük olmalıdır.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final model = DuesDefinitionModel(
        id: '',
        siteId: user.siteId,
        title: _titleController.text.trim(),
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
        amount: amount,
        periodMonth: _month,
        periodYear: _year,
        dueDate: _dueDate,
        createdBy: user.id,
        createdAt: DateTime.now(),
      );
      await appState.financeRepository.createDuesDefinition(model);
      await appState.notificationRepository.notifyRoleSafe(
        siteId: user.siteId,
        targetRole: 'resident',
        title: 'Yeni Aidat Tanımlandı',
        body:
            '${model.title} • Tutar: ${DateFormatter.formatCurrency(model.amount)} • Son ödeme: ${DateFormatter.formatDate(model.dueDate)}',
        type: 'dues',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        final msg = e.toString().trim();
        setState(() {
          _isSaving = false;
          _serverError = msg.startsWith('Exception: ') ? msg.substring(11) : msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final years = List<int>.generate(4, (i) => now.year - 1 + i);
    if (!years.contains(_year)) years.add(_year);
    years.sort();

    final samePeriodCount = widget.existingDues
        .where((d) => d.periodMonth == _month && d.periodYear == _year)
        .length;

    return AlertDialog(
      title: const Text('Yeni Aidat Tanımla'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('dues_title_field'),
                controller: _titleController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Aidat Başlığı',
                  hintText: 'Örn: Aralık 2026 Aidatı',
                ),
                validator: (v) {
                  final base = Validators.requiredText(v, 'Başlık');
                  if (base != null) return base;
                  final normalized = v!.trim().toLowerCase();
                  final duplicate = widget.existingDues.any(
                    (d) =>
                        d.periodMonth == _month &&
                        d.periodYear == _year &&
                        d.title.trim().toLowerCase() == normalized,
                  );
                  if (duplicate) {
                    return 'Bu dönem için aynı başlıkta bir aidat zaten var.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('dues_amount_field'),
                controller: _amountController,
                enabled: !_isSaving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                validator: Validators.amount,
                decoration: const InputDecoration(
                  labelText: 'Tutar (₺)',
                  hintText: 'Örn: 1250,00',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _month,
                      decoration: const InputDecoration(labelText: 'Dönem Ayı'),
                      items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(
                            _monthNames[i],
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      onChanged: _isSaving
                          ? null
                          : (v) {
                              if (v != null) setState(() => _month = v);
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _year,
                      decoration: const InputDecoration(labelText: 'Yıl'),
                      items: years
                          .map(
                            (y) => DropdownMenuItem(
                              value: y,
                              child: Text('$y'),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (v) {
                              if (v != null) setState(() => _year = v);
                            },
                    ),
                  ),
                ],
              ),
              if (samePeriodCount > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Bilgi: ${_month.toString().padLeft(2, '0')}/$_year döneminde kayıtlı $samePeriodCount aidat tanımı mevcut.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('dues_desc_field'),
                controller: _descController,
                enabled: !_isSaving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Açıklama (İsteğe bağlı)',
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Son Ödeme Tarihi'),
                subtitle: Text(DateFormatter.formatDate(_dueDate)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: _isSaving ? null : _pickDueDate,
              ),
              if (_serverError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _serverError!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('dues_save_button'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Kaydet'),
        ),
      ],
    );
  }
}