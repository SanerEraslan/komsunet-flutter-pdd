// P-9.3 – Gelir/Gider/Net bakiye, kategori dağılımı, tarih seçicili gider ekleme ve filtreli rapor
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/validators.dart';
import '../../models/expense_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_chip.dart';

class FinanceReportScreen extends StatefulWidget {
  const FinanceReportScreen({super.key});

  @override
  State<FinanceReportScreen> createState() => _FinanceReportScreenState();
}

class _FinanceReportScreenState extends State<FinanceReportScreen> {
  String _selectedCategory = 'Tümü';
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

  Color _categoryColor(String category) {
    switch (category) {
      case 'Bakım & Onarım':
        return Colors.orange;
      case 'Elektrik / Su':
        return Colors.blue;
      case 'Temizlik':
        return Colors.teal;
      case 'Güvenlik':
        return Colors.indigo;
      case 'Asansör':
        return Colors.deepPurple;
      case 'Diğer':
      default:
        return Colors.blueGrey;
    }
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
    if (!force &&
        (repo.isLoading ||
            repo.dues.isNotEmpty ||
            repo.payments.isNotEmpty ||
            repo.expenses.isNotEmpty)) {
      return;
    }

    if (force) setState(() => _isRefreshing = true);
    final apartmentFilter = authRepo.isResident ? user.apartmentId : null;
    try {
      await repo.loadAll(user.siteId, apartmentId: apartmentFilter);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Finans verileri yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted && force) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _showAddExpenseDialog() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddExpenseDialog(),
    );
    if (added == true && mounted) {
      showMessage(context, 'Gider kaydı eklendi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final isAdmin = appState.authRepository.isAdmin;
    final financeRepo = appState.financeRepository;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    final income = financeRepo.totalIncome;
    final duesIncome = financeRepo.duesIncome;
    final extraIncome = financeRepo.extraChargeIncome;
    final expense = financeRepo.totalExpense;
    final balance = financeRepo.netBalance;
    final maxVal =
        (income > expense ? income : expense).clamp(1.0, double.infinity);

    final sortedExpenses = List<ExpenseModel>.from(financeRepo.expenses)
      ..sort((a, b) {
        final dateCmp = b.expenseDate.compareTo(a.expenseDate);
        if (dateCmp != 0) return dateCmp;
        return b.createdAt.compareTo(a.createdAt);
      });

    final categoryTotals = <String, double>{};
    for (final e in sortedExpenses) {
      final cat = e.category.trim().isEmpty ? 'Diğer' : e.category.trim();
      categoryTotals[cat] = (categoryTotals[cat] ?? 0.0) + e.amount;
    }
    final sortedCategories = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final filterCategories = [
      'Tümü',
      ...sortedCategories.map((e) => e.key),
    ];
    final activeCategory = filterCategories.contains(_selectedCategory)
        ? _selectedCategory
        : 'Tümü';

    final filteredExpenses = activeCategory == 'Tümü'
        ? sortedExpenses
        : sortedExpenses
            .where(
              (e) =>
                  (e.category.trim().isEmpty ? 'Diğer' : e.category.trim()) ==
                  activeCategory,
            )
            .toList();
    final filteredTotal =
        filteredExpenses.fold<double>(0.0, (sum, e) => sum + e.amount);

    final showBlockingLoading = financeRepo.isLoading &&
        financeRepo.expenses.isEmpty &&
        financeRepo.payments.isEmpty;
    final showBlockingError = financeRepo.error != null &&
        financeRepo.expenses.isEmpty &&
        financeRepo.payments.isEmpty;

    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final statExtent = (152 * textScale).clamp(146.0, 224.0);

    final comparisonCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gelir / Gider Karşılaştırması',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            if (income == 0 && expense == 0)
              Text(
                'Karşılaştırma için henüz onaylı gelir veya gider kaydı bulunmuyor.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              _BarRow(
                label: 'Gelir',
                valueText: DateFormatter.formatCurrency(income),
                ratio: income / maxVal,
                color: Colors.green,
              ),
              const SizedBox(height: 12),
              _BarRow(
                label: 'Gider',
                valueText: DateFormatter.formatCurrency(expense),
                ratio: expense / maxVal,
                color: Colors.red,
              ),
              if (income > 0) ...[
                const Divider(height: 28),
                Text(
                  'Gelir Dağılımı',
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                _BarRow(
                  label: 'Aidat Geliri',
                  valueText: DateFormatter.formatCurrency(duesIncome),
                  ratio: (duesIncome / income).clamp(0.0, 1.0),
                  color: Colors.teal,
                ),
                const SizedBox(height: 10),
                _BarRow(
                  label: 'Ek Ödeme / Arıza',
                  valueText: DateFormatter.formatCurrency(extraIncome),
                  ratio: (extraIncome / income).clamp(0.0, 1.0),
                  color: Colors.deepPurple,
                ),
              ],
            ],
          ],
        ),
      ),
    );

    final categoryCard = (sortedCategories.isNotEmpty && expense > 0)
        ? Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gider Kategori Dağılımı',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...sortedCategories.map((entry) {
                    final ratio = (entry.value / expense).clamp(0.0, 1.0);
                    final percent = (ratio * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _BarRow(
                        label: entry.key,
                        valueText:
                            '${DateFormatter.formatCurrency(entry.value)} (%$percent)',
                        ratio: ratio,
                        color: _categoryColor(entry.key),
                      ),
                    );
                  }),
                ],
              ),
            ),
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Finans Raporu'),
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
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              heroTag: 'add_expense_fab',
              key: const Key('add_expense_fab'),
              onPressed: _showAddExpenseDialog,
              icon: const Icon(Icons.add),
              label: const Text('Gider Ekle'),
            )
          : null,
      body: showBlockingLoading
          ? const LoadingView(message: 'Finans raporu yükleniyor...')
          : showBlockingError
              ? ErrorView(
                  message: financeRepo.error!,
                  onRetry: () => _loadData(force: true),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = MediaQuery.sizeOf(context).width >=
                        AppTheme.desktopBreakpoint;
                    final baseHPad = isDesktop ? 24.0 : 16.0;
                    final extraHPad =
                        (constraints.maxWidth - AppTheme.maxContentWidth) / 2;
                    final hPad = extraHPad > baseHPad ? extraHPad : baseHPad;
                    final topPad = isDesktop ? 20.0 : 16.0;
                    final contentWidth = constraints.maxWidth - (hPad * 2);
                    final useThreeColStats = contentWidth >= 680;

                    return RefreshIndicator(
                      onRefresh: () => _loadData(force: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          topPad,
                          hPad,
                          isAdmin ? 96 : 24,
                        ),
                        children: [
                          if (useThreeColStats)
                            GridView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: statExtent,
                              ),
                              children: [
                                StatCard(
                                  icon: Icons.trending_up_rounded,
                                  title: 'Toplam Gelir',
                                  value: DateFormatter.formatCurrency(income),
                                  color: Colors.green,
                                ),
                                StatCard(
                                  icon: Icons.trending_down_rounded,
                                  title: 'Toplam Gider',
                                  value: DateFormatter.formatCurrency(expense),
                                  color: Colors.red,
                                ),
                                StatCard(
                                  icon: Icons.account_balance_wallet_rounded,
                                  title: 'Net Bakiye',
                                  value: DateFormatter.formatCurrency(balance),
                                  color: balance >= 0
                                      ? Colors.indigo
                                      : Colors.red,
                                ),
                              ],
                            )
                          else ...[
                            GridView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: statExtent,
                              ),
                              children: [
                                StatCard(
                                  icon: Icons.trending_up_rounded,
                                  title: 'Toplam Gelir',
                                  value: DateFormatter.formatCurrency(income),
                                  color: Colors.green,
                                ),
                                StatCard(
                                  icon: Icons.trending_down_rounded,
                                  title: 'Toplam Gider',
                                  value: DateFormatter.formatCurrency(expense),
                                  color: Colors.red,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            StatCard(
                              icon: Icons.account_balance_wallet_rounded,
                              title: 'Net Bakiye',
                              value: DateFormatter.formatCurrency(balance),
                              color: balance >= 0 ? Colors.indigo : Colors.red,
                            ),
                          ],
                          const SizedBox(height: 20),
                          if (categoryCard != null && contentWidth >= 820)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: comparisonCard),
                                const SizedBox(width: 16),
                                Expanded(child: categoryCard),
                              ],
                            )
                          else ...[
                            comparisonCard,
                            if (categoryCard != null) ...[
                              const SizedBox(height: 16),
                              categoryCard,
                            ],
                          ],
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Son Giderler',
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (filteredExpenses.isNotEmpty)
                                Text(
                                  DateFormatter.formatCurrency(filteredTotal),
                                  style: textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          if (sortedCategories.length > 1) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: filterCategories.map((cat) {
                                return ChoiceChip(
                                  label: Text(cat),
                                  selected: activeCategory == cat,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = cat),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 8),
                          if (filteredExpenses.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: EmptyState(
                                icon: Icons.receipt_long_outlined,
                                message: 'Henüz gider kaydı bulunmuyor.',
                              ),
                            )
                          else
                            ...filteredExpenses.map((e) {
                              final cat = e.category.trim().isEmpty
                                  ? 'Diğer'
                                  : e.category.trim();
                              final catColor = _categoryColor(cat);
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        catColor.withValues(alpha: 0.14),
                                    foregroundColor: catColor,
                                    child: const Icon(Icons.money_off_outlined),
                                  ),
                                  title: Text(
                                    e.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        StatusChip(label: cat, color: catColor),
                                        Text(
                                          DateFormatter.formatDate(
                                            e.expenseDate,
                                          ),
                                          style: textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  trailing: Text(
                                    DateFormatter.formatCurrency(e.amount),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

class _AddExpenseDialog extends StatefulWidget {
  const _AddExpenseDialog();

  @override
  State<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<_AddExpenseDialog> {
  static const _categories = [
    'Bakım & Onarım',
    'Elektrik / Su',
    'Temizlik',
    'Güvenlik',
    'Asansör',
    'Diğer',
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  String _selectedCategory = 'Bakım & Onarım';
  late DateTime _expenseDate;
  bool _isSaving = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _expenseDate = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    if (_isSaving) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate = DateTime(now.year - 2, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate.isAfter(today) ? today : _expenseDate,
      firstDate: firstDate,
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() {
        _expenseDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() => _serverError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null || user.siteId.isEmpty) return;

    final amount = Validators.parseAmount(_amountController.text) ?? 0.0;
    if (amount <= 0) {
      setState(() => _serverError = 'Tutar sıfırdan büyük olmalıdır.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final expense = ExpenseModel(
        id: '',
        siteId: user.siteId,
        title: _titleController.text.trim(),
        category: _selectedCategory,
        amount: amount,
        expenseDate: _expenseDate,
        createdBy: user.id,
        createdAt: DateTime.now(),
      );
      await appState.financeRepository.addExpense(expense);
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
    return AlertDialog(
      title: const Text('Yeni Gider Ekle'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.maxFormWidth),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('expense_title_field'),
                  controller: _titleController,
                  enabled: !_isSaving,
                  validator: (v) => Validators.requiredText(v, 'Başlık'),
                  decoration: const InputDecoration(
                    labelText: 'Gider Başlığı',
                    hintText: 'Örn: Ortak alan elektrik faturası',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('expense_category_dropdown'),
                  isExpanded: true,
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: _categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: _isSaving
                      ? null
                      : (v) {
                          if (v != null) setState(() => _selectedCategory = v);
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('expense_amount_field'),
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
                    hintText: 'Örn: 2450,00',
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gider Tarihi'),
                  subtitle: Text(DateFormatter.formatDate(_expenseDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _isSaving ? null : _pickDate,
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
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('expense_save_button'),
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

class _BarRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double ratio;
  final Color color;

  const _BarRow({
    required this.label,
    required this.valueText,
    required this.ratio,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              valueText,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 10,
            backgroundColor: color.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
