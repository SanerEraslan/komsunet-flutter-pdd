// P-11.2 – Sadece admin için sekmeli yeni duyuru ve anket oluşturma ekranı (doğrulamalı ve bildirimli)
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../core/utils/validators.dart';
import '../../models/announcement_model.dart';
import '../../models/poll_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';

class CreateAnnouncementPollScreen extends StatefulWidget {
  final int initialTabIndex;

  const CreateAnnouncementPollScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<CreateAnnouncementPollScreen> createState() =>
      _CreateAnnouncementPollScreenState();
}

class _CreateAnnouncementPollScreenState
    extends State<CreateAnnouncementPollScreen>
    with SingleTickerProviderStateMixin {
  static const int _maxOptions = 10;

  late final TabController _tabController;

  final _announcementFormKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  String _category = 'Genel';
  bool _isPinned = false;
  bool _isSubmittingAnnouncement = false;

  final _pollFormKey = GlobalKey<FormState>();
  final _questionController = TextEditingController();
  final List<TextEditingController> _optionControllers = [
    TextEditingController(),
    TextEditingController(),
  ];
  late DateTime _expiresAt;
  bool _isSubmittingPoll = false;

  @override
  void initState() {
    super.initState();
    final safeIndex = widget.initialTabIndex.clamp(0, 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: safeIndex,
    );
    final now = DateTime.now();
    _expiresAt = DateTime(now.year, now.month, now.day + 7, 23, 59);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _contentController.dispose();
    _questionController.dispose();
    for (final c in _optionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  String _clipText(String text, {int maxLength = 220}) {
    final trimmed = text.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return '${trimmed.substring(0, maxLength - 1)}…';
  }

  Future<void> _pickExpiryDate() async {
    if (_isSubmittingPoll) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialDate = _expiresAt.isBefore(today) ? today : _expiresAt;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _expiresAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _expiresAt.hour,
        _expiresAt.minute,
      );
    });
  }

  Future<void> _pickExpiryTime() async {
    if (_isSubmittingPoll) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_expiresAt),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _expiresAt = DateTime(
        _expiresAt.year,
        _expiresAt.month,
        _expiresAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _submitAnnouncement() async {
    if (_isSubmittingAnnouncement) return;
    if (!(_announcementFormKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    final isUrgent = _category == 'Acil';

    if (isUrgent) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Acil Duyuru Yayınla',
        message:
            'Bu duyuru sitedeki tüm üyelere "Acil" bildirimi olarak gönderilecek. Yayınlamak istiyor musunuz?',
        confirmText: 'Yayınla',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _isSubmittingAnnouncement = true);
    try {
      final model = AnnouncementModel(
        id: '',
        siteId: user.siteId,
        title: title,
        content: content,
        category: _category,
        isPinned: _isPinned,
        createdBy: user.id,
        createdAt: DateTime.now(),
      );
      await appState.communityRepository.createAnnouncement(model);

      final notifTitle = _clipText(
        isUrgent ? 'Acil Duyuru: ${model.title}' : 'Yeni Duyuru: ${model.title}',
        maxLength: 150,
      );
      await appState.notificationRepository.notifyRoleSafe(
        siteId: user.siteId,
        targetRole: 'all',
        title: notifTitle,
        body: '${model.category} • ${_clipText(model.content, maxLength: 220)}',
        type: 'announcement',
      );

      if (mounted) {
        showMessage(context, 'Duyuru yayınlandı.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAnnouncement = false);
    }
  }

  Future<void> _submitPoll() async {
    if (_isSubmittingPoll) return;
    if (!(_pollFormKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    if (!_expiresAt.isAfter(DateTime.now())) {
      showMessage(
        context,
        'Bitiş tarihi ve saati şu andan sonra olmalıdır.',
        isError: true,
      );
      return;
    }

    final options = <dynamic>[];
    final seenNormalized = <String>{};
    for (int i = 0; i < _optionControllers.length; i++) {
      final text = _optionControllers[i].text.trim();
      if (text.isEmpty) continue;
      final normalized = text.toLowerCase();
      if (!seenNormalized.add(normalized)) {
        showMessage(
          context,
          'Aynı anket seçeneğini birden fazla kez ekleyemezsiniz: "$text"',
          isError: true,
        );
        return;
      }
      options.add({'id': 'opt_${i + 1}', 'text': text, 'votes': 0});
    }

    if (options.length < 2) {
      showMessage(
        context,
        'En az 2 farklı anket seçeneği girmelisiniz.',
        isError: true,
      );
      return;
    }

    setState(() => _isSubmittingPoll = true);
    try {
      final model = PollModel(
        id: '',
        siteId: user.siteId,
        question: _questionController.text.trim(),
        options: options,
        expiresAt: _expiresAt,
        isActive: true,
        createdBy: user.id,
        createdAt: DateTime.now(),
      );
      await appState.communityRepository.createPoll(model);
      await appState.notificationRepository.notifyRoleSafe(
        siteId: user.siteId,
        targetRole: 'all',
        title: 'Yeni Anket Yayınlandı',
        body:
            '${_clipText(model.question, maxLength: 180)} • Son tarih: ${DateFormatter.formatDateTime(model.expiresAt)}',
        type: 'poll',
      );
      if (mounted) {
        showMessage(context, 'Anket oluşturuldu.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showMessage(context, _formatError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingPoll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = AppScope.of(context).authRepository.isAdmin;
    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Duyuru / Anket Oluştur')),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Yetkisiz Erişim',
          message:
              'Sadece Site Yöneticisi (admin) duyuru veya anket oluşturabilir.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Yeni İçerik'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.campaign_outlined), text: 'Duyuru'),
            Tab(icon: Icon(Icons.poll_outlined), text: 'Anket'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildAnnouncementForm(), _buildPollForm()],
      ),
    );
  }

  Widget _buildAnnouncementForm() {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _announcementFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('announcement_title_field'),
              controller: _titleController,
              enabled: !_isSubmittingAnnouncement,
              validator: (v) => Validators.requiredText(v, 'Başlık'),
              decoration: const InputDecoration(labelText: 'Duyuru Başlığı'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: const [
                DropdownMenuItem(value: 'Genel', child: Text('Genel')),
                DropdownMenuItem(value: 'Bakım', child: Text('Bakım')),
                DropdownMenuItem(value: 'Finans', child: Text('Finans')),
                DropdownMenuItem(value: 'Acil', child: Text('Acil')),
              ],
              onChanged: _isSubmittingAnnouncement
                  ? null
                  : (val) {
                      if (val != null) setState(() => _category = val);
                    },
            ),
            if (_category == 'Acil') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.priority_high_rounded,
                      size: 18,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Acil duyurular tüm site üyelerine öncelikli bildirim olarak iletilir.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('announcement_content_field'),
              controller: _contentController,
              enabled: !_isSubmittingAnnouncement,
              maxLines: 5,
              validator: (v) => Validators.requiredText(v, 'İçerik'),
              decoration: const InputDecoration(
                labelText: 'Duyuru İçeriği',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Üstte Sabitle'),
              value: _isPinned,
              onChanged: _isSubmittingAnnouncement
                  ? null
                  : (val) => setState(() => _isPinned = val),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('publish_announcement_button'),
              onPressed: _isSubmittingAnnouncement ? null : _submitAnnouncement,
              child: _isSubmittingAnnouncement
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Duyuruyu Yayınla'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPollForm() {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isExpiryInvalid = !_expiresAt.isAfter(DateTime.now());
    final canAddOption = _optionControllers.length < _maxOptions;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _pollFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('poll_question_field'),
              controller: _questionController,
              enabled: !_isSubmittingPoll,
              validator: (v) => Validators.requiredText(v, 'Soru'),
              decoration: const InputDecoration(labelText: 'Anket Sorusu'),
            ),
            const SizedBox(height: 16),
            ...List.generate(_optionControllers.length, (idx) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: Key('poll_option_field_$idx'),
                        controller: _optionControllers[idx],
                        enabled: !_isSubmittingPoll,
                        validator: (v) =>
                            Validators.requiredText(v, 'Seçenek ${idx + 1}'),
                        decoration:
                            InputDecoration(labelText: 'Seçenek ${idx + 1}'),
                      ),
                    ),
                    if (_optionControllers.length > 2)
                      IconButton(
                        tooltip: 'Seçeneği Kaldır',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: _isSubmittingPoll
                            ? null
                            : () {
                                setState(() {
                                  _optionControllers[idx].dispose();
                                  _optionControllers.removeAt(idx);
                                });
                              },
                      ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              onPressed: _isSubmittingPoll || !canAddOption
                  ? null
                  : () => setState(
                        () => _optionControllers.add(TextEditingController()),
                      ),
              icon: const Icon(Icons.add),
              label: Text(
                canAddOption
                    ? 'Seçenek Ekle (${_optionControllers.length}/$_maxOptions)'
                    : 'Maksimum seçenek sayısına ulaşıldı',
              ),
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    key: const Key('poll_expiry_date_tile'),
                    leading: const Icon(Icons.calendar_today_outlined),
                    title: const Text('Bitiş Tarihi'),
                    subtitle: Text(DateFormatter.formatDate(_expiresAt)),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: _isSubmittingPoll ? null : _pickExpiryDate,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('poll_expiry_time_tile'),
                    leading: const Icon(Icons.schedule_outlined),
                    title: const Text('Bitiş Saati'),
                    subtitle: Text(
                      '${_expiresAt.hour.toString().padLeft(2, '0')}:${_expiresAt.minute.toString().padLeft(2, '0')}',
                    ),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: _isSubmittingPoll ? null : _pickExpiryTime,
                  ),
                ],
              ),
            ),
            if (isExpiryInvalid) ...[
              const SizedBox(height: 8),
              Text(
                'Bitiş tarihi ve saati şu andan sonra olmalıdır.',
                style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('publish_poll_button'),
              onPressed: _isSubmittingPoll ? null : _submitPoll,
              child: _isSubmittingPoll
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Anketi Oluştur'),
            ),
          ],
        ),
      ),
    );
  }
}