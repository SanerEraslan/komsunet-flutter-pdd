// P-7.9 – PlatformAdminScreen sekmeleri (Davet Kodları, Platform Duyuruları ve Denetim Günlüğü)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/admin_invite_model.dart';
import '../../models/site_model.dart';
import '../../providers/app_scope.dart';

const ButtonStyle compactButtonStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(0, 40)),
);

String formatPlatformError(Object error) {
  final text = error.toString().trim();
  if (text.startsWith('Exception: ')) {
    return text.substring('Exception: '.length);
  }
  return text;
}

String formatDateShort(DateTime date) {
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$d.$m.${date.year}';
}

String formatDateTimeShort(DateTime date) {
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '${formatDateShort(date)} $hh:$mm';
}

class PlatformBadgeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const PlatformBadgeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foregroundColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showCreateInviteDialog(BuildContext context) async {
  final appState = AppScope.read(context);
  final activeSites = appState.adminRepository.sites
      .where((s) => s.isAccessible)
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  if (activeSites.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Davet kodu üretmek için önce aktif ve lisansı geçerli bir site ekleyin.',
        ),
      ),
    );
    return;
  }

  final form = await showDialog<_InviteFormData>(
    context: context,
    builder: (_) => _CreateInviteDialog(sites: activeSites),
  );
  if (form == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final actor = appState.authRepository.currentUser;
  final siteName = activeSites
      .firstWhere((s) => s.id == form.siteId, orElse: () => activeSites.first)
      .name;
  try {
    final invite = await appState.adminRepository.createAdminInvite(
      siteId: form.siteId,
      validDays: form.validDays,
      note: form.note,
      siteName: siteName,
      actorId: actor?.id ?? '',
      actorName: actor?.fullName ?? actor?.email ?? '',
    );
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: invite.code));
      copied = true;
    } on Object catch (_) {
      copied = false;
    }
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          copied
              ? 'Kod oluşturuldu ve kopyalandı: ${invite.code}'
              : 'Kod oluşturuldu: ${invite.code}',
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text('Kod oluşturulamadı: ${formatPlatformError(e)}')),
    );
  }
}

Future<void> showSendAnnouncementDialog(BuildContext context) async {
  final appState = AppScope.read(context);
  final activeSites = appState.adminRepository.sites
      .where((s) => s.isActive)
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  if (activeSites.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Duyuru gönderilecek aktif site yok.')),
    );
    return;
  }

  final form = await showDialog<_AnnouncementFormData>(
    context: context,
    builder: (_) => _SendAnnouncementDialog(sites: activeSites),
  );
  if (form == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final actor = appState.authRepository.currentUser;
  try {
    await appState.adminRepository.recordPlatformAnnouncement(
      title: form.title,
      body: form.body,
      targetSiteIds: form.targetSiteIds,
      actorId: actor?.id ?? '',
      actorName: actor?.fullName ?? actor?.email ?? '',
    );
    await Future.wait(
      form.targetSiteIds.map(
        (siteId) => appState.notificationRepository.notifyRoleSafe(
          siteId: siteId,
          targetRole: 'admin',
          title: '[Platform] ${form.title}',
          body: form.body,
          type: 'system',
        ),
      ),
    );
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Duyuru ${form.targetSiteIds.length} sitenin yöneticilerine gönderildi.',
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('Duyuru gönderilemedi: ${formatPlatformError(e)}'),
      ),
    );
  }
}

class PlatformInvitesTab extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final String? tabError;

  const PlatformInvitesTab({
    super.key,
    required this.onRefresh,
    this.tabError,
  });

  Future<void> _revokeInvite(
    BuildContext context,
    AdminInviteModel invite,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kurulum Kodunu İptal Et'),
        content: Text(
          '${invite.code} kodu artık kullanılamayacak. Onaylıyor musunuz?',
        ),
        actions: [
          TextButton(
            style: compactButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: compactButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('İptal Et'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.revokeAdminInvite(
        code: invite.code,
        siteId: invite.siteId,
        actorId: actor?.id ?? '',
        actorName: actor?.fullName ?? actor?.email ?? '',
      );
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Kod iptal edildi.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('İptal edilemedi: ${formatPlatformError(e)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminRepo = AppScope.of(context).adminRepository;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final siteNames = {for (final s in adminRepo.sites) s.id: s.name};
    final invites = adminRepo.adminInvites;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          if (tabError != null) _TabErrorCard(message: tabError!),
          Card(
            color: colorScheme.surfaceContainerHighest,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Yol B: Üretilen tek kullanımlık kurulum kodunu yeni site yöneticisine iletin. Kayıt Ol ekranında "Site Yöneticisi (Kurulum Kodu)" seçilerek kullanıldığında hesap doğrudan onaylanır.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (invites.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    Icons.vpn_key_outlined,
                    size: 46,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Henüz üretilmiş kurulum kodu yok.',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            )
          else
            for (final invite in invites)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              invite.code,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          PlatformBadgeChip(
                            icon: invite.isUsable
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                            label: invite.statusLabel,
                            backgroundColor: invite.isUsable
                                ? colorScheme.primaryContainer
                                : invite.used
                                    ? colorScheme.secondaryContainer
                                    : colorScheme.errorContainer,
                            foregroundColor: invite.isUsable
                                ? colorScheme.onPrimaryContainer
                                : invite.used
                                    ? colorScheme.onSecondaryContainer
                                    : colorScheme.onErrorContainer,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Site: ${siteNames[invite.siteId] ?? invite.siteId}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      Text(
                        'Son Geçerlilik: ${formatDateTimeShort(invite.expiresAt)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (invite.note.isNotEmpty)
                        Text(
                          'Not: ${invite.note}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            style: compactButtonStyle,
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              await Clipboard.setData(
                                ClipboardData(text: invite.code),
                              );
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Kurulum kodu kopyalandı.'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 18),
                            label: const Text('Kopyala'),
                          ),
                          if (invite.isUsable)
                            TextButton.icon(
                              style: compactButtonStyle,
                              onPressed: () => _revokeInvite(context, invite),
                              icon: const Icon(Icons.block, size: 18),
                              label: const Text('İptal Et'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class PlatformAnnouncementsTab extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final String? tabError;

  const PlatformAnnouncementsTab({
    super.key,
    required this.onRefresh,
    this.tabError,
  });

  @override
  Widget build(BuildContext context) {
    final adminRepo = AppScope.of(context).adminRepository;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final list = adminRepo.platformAnnouncements;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          if (tabError != null) _TabErrorCard(message: tabError!),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 46,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Henüz gönderilmiş platform duyurusu yok.',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            )
          else
            for (final item in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(item.body, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          PlatformBadgeChip(
                            icon: Icons.apartment,
                            label: '${item.recipientSiteCount} site',
                            backgroundColor: colorScheme.secondaryContainer,
                            foregroundColor: colorScheme.onSecondaryContainer,
                          ),
                          PlatformBadgeChip(
                            icon: Icons.schedule,
                            label: formatDateTimeShort(item.createdAt),
                            backgroundColor:
                                colorScheme.surfaceContainerHighest,
                            foregroundColor: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class PlatformAuditLogsTab extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final String? tabError;

  const PlatformAuditLogsTab({
    super.key,
    required this.onRefresh,
    this.tabError,
  });

  @override
  State<PlatformAuditLogsTab> createState() => _PlatformAuditLogsTabState();
}

class _PlatformAuditLogsTabState extends State<PlatformAuditLogsTab> {
  String _filterType = 'all';

  @override
  Widget build(BuildContext context) {
    final adminRepo = AppScope.of(context).adminRepository;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final logs = adminRepo.auditLogs.where((log) {
      if (_filterType == 'all') return true;
      return log.targetType == _filterType;
    }).toList();

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (widget.tabError != null) _TabErrorCard(message: widget.tabError!),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in const [
                ('all', 'Tümü'),
                ('site', 'Site'),
                ('block', 'Blok'),
                ('user', 'Kullanıcı'),
                ('invite', 'Kod'),
                ('announcement', 'Duyuru'),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _filterType == entry.$1,
                  onSelected: (_) => setState(() => _filterType = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    Icons.history_outlined,
                    size: 46,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Bu filtreye ait denetim kaydı yok.',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            )
          else
            for (final log in logs)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    foregroundColor: colorScheme.onSurfaceVariant,
                    child: Icon(
                      switch (log.targetType) {
                        'site' => Icons.apartment,
                        'block' => Icons.domain,
                        'user' => Icons.person,
                        'invite' => Icons.vpn_key,
                        'announcement' => Icons.campaign,
                        _ => Icons.history,
                      },
                      size: 20,
                    ),
                  ),
                  title: Text(
                    log.summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    '${log.actorName} • ${formatDateTimeShort(log.createdAt)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _TabErrorCard extends StatelessWidget {
  final String message;

  const _TabErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message,
          style: TextStyle(color: colorScheme.onErrorContainer),
        ),
      ),
    );
  }
}

class _InviteFormData {
  final String siteId;
  final int validDays;
  final String note;

  const _InviteFormData({
    required this.siteId,
    required this.validDays,
    required this.note,
  });
}

class _CreateInviteDialog extends StatefulWidget {
  final List<SiteModel> sites;

  const _CreateInviteDialog({required this.sites});

  @override
  State<_CreateInviteDialog> createState() => _CreateInviteDialogState();
}

class _CreateInviteDialogState extends State<_CreateInviteDialog> {
  final _noteController = TextEditingController();
  late String _siteId;
  int _validDays = 7;

  @override
  void initState() {
    super.initState();
    _siteId = widget.sites.first.id;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni Kurulum Kodu'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _siteId,
              decoration: const InputDecoration(
                labelText: 'Site',
                border: OutlineInputBorder(),
              ),
              items: widget.sites
                  .map(
                    (s) => DropdownMenuItem(value: s.id, child: Text(s.name)),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _siteId = v);
              },
            ),
            const SizedBox(height: 12),
            const Text('Geçerlilik Süresi'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final days in const [1, 7, 14, 30])
                  ChoiceChip(
                    label: Text('$days gün'),
                    selected: _validDays == days,
                    onSelected: (_) => setState(() => _validDays = days),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Not (ör. Ahmet Bey için)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: compactButtonStyle,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: compactButtonStyle,
          onPressed: () => Navigator.of(context).pop(
            _InviteFormData(
              siteId: _siteId,
              validDays: _validDays,
              note: _noteController.text.trim(),
            ),
          ),
          child: const Text('Kod Üret'),
        ),
      ],
    );
  }
}

class _AnnouncementFormData {
  final String title;
  final String body;
  final List<String> targetSiteIds;

  const _AnnouncementFormData({
    required this.title,
    required this.body,
    required this.targetSiteIds,
  });
}

class _SendAnnouncementDialog extends StatefulWidget {
  final List<SiteModel> sites;

  const _SendAnnouncementDialog({required this.sites});

  @override
  State<_SendAnnouncementDialog> createState() =>
      _SendAnnouncementDialogState();
}

class _SendAnnouncementDialogState extends State<_SendAnnouncementDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  bool _sendToAll = true;
  final Set<String> _selectedIds = {};

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final targetIds = _sendToAll
        ? widget.sites.map((s) => s.id).toList()
        : _selectedIds.toList();
    if (targetIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('En az bir site seçmelisiniz.')),
      );
      return;
    }
    Navigator.of(context).pop(
      _AnnouncementFormData(
        title: _titleController.text.trim(),
        body: _bodyController.text.trim(),
        targetSiteIds: targetIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Platform Duyurusu Gönder'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Başlık *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Başlık zorunludur.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _bodyController,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Duyuru Metni *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Metin zorunludur.'
                    : null,
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Tüm aktif siteler (${widget.sites.length})'),
                value: _sendToAll,
                onChanged: (v) => setState(() => _sendToAll = v),
              ),
              if (!_sendToAll)
                for (final site in widget.sites)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      site.isActive && !site.isAccessible
                          ? '${site.name} (Lisansı Doldu)'
                          : site.name,
                    ),
                    value: _selectedIds.contains(site.id),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _selectedIds.add(site.id);
                        } else {
                          _selectedIds.remove(site.id);
                        }
                      });
                    },
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          style: compactButtonStyle,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: compactButtonStyle,
          onPressed: _submit,
          child: const Text('Gönder'),
        ),
      ],
    );
  }
}
