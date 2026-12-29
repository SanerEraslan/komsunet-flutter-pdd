import 'maintenance_staff_update_screen.dart';
// P-10.3 – Canlı senkronize arıza detayı, rol bazlı durum kuralları, güvenli atama/güncelleme pencereleri ve geçmiş
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../models/apartment_model.dart';
import '../../models/maintenance_log_model.dart';
import '../../models/maintenance_request_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/attachment_preview.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';
import '../finance/extra_charges_screen.dart';

class MaintenanceDetailScreen extends StatefulWidget {
  final MaintenanceRequestModel request;
  const MaintenanceDetailScreen({super.key, required this.request});

  @override
  State<MaintenanceDetailScreen> createState() =>
      _MaintenanceDetailScreenState();
}

class _MaintenanceDetailScreenState extends State<MaintenanceDetailScreen> {
  late MaintenanceRequestModel _localRequest;
  List<MaintenanceLogModel> _logs = [];
  bool _isLoadingLogs = true;
  bool _isRefreshing = false;
  String? _logsError;

  @override
  void initState() {
    super.initState();
    _localRequest = widget.request;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLogs());
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  MaintenanceRequestModel _currentRequest(BuildContext context) {
    final requests = AppScope.of(context).maintenanceRepository.requests;
    for (final r in requests) {
      if (r.id == _localRequest.id) {
        return r.updatedAt.isAfter(_localRequest.updatedAt) ? r : _localRequest;
      }
    }
    return _localRequest;
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'assigned':
        return 'Atandı';
      case 'in_progress':
        return 'İşlemde';
      case 'resolved':
        return 'Çözüldü';
      case 'cancelled':
        return 'İptal';
      default:
        return 'Açık';
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'assigned':
        return Colors.blue;
      case 'in_progress':
        return Colors.orange;
      case 'resolved':
        return Colors.green;
      case 'cancelled':
        return Colors.grey;
      default:
        return Colors.red;
    }
  }

  static String _priorityLabel(String priority) {
    switch (priority) {
      case 'high':
        return 'Yüksek';
      case 'low':
        return 'Düşük';
      default:
        return 'Orta';
    }
  }

  static Color _priorityColor(String priority) {
    switch (priority) {
      case 'high':
        return Colors.deepOrange;
      case 'low':
        return Colors.blueGrey;
      default:
        return Colors.indigo;
    }
  }

  static String _clipText(String text, {int maxLength = 900}) {
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}...';
  }

  ApartmentModel? _findApartment(
    List<ApartmentModel> apartments,
    String apartmentId,
  ) {
    if (apartmentId.isEmpty) return null;
    for (final apt in apartments) {
      if (apt.id == apartmentId) return apt;
    }
    return null;
  }

  UserModel? _findUser(List<UserModel> users, String? userId) {
    if (userId == null || userId.isEmpty) return null;
    for (final u in users) {
      if (u.id == userId) return u;
    }
    return null;
  }

  Future<void> _loadLogs() async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    setState(() {
      _isLoadingLogs = true;
      _logsError = null;
    });
    try {
      final logs = await appState.maintenanceRepository.fetchLogs(
        _localRequest.id,
        siteId: _localRequest.siteId,
      );
      logs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _logs = logs);
    } catch (e) {
      if (mounted) setState(() => _logsError = _formatError(e));
    } finally {
      if (mounted) setState(() => _isLoadingLogs = false);
    }
  }

  Future<void> _refreshAll() async {
    if (_isRefreshing) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    setState(() => _isRefreshing = true);
    try {
      final futures = <Future<void>>[_loadLogs()];
      if (user != null && user.siteId.isNotEmpty) {
        if (appState.adminRepository.blocks.isEmpty) {
          futures.add(
            appState.adminRepository
                .loadBlocks(user.siteId)
                .catchError((_) {}),
          );
        }
        final hasApartment =
            user.apartmentId != null && user.apartmentId!.isNotEmpty;
        final isWorker = authRepo.isStaff || authRepo.isGuard;
        if (authRepo.isAdmin ||
            isWorker ||
            (authRepo.isResident && hasApartment)) {
          futures.add(
            appState.maintenanceRepository.loadRequests(
              user.siteId,
              apartmentId: authRepo.isResident ? user.apartmentId : null,
              assignedTo: isWorker ? user.id : null,
            ),
          );
        }
      }
      await Future.wait(futures);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Talep bilgileri yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _showAssignStaffDialog(MaintenanceRequestModel request) async {
    final appState = AppScope.read(context);
    if (appState.authRepository.isAdmin) {
      try {
        await appState.adminRepository.loadUsers(request.siteId);
        if (!mounted) return;
      } catch (e) {
        if (appState.adminRepository.users.isEmpty) {
          if (mounted) {
            showMessage(
              context,
              'Görevli listesi alınamadı: ${_formatError(e)}',
              isError: true,
            );
          }
          return;
        }
      }
    }

    final staffList = appState.adminRepository.users
        .where(
          (u) =>
              (u.roleId == 'staff' || u.roleId == 'guard') &&
              u.isActive &&
              u.isApproved,
        )
        .toList();

    if (staffList.isEmpty) {
      if (mounted) {
        showMessage(
          context,
          'Atanabilecek aktif ve onaylı teknik personel veya güvenlik görevlisi bulunamadı.',
          isError: true,
        );
      }
      return;
    }

    staffList.sort(
      (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
    );

    final assignedStaffId = await showDialog<String>(
      context: context,
      builder: (_) => _AssignStaffDialog(
        request: request,
        staffList: staffList,
      ),
    );

    if (assignedStaffId != null && mounted) {
      setState(() {
        _localRequest = request.copyWith(
          status: 'assigned',
          assignedTo: assignedStaffId,
          updatedAt: DateTime.now(),
        );
      });
      showMessage(context, 'Görevli ataması yapıldı.');
      await _loadLogs();
    }
  }

  Future<void> _showStatusUpdateDialog(MaintenanceRequestModel request) async {
    final updatedStatus = await showDialog<String>(
      context: context,
      builder: (_) => _StatusUpdateDialog(request: request),
    );

    if (updatedStatus != null && mounted) {
      setState(() {
        _localRequest = request.copyWith(
          status: updatedStatus,
          updatedAt: DateTime.now(),
        );
      });
      showMessage(context, 'Arıza durumu güncellendi.');
      await _loadLogs();
    }
  }

  Widget _buildImageGallery(List<String> validUrls) {
    if (validUrls.isEmpty) return const SizedBox.shrink();

    if (validUrls.length == 1) {
      return AttachmentPreviewCard(
        url: validUrls.first,
        height: 190,
        title: 'Arıza Fotoğrafı',
      );
    }

    return SizedBox(
      height: 145,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: validUrls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, idx) => SizedBox(
          width: 180,
          child: AttachmentPreviewCard(
            url: validUrls[idx],
            height: 145,
            title: 'Arıza Fotoğrafı (${idx + 1}/${validUrls.length})',
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons(MaintenanceRequestModel request, bool isAdmin) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final assignButton = OutlinedButton.icon(
          key: const Key('assign_staff_button'),
          onPressed: () => _showAssignStaffDialog(request),
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: const Text('Personel Ata'),
        );
        final statusButton = FilledButton.icon(
          key: const Key('update_status_button'),
          onPressed: () async {
            if (!isAdmin) {
              final result = await Navigator.of(context).push<String>(
                MaterialPageRoute<String>(
                  builder: (_) => MaintenanceStaffUpdateScreen(request: request),
                ),
              );
              if (result != null && mounted) { await _loadLogs(); }
              return;
            }
            await _showStatusUpdateDialog(request);
          },
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('Durum Güncelle'),
        );

        final extraChargeButton = OutlinedButton.icon(
          key: const Key('request_extra_charge_button'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ExtraChargesScreen(
                initialMaintenanceRequest: request,
                openCreateOnStart: true,
              ),
            ),
          ),
          icon: const Icon(Icons.request_quote_outlined),
          label: const Text('Ödeme İste (Arıza / Ek Bedel)'),
        );

        if (!isAdmin) return statusButton;

        final mainActions = constraints.maxWidth < 340
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  assignButton,
                  const SizedBox(height: 8),
                  statusButton,
                ],
              )
            : Row(
                children: [
                  Expanded(child: assignButton),
                  const SizedBox(width: 8),
                  Expanded(child: statusButton),
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            mainActions,
            const SizedBox(height: 8),
            extraChargeButton,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final currentUserId = authRepo.currentUser?.id;
    final request = _currentRequest(context);
    final isClosed =
        request.status == 'resolved' || request.status == 'cancelled';
    final isAssignedStaff =
        (authRepo.isStaff || authRepo.isGuard) &&
            request.assignedTo == currentUserId;
    final canUpdate = authRepo.isAdmin || (isAssignedStaff && !isClosed);

    final apartment = _findApartment(
      appState.adminRepository.apartments,
      request.apartmentId,
    );
    final assignedStaff = _findUser(
      appState.adminRepository.users,
      request.assignedTo,
    );
    final reporter = _findUser(
      appState.adminRepository.users,
      request.createdBy,
    );
    final validUrls =
        request.imageUrls.where((u) => u.trim().isNotEmpty).toList();
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Arıza Detayı'),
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
            onPressed: _isRefreshing ? null : _refreshAll,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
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
                            request.title,
                            style: textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          label: _statusLabel(request.status),
                          color: _statusColor(request.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(
                          label: 'Öncelik: ${_priorityLabel(request.priority)}',
                          color: _priorityColor(request.priority),
                        ),
                        Text(
                          request.category,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (apartment != null)
                      Builder(
                        builder: (_) {
                          var blockLabel = '';
                          for (final b in appState.adminRepository.blocks) {
                            if (b.id == apartment.blockId) {
                              blockLabel = b.name.trim();
                              break;
                            }
                          }
                          final aptText = blockLabel.isNotEmpty
                              ? 'Daire: $blockLabel • No ${apartment.doorNumber} • Kat ${apartment.floor}'
                              : 'Daire: No ${apartment.doorNumber} • Kat ${apartment.floor}';
                          return Text(
                            aptText,
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          );
                        },
                      ),
                    if (reporter != null && !authRepo.isResident)
                      Text(
                        'Bildiren: ${reporter.fullName}'
                        '${reporter.phone.trim().isNotEmpty ? ' (${reporter.phone.trim()})' : ''}',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (request.assignedTo != null &&
                        request.assignedTo!.isNotEmpty)
                      Text(
                        assignedStaff != null
                            ? 'Atanan ${assignedStaff.roleId == 'guard' ? 'Güvenlik' : 'Personel'}: ${assignedStaff.fullName}'
                                '${assignedStaff.phone.trim().isNotEmpty ? ' (${assignedStaff.phone.trim()})' : ''}'
                            : 'Durum: Görevli atandı',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      )
                    else if (authRepo.isAdmin)
                      Text(
                        'Atanan Görevli: Henüz atanmadı',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    Text(
                      'Oluşturulma: ${DateFormatter.formatDateTime(request.createdAt)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (request.updatedAt.isAfter(request.createdAt))
                      Text(
                        'Son Güncelleme: ${DateFormatter.formatDateTime(request.updatedAt)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const Divider(height: 24),
                    SelectableText(request.description),
                    if (validUrls.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildImageGallery(validUrls),
                    ],
                  ],
                ),
              ),
            ),
            if (canUpdate) ...[
              const SizedBox(height: 16),
              _buildActionButtons(request, authRepo.isAdmin),
            ] else if (isAssignedStaff && isClosed) ...[
              const SizedBox(height: 16),
              Card(
                color: colorScheme.surfaceContainerHighest,
                child: const ListTile(
                  leading: Icon(Icons.lock_outline),
                  title: Text('Talep Kapatıldı'),
                  subtitle: Text(
                    'Bu arıza talebi kapatılmıştır. Yeniden açmak veya düzenlemek için site yöneticisiyle iletişime geçiniz.',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'İşlem Geçmişi',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (_isLoadingLogs && _logs.isEmpty)
              const LoadingView(message: 'Geçmiş yükleniyor...')
            else if (_logsError != null && _logs.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline, color: Colors.red),
                  title: const Text('İşlem geçmişi yüklenemedi.'),
                  subtitle: Text(_logsError!),
                  trailing: IconButton(
                    tooltip: 'Tekrar Dene',
                    icon: const Icon(Icons.refresh),
                    onPressed: _loadLogs,
                  ),
                ),
              )
            else if (_logs.isEmpty)
              const EmptyState(
                icon: Icons.history_outlined,
                message: 'Henüz işlem kaydı bulunmuyor.',
              )
            else ...[
              if (_logsError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    color: colorScheme.errorContainer,
                    child: ListTile(
                      leading: Icon(
                        Icons.error_outline,
                        color: colorScheme.onErrorContainer,
                      ),
                      title: Text(
                        _logsError!,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: _loadLogs,
                        child: const Text('Tekrar Dene'),
                      ),
                    ),
                  ),
                ),
              ..._logs.map((log) {
                final newColor = _statusColor(log.newStatus);
                final noteText = log.note.trim();
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: newColor.withValues(alpha: 0.14),
                      foregroundColor: newColor,
                      child: const Icon(Icons.history_rounded, size: 20),
                    ),
                    title: Text(
                      '${_statusLabel(log.previousStatus)} → ${_statusLabel(log.newStatus)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${noteText.isNotEmpty ? '$noteText\n' : ''}${DateFormatter.formatDateTime(log.createdAt)}',
                    ),
                    isThreeLine: noteText.isNotEmpty,
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _AssignStaffDialog extends StatefulWidget {
  final MaintenanceRequestModel request;
  final List<UserModel> staffList;

  const _AssignStaffDialog({
    required this.request,
    required this.staffList,
  });

  @override
  State<_AssignStaffDialog> createState() => _AssignStaffDialogState();
}

class _AssignStaffDialogState extends State<_AssignStaffDialog> {
  late String _selectedStaffId;
  bool _isSaving = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _selectedStaffId =
        widget.staffList.any((s) => s.id == widget.request.assignedTo)
            ? widget.request.assignedTo!
            : widget.staffList.first.id;
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (widget.request.assignedTo == _selectedStaffId &&
        widget.request.status == 'assigned') {
      setState(() => _serverError = 'Bu personel zaten bu arızaya atanmış.');
      return;
    }

    setState(() {
      _isSaving = true;
      _serverError = null;
    });

    final appState = AppScope.read(context);
    final actorId = appState.authRepository.currentUser?.id ?? '';
    final previousStatus = widget.request.status;

    UserModel? assignedStaff;
    for (final s in widget.staffList) {
      if (s.id == _selectedStaffId) {
        assignedStaff = s;
        break;
      }
    }

    try {
      await appState.maintenanceRepository.assignStaff(
        requestId: widget.request.id,
        siteId: widget.request.siteId,
        staffId: _selectedStaffId,
        actorId: actorId,
        previousStatus: previousStatus,
        assigneeRole: assignedStaff?.roleId,
        assigneeName: assignedStaff?.fullName,
      );

      await appState.notificationRepository.notifyUserSafe(
        siteId: widget.request.siteId,
        userId: _selectedStaffId,
        title: widget.request.priority == 'high'
            ? 'Acil Arıza Atandı'
            : 'Size Arıza Atandı',
        body: _MaintenanceDetailScreenState._clipText(
          '${widget.request.title} • ${widget.request.category} (${_MaintenanceDetailScreenState._priorityLabel(widget.request.priority)}) arıza talebi size atandı.',
        ),
        type: 'maintenance',
      );

      if (widget.request.createdBy.isNotEmpty &&
          widget.request.createdBy != actorId) {
        final staffName = assignedStaff?.fullName.trim().isNotEmpty == true
            ? ' (${assignedStaff!.fullName.trim()})'
            : '';
        final roleText = assignedStaff?.roleId == 'guard'
            ? 'güvenlik görevlisine'
            : 'teknik personele';
        await appState.notificationRepository.notifyUserSafe(
          siteId: widget.request.siteId,
          userId: widget.request.createdBy,
          title: 'Arıza Talebinize Görevli Atandı',
          body: _MaintenanceDetailScreenState._clipText(
            '${widget.request.title} talebiniz $roleText$staffName atandı.',
          ),
          type: 'maintenance',
        );
      }

      if (mounted) Navigator.of(context).pop(_selectedStaffId);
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
      title: const Text('Görevli Ata (Personel / Güvenlik)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IgnorePointer(
              ignoring: _isSaving,
              child: Opacity(
                opacity: _isSaving ? 0.6 : 1.0,
                child: RadioGroup<String>(
                  groupValue: _selectedStaffId,
                  onChanged: (val) {
                    if (!_isSaving && val != null) {
                      setState(() {
                        _selectedStaffId = val;
                        _serverError = null;
                      });
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: widget.staffList.map((staff) {
                      return RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: staff.id,
                        title: Text(staff.fullName),
                        subtitle: staff.phone.trim().isNotEmpty
                            ? Text(staff.phone.trim())
                            : null,
                      );
                    }).toList(),
                  ),
                ),
              ),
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
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('assign_staff_confirm_button'),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Ata'),
        ),
      ],
    );
  }
}

class _StatusUpdateDialog extends StatefulWidget {
  final MaintenanceRequestModel request;

  const _StatusUpdateDialog({required this.request});

  @override
  State<_StatusUpdateDialog> createState() => _StatusUpdateDialogState();
}

class _StatusUpdateDialogState extends State<_StatusUpdateDialog> {
  final _noteController = TextEditingController();
  late String _selectedStatus;
  late List<String> _allowedStatuses;
  bool _isSaving = false;
  String? _errorText;

  static const _allStatuses = [
    'open',
    'assigned',
    'in_progress',
    'resolved',
    'cancelled',
  ];

  @override
  void initState() {
    super.initState();
    final isAdmin = AppScope.read(context).authRepository.isAdmin;
    _allowedStatuses = isAdmin
        ? List<String>.from(_allStatuses)
        : [
            if (widget.request.status == 'open') 'open',
            if (widget.request.status == 'assigned') 'assigned',
            'in_progress',
            'resolved',
          ];

    if (!_allowedStatuses.contains(widget.request.status)) {
      if (_allStatuses.contains(widget.request.status)) {
        _allowedStatuses.insert(0, widget.request.status);
      } else {
        _selectedStatus = _allowedStatuses.first;
        return;
      }
    }
    _selectedStatus = widget.request.status;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final rawNote = _noteController.text.trim();
    if (_selectedStatus == widget.request.status && rawNote.isEmpty) {
      setState(
        () => _errorText = 'Durum değişmediyse lütfen bir işlem notu giriniz.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final actor = authRepo.currentUser;
    final actorId = actor?.id ?? '';
    final actorName = actor != null && actor.fullName.trim().isNotEmpty
        ? actor.fullName.trim()
        : 'Görevli';
    final previousStatus = widget.request.status;
    final noteText = rawNote.isEmpty ? 'Durum güncellendi.' : rawNote;

    final String notifTitle;
    if (_selectedStatus == 'resolved') {
      notifTitle = 'Arıza Talebi Çözüldü';
    } else if (_selectedStatus == 'cancelled') {
      notifTitle = 'Arıza Talebi İptal Edildi';
    } else {
      notifTitle = 'Arıza Durumu Güncellendi';
    }

    try {
      await appState.maintenanceRepository.updateStatus(
        requestId: widget.request.id,
        siteId: widget.request.siteId,
        newStatus: _selectedStatus,
        actorId: actorId,
        note: noteText,
        previousStatus: previousStatus,
      );

      if (widget.request.createdBy.isNotEmpty &&
          widget.request.createdBy != actorId) {
        await appState.notificationRepository.notifyUserSafe(
          siteId: widget.request.siteId,
          userId: widget.request.createdBy,
          title: notifTitle,
          body: _MaintenanceDetailScreenState._clipText(
            '${widget.request.title} • Durum: ${_MaintenanceDetailScreenState._statusLabel(_selectedStatus)} • Not: $noteText',
          ),
          type: 'maintenance',
        );
      }

      if (!authRepo.isAdmin) {
        await appState.notificationRepository.notifyRoleSafe(
          siteId: widget.request.siteId,
          targetRole: 'admin',
          title: notifTitle,
          body: _MaintenanceDetailScreenState._clipText(
            '${widget.request.title} ($actorName) • ${_MaintenanceDetailScreenState._statusLabel(previousStatus)} → ${_MaintenanceDetailScreenState._statusLabel(_selectedStatus)} • Not: $noteText',
          ),
          type: 'maintenance',
        );
      } else if (widget.request.assignedTo != null &&
          widget.request.assignedTo!.isNotEmpty &&
          widget.request.assignedTo != actorId &&
          widget.request.assignedTo != widget.request.createdBy) {
        await appState.notificationRepository.notifyUserSafe(
          siteId: widget.request.siteId,
          userId: widget.request.assignedTo!,
          title: notifTitle,
          body: _MaintenanceDetailScreenState._clipText(
            '${widget.request.title} • ${_MaintenanceDetailScreenState._statusLabel(previousStatus)} → ${_MaintenanceDetailScreenState._statusLabel(_selectedStatus)} • Not: $noteText',
          ),
          type: 'maintenance',
        );
      }

      if (mounted) Navigator.of(context).pop(_selectedStatus);
    } catch (e) {
      if (mounted) {
        final msg = e.toString().trim();
        setState(() {
          _isSaving = false;
          _errorText = msg.startsWith('Exception: ') ? msg.substring(11) : msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Durum Güncelle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('status_update_dropdown'),
              isExpanded: true,
              initialValue: _selectedStatus,
              decoration: const InputDecoration(labelText: 'Yeni Durum'),
              items: _allowedStatuses
                  .map(
                    (status) => DropdownMenuItem(
                      value: status,
                      child: Text(
                        _MaintenanceDetailScreenState._statusLabel(status),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _isSaving
                  ? null
                  : (val) {
                      if (val != null) {
                        setState(() {
                          _selectedStatus = val;
                          _errorText = null;
                        });
                      }
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('status_update_note_field'),
              controller: _noteController,
              enabled: !_isSaving,
              maxLines: 3,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: const InputDecoration(
                labelText: 'İşlem Notu',
                hintText: 'Yapılan işlem hakkında kısa bilgi...',
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('status_update_confirm_button'),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Güncelle'),
        ),
      ],
    );
  }
}