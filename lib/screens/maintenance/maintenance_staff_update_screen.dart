import 'package:flutter/material.dart';

import '../../models/maintenance_request_model.dart';
import '../../providers/app_scope.dart';

class MaintenanceStaffUpdateScreen extends StatefulWidget {
  final MaintenanceRequestModel request;

  const MaintenanceStaffUpdateScreen({
    super.key,
    required this.request,
  });

  @override
  State<MaintenanceStaffUpdateScreen> createState() =>
      _MaintenanceStaffUpdateScreenState();
}

class _MaintenanceStaffUpdateScreenState
    extends State<MaintenanceStaffUpdateScreen> {
  final _noteController = TextEditingController();
  late final List<String> _allowedStatuses;
  late String _selectedStatus;
  bool _isSaving = false;
  String? _errorText;

  static const Map<String, String> _statusLabels = {
    'open': 'Açık',
    'assigned': 'Atandı',
    'in_progress': 'İşlemde',
    'resolved': 'Çözüldü',
    'cancelled': 'İptal Edildi',
  };

  @override
  void initState() {
    super.initState();
    final currentStatus = widget.request.status;
    _allowedStatuses = [
      if (currentStatus == 'open') 'open',
      if (currentStatus == 'assigned') 'assigned',
      'in_progress',
      'resolved',
    ];
    _selectedStatus = _allowedStatuses.contains(currentStatus)
        ? currentStatus
        : 'in_progress';
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String _clipText(String value, {int maxLen = 220}) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return '${trimmed.substring(0, maxLen - 1)}…';
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final rawNote = _noteController.text.trim();
    if (_selectedStatus == widget.request.status && rawNote.isEmpty) {
      setState(() {
        _errorText = 'Durum değişmediyse lütfen bir işlem notu giriniz.';
      });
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
    final actorName = (actor != null && actor.fullName.trim().isNotEmpty)
        ? actor.fullName.trim()
        : (authRepo.isGuard ? 'Güvenlik Görevlisi' : 'Görevli');
    final previousStatus = widget.request.status;
    final noteText = rawNote.isEmpty ? 'Durum güncellendi.' : rawNote;

    final notifTitle = _selectedStatus == 'resolved'
        ? 'Arıza Talebi Çözüldü'
        : 'Arıza Durumu Güncellendi';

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
          body: _clipText(
            '${widget.request.title} • Durum: ${_statusLabels[_selectedStatus] ?? _selectedStatus} • Not: $noteText',
          ),
          type: 'maintenance',
        );
      }

      if (!authRepo.isAdmin) {
        await appState.notificationRepository.notifyRoleSafe(
          siteId: widget.request.siteId,
          targetRole: 'admin',
          title: notifTitle,
          body: _clipText(
            '${widget.request.title} ($actorName) • ${_statusLabels[previousStatus] ?? previousStatus} → ${_statusLabels[_selectedStatus] ?? _selectedStatus} • Not: $noteText',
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
    final roleLabel = AppScope.of(context).authRepository.isGuard
        ? 'Güvenlik Görevlisi'
        : 'Teknik Personel';

    return Scaffold(
      appBar: AppBar(title: const Text('Görev Durumu ve Not Güncelle')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.request.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text('Rol: $roleLabel'),
                  Text(
                    'Mevcut Durum: ${_statusLabels[widget.request.status] ?? widget.request.status}',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('staff_update_status_dropdown'),
            isExpanded: true,
            initialValue: _selectedStatus,
            decoration: const InputDecoration(labelText: 'Yeni Durum'),
            items: _allowedStatuses
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(_statusLabels[status] ?? status),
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
          const SizedBox(height: 14),
          TextField(
            key: const Key('staff_update_note_field'),
            controller: _noteController,
            enabled: !_isSaving,
            maxLines: 4,
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            decoration: const InputDecoration(
              labelText: 'İşlem / Kontrol Notu',
              hintText: 'Yapılan kontrol veya müdahale bilgisini girin...',
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('staff_update_save_button'),
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_isSaving ? 'Kaydediliyor...' : 'Güncellemeyi Kaydet'),
          ),
        ],
      ),
    );
  }
}