// P-11.5 – Çift tıklama korumalı, aktif rezervasyon uyarılı ortak alan yönetimi ekranı
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../models/facility_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';

class FacilitiesManagementScreen extends StatefulWidget {
  const FacilitiesManagementScreen({super.key});

  @override
  State<FacilitiesManagementScreen> createState() =>
      _FacilitiesManagementScreenState();
}

class _FacilitiesManagementScreenState
    extends State<FacilitiesManagementScreen> {
  final Set<String> _processingFacilityIds = {};
  bool _isRefreshing = false;

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _reload() async {
    if (_isRefreshing) return;
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    final siteId = user?.siteId;
    if (user == null || siteId == null || siteId.isEmpty) return;

    setState(() => _isRefreshing = true);
    try {
      await appState.communityRepository.loadAll(
        siteId,
        userId: user.id,
        roleId: user.roleId,
        apartmentId: user.apartmentId,
      );
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Ortak alanlar yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  int _upcomingActiveReservationCount(String facilityId) {
    final now = DateTime.now();
    return AppScope.read(context)
        .communityRepository
        .reservations
        .where(
          (r) =>
              r.facilityId == facilityId &&
              (r.status == 'pending' || r.status == 'confirmed') &&
              r.endTime.isAfter(now),
        )
        .length;
  }

  Future<void> _showAddDialog(
    String siteId,
    List<FacilityModel> existingFacilities,
  ) async {
    final existingNames = existingFacilities
        .map((f) => f.name.trim().toLowerCase())
        .where((n) => n.isNotEmpty)
        .toSet();

    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddFacilityDialog(
        siteId: siteId,
        existingNames: existingNames,
      ),
    );
    if (added == true && mounted) {
      showMessage(context, 'Ortak alan eklendi.');
    }
  }

  Future<void> _toggleActive(FacilityModel facility, bool isActive) async {
    if (_processingFacilityIds.contains(facility.id)) return;
    setState(() => _processingFacilityIds.add(facility.id));
    try {
      await AppScope.read(context)
          .communityRepository
          .toggleFacilityActive(facility.id, isActive);
      if (mounted) {
        showMessage(
          context,
          isActive
              ? '"${facility.name}" rezervasyona açıldı.'
              : '"${facility.name}" rezervasyona kapatıldı.',
        );
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _processingFacilityIds.remove(facility.id));
      }
    }
  }

  Future<void> _confirmDelete(FacilityModel facility) async {
    if (_processingFacilityIds.contains(facility.id)) return;
    final activeCount = _upcomingActiveReservationCount(facility.id);
    final message = activeCount > 0
        ? '"${facility.name}" ortak alanına ait $activeCount adet aktif veya onay bekleyen rezervasyon bulunuyor.\n\n'
            'Silmek yerine rezervasyona kapatmanız (pasife almanız) önerilir. Yine de silmek istediğinize emin misiniz?'
        : '"${facility.name}" ortak alanını silmek istediğinize emin misiniz?';

    final confirmed = await showConfirmDialog(
      context,
      title: 'Ortak Alanı Sil',
      message: message,
      confirmText: 'Sil',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _processingFacilityIds.add(facility.id));
    try {
      await AppScope.read(context)
          .communityRepository
          .deleteFacility(facility.id);
      if (mounted) {
        showMessage(context, 'Ortak alan silindi.');
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _processingFacilityIds.remove(facility.id));
      }
    }
  }

  Widget _buildRefreshableEmpty() {
    return RefreshIndicator(
      onRefresh: _reload,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: const EmptyState(
              icon: Icons.meeting_room_outlined,
              message:
                  'Henüz tanımlı ortak alan yok. Sağ alttan ekleyebilirsiniz.',
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final communityRepo = appState.communityRepository;
    final user = appState.authRepository.currentUser;
    final isAdmin = appState.authRepository.isAdmin;
    final facilities = List<FacilityModel>.from(communityRepo.facilities)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final now = DateTime.now();

    final showBlockingLoading =
        communityRepo.isLoading && communityRepo.facilities.isEmpty;
    final showBlockingError =
        communityRepo.error != null && communityRepo.facilities.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ortak Alan Yönetimi'),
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
            onPressed: _isRefreshing ? null : _reload,
          ),
        ],
      ),
      floatingActionButton: (isAdmin && user != null && user.siteId.isNotEmpty)
          ? FloatingActionButton.extended(
              heroTag: 'add_facility_fab',
              key: const Key('add_facility_fab'),
              onPressed: () => _showAddDialog(user.siteId, facilities),
              icon: const Icon(Icons.add),
              label: const Text('Ortak Alan Ekle'),
            )
          : null,
      body: showBlockingLoading
          ? const LoadingView(message: 'Ortak alanlar yükleniyor...')
          : showBlockingError
              ? ErrorView(
                  message: communityRepo.error!,
                  onRetry: _reload,
                )
              : facilities.isEmpty
                  ? _buildRefreshableEmpty()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final isDesktop = MediaQuery.sizeOf(context).width >=
                            AppTheme.desktopBreakpoint;
                        final baseHPad = isDesktop ? 24.0 : 16.0;
                        final extraHPad =
                            (constraints.maxWidth - AppTheme.maxContentWidth) /
                                2;
                        final hPad =
                            extraHPad > baseHPad ? extraHPad : baseHPad;
                        final topPad = isDesktop ? 20.0 : 16.0;

                        return RefreshIndicator(
                          onRefresh: _reload,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 96),
                            itemCount: facilities.length,
                            itemBuilder: (context, index) {
                              final facility = facilities[index];
                              final isProcessing =
                                  _processingFacilityIds.contains(facility.id);
                              final upcomingCount = communityRepo.reservations
                                  .where(
                                    (r) =>
                                        r.facilityId == facility.id &&
                                        (r.status == 'pending' ||
                                            r.status == 'confirmed') &&
                                        r.endTime.isAfter(now),
                                  )
                                  .length;

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              facility.name,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          StatusChip(
                                            label: facility.isActive
                                                ? 'Aktif'
                                                : 'Pasif',
                                            color: facility.isActive
                                                ? Colors.green
                                                : Colors.grey,
                                          ),
                                        ],
                                      ),
                                      if (facility.description
                                          .trim()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(facility.description.trim()),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Text(
                                            'Saat: ${facility.openTime} - ${facility.closeTime}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          Text(
                                            'Kapasite: ${facility.maxCapacity} kişi',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          if (upcomingCount > 0)
                                            Text(
                                              'Aktif/bekleyen: $upcomingCount rezervasyon',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                        ],
                                      ),
                                      if (isAdmin) ...[
                                        const Divider(height: 20),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  const Flexible(
                                                    child: Text(
                                                      'Rezervasyona açık',
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Switch(
                                                    value: facility.isActive,
                                                    onChanged: isProcessing
                                                        ? null
                                                        : (val) =>
                                                            _toggleActive(
                                                              facility,
                                                              val,
                                                            ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isProcessing)
                                              const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            else
                                              IconButton(
                                                tooltip: 'Sil',
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error,
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                ),
                                                onPressed: () =>
                                                    _confirmDelete(facility),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
    );
  }
}

class _AddFacilityDialog extends StatefulWidget {
  final String siteId;
  final Set<String> existingNames;

  const _AddFacilityDialog({
    required this.siteId,
    required this.existingNames,
  });

  @override
  State<_AddFacilityDialog> createState() => _AddFacilityDialogState();
}

class _AddFacilityDialogState extends State<_AddFacilityDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _capacityController = TextEditingController(text: '10');
  TimeOfDay _openTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _closeTime = const TimeOfDay(hour: 22, minute: 0);
  bool _isSaving = false;

  static const _presets = [
    'Havuz',
    'Spor Salonu',
    'Toplantı Odası',
    'Kamelya',
    'Sauna',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _capacityController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String? _validateHours() {
    final openMin = _openTime.hour * 60 + _openTime.minute;
    final rawCloseMin = _closeTime.hour * 60 + _closeTime.minute;
    if (openMin == rawCloseMin) {
      return 'Açılış ve kapanış saati aynı olamaz.';
    }
    final effectiveCloseMin = rawCloseMin == 0 ? 24 * 60 : rawCloseMin;
    if (effectiveCloseMin <= openMin) {
      return 'Kapanış saati açılış saatinden sonra olmalıdır (gece yarısı için 00:00 seçiniz).';
    }
    return null;
  }

  Future<void> _pickTime({required bool isOpen}) async {
    if (_isSaving) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: isOpen ? _openTime : _closeTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isOpen) {
        _openTime = picked;
      } else {
        _closeTime = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final hoursError = _validateHours();
    if (hoursError != null) {
      showMessage(context, hoursError, isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final model = FacilityModel(
        id: '',
        siteId: widget.siteId,
        name: _nameController.text.trim(),
        description: _descController.text.trim(),
        openTime: _formatTime(_openTime),
        closeTime: _formatTime(_closeTime),
        maxCapacity: int.parse(_capacityController.text.trim()),
        isActive: true,
        createdAt: DateTime.now(),
      );
      await AppScope.read(context).communityRepository.createFacility(model);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        final msg = e.toString().trim();
        showMessage(
          context,
          msg.startsWith('Exception: ') ? msg.substring(11) : msg,
          isError: true,
        );
      }
    }
  }

  Widget _buildTimeCard({
    required String label,
    required TimeOfDay time,
    required VoidCallback? onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.schedule, size: 16),
                const SizedBox(width: 6),
                Text(
                  _formatTime(time),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hoursError = _validateHours();

    return AlertDialog(
      title: const Text('Yeni Ortak Alan'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.maxFormWidth),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _presets
                      .map(
                        (preset) => ActionChip(
                          label: Text(preset),
                          onPressed: _isSaving
                              ? null
                              : () {
                                  _nameController.value = TextEditingValue(
                                    text: preset,
                                    selection: TextSelection.collapsed(
                                      offset: preset.length,
                                    ),
                                  );
                                },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('facility_name_field'),
                  controller: _nameController,
                  enabled: !_isSaving,
                  decoration: const InputDecoration(
                    labelText: 'Alan Adı',
                    hintText: 'Örn: Yüzme Havuzu',
                  ),
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Alan adı zorunludur.';
                    }
                    if (widget.existingNames.contains(trimmed.toLowerCase())) {
                      return 'Bu isimde bir ortak alan zaten mevcut.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('facility_desc_field'),
                  controller: _descController,
                  enabled: !_isSaving,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama (opsiyonel)',
                    hintText: 'Kullanım kuralları veya konum bilgisi',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('facility_capacity_field'),
                  controller: _capacityController,
                  enabled: !_isSaving,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Maksimum Kapasite (kişi)',
                  ),
                  validator: (v) {
                    final parsed = int.tryParse(v?.trim() ?? '');
                    if (parsed == null || parsed <= 0) {
                      return '1 veya daha büyük bir sayı giriniz.';
                    }
                    if (parsed > 1000) {
                      return 'Kapasite en fazla 1000 olabilir.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildTimeCard(
                        label: 'Açılış Saati',
                        time: _openTime,
                        onTap: _isSaving ? null : () => _pickTime(isOpen: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildTimeCard(
                        label: 'Kapanış Saati',
                        time: _closeTime,
                        onTap:
                            _isSaving ? null : () => _pickTime(isOpen: false),
                      ),
                    ),
                  ],
                ),
                if (hoursError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    hoursError,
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
          key: const Key('save_facility_button'),
          onPressed: (_isSaving || hoursError != null) ? null : _submit,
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
