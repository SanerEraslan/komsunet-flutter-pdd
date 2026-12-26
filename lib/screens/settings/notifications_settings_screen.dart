// P-11.5 – Filtreli, sıralı, hata ve çift tıklama korumalı bildirim listesi ve ayarlar ekranı
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../models/notification_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  String _selectedFilter = 'all';
  bool _isRefreshing = false;
  bool _isMarkingAllRead = false;
  final Set<String> _markingReadIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadNotifications());
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _loadNotifications({bool force = false}) async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;

    final notifRepo = appState.notificationRepository;
    if (!force && (notifRepo.isLoading || notifRepo.notifications.isNotEmpty)) {
      return;
    }

    if (force) setState(() => _isRefreshing = true);
    try {
      await notifRepo.loadNotifications(
        user.id,
        siteId: user.siteId,
        roleId: user.roleId,
      );
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Bildirimler yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted && force) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _markAsRead(NotificationModel notification, String userId) async {
    if (userId.isEmpty || _markingReadIds.contains(notification.id)) return;
    setState(() => _markingReadIds.add(notification.id));
    try {
      await AppScope.read(context)
          .notificationRepository
          .markAsRead(notification.id, userId: userId);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Bildirim güncellenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _markingReadIds.remove(notification.id));
    }
  }

  Future<void> _markAllAsRead(String userId) async {
    if (userId.isEmpty || _isMarkingAllRead) return;
    setState(() => _isMarkingAllRead = true);
    try {
      await AppScope.read(context)
          .notificationRepository
          .markAllAsRead(userId: userId);
      if (mounted) {
        showMessage(context, 'Tüm bildirimler okundu olarak işaretlendi.');
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Bildirimler güncellenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isMarkingAllRead = false);
    }
  }

  bool _matchesFilter(NotificationModel n, String filter, String userId) {
    final isRead = userId.isNotEmpty ? n.isReadBy(userId) : n.isRead;
    switch (filter) {
      case 'unread':
        return !isRead;
      case 'personal':
        return !n.isBroadcast;
      case 'finance':
        return n.type == 'payment' || n.type == 'dues';
      case 'maintenance':
        return n.type == 'maintenance';
      case 'community':
        return n.type == 'announcement' ||
            n.type == 'poll' ||
            n.type == 'reservation';
      case 'all':
      default:
        return true;
    }
  }

  IconData _iconForType(String? type, bool isRead) {
    switch (type) {
      case 'payment':
        return Icons.payments_outlined;
      case 'dues':
        return Icons.receipt_long_outlined;
      case 'reservation':
        return Icons.event_available_outlined;
      case 'announcement':
        return Icons.campaign_outlined;
      case 'poll':
        return Icons.poll_outlined;
      case 'user':
        return Icons.manage_accounts_outlined;
      case 'maintenance':
        return Icons.build_outlined;
      default:
        return isRead
            ? Icons.mark_email_read_outlined
            : Icons.notifications_active_outlined;
    }
  }

  Color _colorForType(String? type, bool isRead, ColorScheme colorScheme) {
    if (isRead) return colorScheme.outline;
    switch (type) {
      case 'payment':
        return Colors.green;
      case 'dues':
        return Colors.orange;
      case 'reservation':
        return Colors.teal;
      case 'announcement':
        return Colors.indigo;
      case 'poll':
        return Colors.deepPurple;
      case 'user':
        return Colors.blueGrey;
      case 'maintenance':
        return Colors.red;
      default:
        return colorScheme.primary;
    }
  }

  String _broadcastLabel(NotificationModel n) {
    switch (n.targetRole) {
      case 'admin':
        return 'Yönetim';
      case 'resident':
        return 'Daire Sakinleri';
      case 'staff':
        return 'Personel';
      case 'guard':
        return 'Güvenlik';
      case 'all':
        return 'Genel';
      default:
        return 'Özel';
    }
  }

  Color _broadcastColor(String? targetRole) {
    switch (targetRole) {
      case 'admin':
        return Colors.deepOrange;
      case 'staff':
        return Colors.teal;
      case 'guard':
        return Colors.blueGrey;
      case 'resident':
      case 'all':
      default:
        return Colors.indigo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final notifRepo = appState.notificationRepository;
    final user = appState.authRepository.currentUser;
    final userId = user?.id ?? '';
    final isDark = appState.isDarkMode(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final sortedNotifications = List<NotificationModel>.from(
      notifRepo.notifications,
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final unreadCount = userId.isNotEmpty
        ? sortedNotifications.where((n) => !n.isReadBy(userId)).length
        : notifRepo.unreadCount;

    final candidateFilters = const [
      (key: 'all', label: 'Tümü', alwaysShow: true),
      (key: 'unread', label: 'Okunmamış', alwaysShow: true),
      (key: 'personal', label: 'Özel', alwaysShow: false),
      (key: 'finance', label: 'Finans', alwaysShow: false),
      (key: 'maintenance', label: 'Arıza', alwaysShow: false),
      (key: 'community', label: 'Topluluk', alwaysShow: false),
    ];

    final visibleFilters = candidateFilters.where((spec) {
      if (spec.alwaysShow) return true;
      return sortedNotifications.any((n) => _matchesFilter(n, spec.key, userId));
    }).toList();

    final activeFilter = visibleFilters.any((f) => f.key == _selectedFilter)
        ? _selectedFilter
        : 'all';

    final filteredNotifications = sortedNotifications
        .where((n) => _matchesFilter(n, activeFilter, userId))
        .toList();

    final showBlockingLoading =
        notifRepo.isLoading && sortedNotifications.isEmpty;
    final showBlockingError =
        notifRepo.error != null && sortedNotifications.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bildirimler ve Ayarlar'),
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
            onPressed:
                _isRefreshing ? null : () => _loadNotifications(force: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadNotifications(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('settings_dark_mode_switch'),
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Koyu Tema'),
                    subtitle: Text(
                      isDark ? 'Koyu görünüm etkin' : 'Açık görünüm etkin',
                    ),
                    value: isDark,
                    onChanged: (_) => appState.toggleTheme(
                      platformBrightness:
                          MediaQuery.platformBrightnessOf(context),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: const Text('KomşuNet Hakkında'),
                    subtitle: const Text(
                      'Sürüm 1.0.0 • Akıllı Site ve Apartman Yönetim Sistemi',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showAboutDialog(
                      context: context,
                      applicationName: 'KomşuNet',
                      applicationVersion: '1.0.0',
                      applicationIcon: Icon(
                        Icons.apartment_rounded,
                        size: 36,
                        color: colorScheme.primary,
                      ),
                      children: const [
                        Text('Akıllı Site ve Apartman Yönetim Sistemi'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    unreadCount > 0
                        ? 'Bildirimler ($unreadCount okunmamış)'
                        : 'Bildirimler',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (unreadCount > 0 && userId.isNotEmpty)
                  TextButton.icon(
                    key: const Key('mark_all_notifications_read'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _isMarkingAllRead
                        ? null
                        : () => _markAllAsRead(userId),
                    icon: _isMarkingAllRead
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.done_all, size: 18),
                    label: const Text('Tümünü Okundu Yap'),
                  ),
              ],
            ),
            if (notifRepo.error != null && sortedNotifications.isNotEmpty) ...[
              const SizedBox(height: 8),
              Card(
                color: colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(
                    Icons.error_outline,
                    color: colorScheme.onErrorContainer,
                  ),
                  title: Text(
                    notifRepo.error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                  trailing: TextButton(
                    onPressed: () => _loadNotifications(force: true),
                    child: const Text('Tekrar Dene'),
                  ),
                ),
              ),
            ],
            if (user == null) ...[
              const SizedBox(height: 12),
              const EmptyState(
                icon: Icons.person_off_outlined,
                message: 'Bildirimleri görmek için oturum açmanız gerekiyor.',
              ),
            ] else if (showBlockingLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: LoadingView(message: 'Bildirimler yükleniyor...'),
              )
            else if (showBlockingError)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: ErrorView(
                  message: notifRepo.error!,
                  onRetry: () => _loadNotifications(force: true),
                ),
              )
            else if (sortedNotifications.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: EmptyState(
                  icon: Icons.notifications_none_rounded,
                  message: 'Henüz bildiriminiz bulunmuyor.',
                ),
              )
            else ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: visibleFilters.map((spec) {
                    final count = sortedNotifications
                        .where((n) => _matchesFilter(n, spec.key, userId))
                        .length;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          count > 0 ? '${spec.label} ($count)' : spec.label,
                        ),
                        selected: activeFilter == spec.key,
                        onSelected: (_) =>
                            setState(() => _selectedFilter = spec.key),
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (filteredNotifications.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      EmptyState(
                        icon: activeFilter == 'unread'
                            ? Icons.mark_email_read_outlined
                            : Icons.filter_alt_off_outlined,
                        message: activeFilter == 'unread'
                            ? 'Okunmamış bildiriminiz bulunmuyor.'
                            : 'Seçilen filtreye uygun bildirim bulunmuyor.',
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            setState(() => _selectedFilter = 'all'),
                        child: const Text('Tümünü Göster'),
                      ),
                    ],
                  ),
                )
              else
                ...filteredNotifications.map((n) {
                  final isRead =
                      userId.isNotEmpty ? n.isReadBy(userId) : n.isRead;
                  final isMarking = _markingReadIds.contains(n.id);
                  final accentColor = _colorForType(
                    n.type,
                    isRead,
                    colorScheme,
                  );

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: isRead
                        ? null
                        : colorScheme.primaryContainer.withValues(alpha: 0.3),
                    child: InkWell(
                      key: Key('notification_item_${n.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: (!isRead && userId.isNotEmpty && !isMarking)
                          ? () => _markAsRead(n, userId)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: isRead
                                  ? colorScheme.surfaceContainerHighest
                                  : accentColor.withValues(alpha: 0.14),
                              foregroundColor: accentColor,
                              child: isMarking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      _iconForType(n.type, isRead),
                                      size: 20,
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (!isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          margin: const EdgeInsets.only(
                                            top: 7,
                                            right: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      Expanded(
                                        child: Text(
                                          n.title,
                                          style: textTheme.bodyLarge?.copyWith(
                                            fontWeight: isRead
                                                ? FontWeight.normal
                                                : FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(n.body, style: textTheme.bodyMedium),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (n.isBroadcast)
                                        StatusChip(
                                          label: _broadcastLabel(n),
                                          color: _broadcastColor(n.targetRole),
                                        ),
                                      Text(
                                        DateFormatter.formatDateTime(
                                          n.createdAt,
                                        ),
                                        style: textTheme.bodySmall?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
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