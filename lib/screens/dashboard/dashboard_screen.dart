// P-7.2 – StatCard tabanlı, etkileşimli, taşma korumalı ve rol bazlı özet panel (DashboardScreen)
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/announcement_model.dart';
import '../../models/apartment_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_chip.dart';
import '../admin/user_approval_screen.dart';
import '../community/poll_vote_screen.dart';
import '../community/reservations_screen.dart';
import '../finance/dues_list_screen.dart';
import '../finance/extra_charges_screen.dart';
import '../finance/payment_submit_screen.dart';
import '../maintenance/maintenance_list_screen.dart';
import '../maintenance/maintenance_staff_update_screen.dart';
import '../settings/notifications_settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _plateController = TextEditingController();
  String _lastPlateQuery = '';
  bool _searchedPlate = false;
  bool _isRefreshing = false;
  String? _loadedNotifKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = AppScope.of(context).authRepository.currentUser;
    if (user == null) {
      _loadedNotifKey = null;
      return;
    }

    final key = '${user.id}|${user.siteId}|${user.roleId}';
    if (_loadedNotifKey != key) {
      _loadedNotifKey = key;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await AppScope.read(context)
              .notificationRepository
              .loadNotifications(
                user.id,
                siteId: user.siteId,
                roleId: user.roleId,
              );
        } catch (e, st) {
          debugPrint('Bildirimler yüklenirken hata: $e\n$st');
        }
      });
    }
  }

  @override
  void dispose() {
    _plateController.dispose();
    super.dispose();
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  String _normalizePlate(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_]+'), '');
  }

  Future<void> _refreshData() async {
    if (_isRefreshing) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null) return;

    final hasSite = user.siteId.trim().isNotEmpty;
    final hasApartment =
        user.apartmentId != null && user.apartmentId!.trim().isNotEmpty;
    final apartmentFilter =
        authRepo.isResident ? user.apartmentId?.trim() : null;
    final assignedFilter =
        (authRepo.isStaff || authRepo.isGuard) ? user.id : null;

    setState(() => _isRefreshing = true);
    try {
      await Future.wait([
        if (hasSite && (authRepo.isAdmin || authRepo.isGuard))
          appState.adminRepository.loadUsers(user.siteId),
        if (hasSite && (authRepo.isAdmin || authRepo.isGuard))
          appState.adminRepository.loadBlocks(user.siteId),
        if (hasSite && authRepo.isResident && hasApartment)
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim())
        else if (hasSite && !authRepo.isResident)
          appState.adminRepository.loadApartments(user.siteId),
        if (hasSite &&
            (authRepo.isAdmin || (authRepo.isResident && hasApartment)))
          appState.financeRepository.loadAll(
            user.siteId,
            apartmentId: apartmentFilter,
          ),
        if (hasSite &&
            (authRepo.isAdmin ||
                authRepo.isStaff ||
                authRepo.isGuard ||
                (authRepo.isResident && hasApartment)))
          appState.maintenanceRepository.loadRequests(
            user.siteId,
            apartmentId: apartmentFilter,
            assignedTo: assignedFilter,
          ),
        if (hasSite)
          appState.communityRepository.loadAll(
            user.siteId,
            userId: user.id,
            roleId: user.roleId,
            apartmentId: user.apartmentId,
          ),
        appState.notificationRepository.loadNotifications(
          user.id,
          siteId: user.siteId,
          roleId: user.roleId,
        ),
      ]);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Veriler yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _searchPlate() {
    FocusScope.of(context).unfocus();
    final query = _normalizePlate(_plateController.text);
    setState(() {
      _lastPlateQuery = query;
      _searchedPlate = query.isNotEmpty;
    });
  }

  void _clearPlateSearch() {
    _plateController.clear();
    setState(() {
      _lastPlateQuery = '';
      _searchedPlate = false;
    });
  }

  List<AnnouncementModel> _sortedAnnouncements(
    List<AnnouncementModel> announcements,
  ) {
    return List<AnnouncementModel>.from(announcements)
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'Acil':
        return Colors.red;
      case 'Bakım':
        return Colors.orange;
      case 'Finans':
        return Colors.teal;
      case 'Genel':
      default:
        return Colors.indigo;
    }
  }

  void _showAnnouncementSheet(BuildContext context, AnnouncementModel item) {
    final color = _categoryColor(item.category);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (item.isPinned)
                      Icon(
                        Icons.push_pin,
                        size: 18,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    StatusChip(label: item.category, color: color),
                    Text(
                      DateFormatter.formatDateTime(item.createdAt),
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SelectableText(
                  item.title,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                SelectableText(
                  item.content,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context, List<Widget> children) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final tileExtent = (156 * textScale).clamp(150.0, 232.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final int crossAxisCount;
        if (maxWidth < 300) {
          crossAxisCount = 1;
        } else if (children.length == 2) {
          crossAxisCount = 2;
        } else if (children.length == 4) {
          crossAxisCount = maxWidth >= 880 ? 4 : 2;
        } else {
          crossAxisCount = maxWidth >= 640 ? 3 : 2;
        }

        return GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: tileExtent,
          ),
          children: children,
        );
      },
    );
  }

  Widget _buildStatTile({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
    VoidCallback? onTap,
  }) {
    final card = StatCard(
      icon: icon,
      title: title,
      value: value,
      color: color,
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: '$title: $value',
      child: Stack(
        children: [
          Positioned.fill(child: card),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightedAnnouncement(
    BuildContext context,
    List<AnnouncementModel> sortedAnnouncements,
  ) {
    AnnouncementModel? featured;
    for (final a in sortedAnnouncements) {
      if (a.category == 'Acil' || a.isPinned) {
        featured = a;
        break;
      }
    }
    if (featured == null) return const SizedBox.shrink();

    final item = featured;
    final color = _categoryColor(item.category);
    final isUrgent = item.category == 'Acil';

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withValues(alpha: 0.45)),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            foregroundColor: color,
            child: Icon(
              isUrgent ? Icons.warning_amber_rounded : Icons.push_pin_rounded,
            ),
          ),
          title: Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${item.category} • ${DateFormatter.formatDate(item.createdAt)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showAnnouncementSheet(context, item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;

    if (user == null) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.person_off_outlined,
          message: 'Kullanıcı oturumu bulunamadı.',
        ),
      );
    }

    final trimmedName = user.fullName.trim();
    final firstName = trimmedName.isEmpty
        ? 'Kullanıcı'
        : trimmedName.split(RegExp(r'\s+')).first;
    final pendingUsersCount = appState.adminRepository.users
        .where((u) => !u.isApproved)
        .length;
    final unreadCount = appState.notificationRepository.unreadCount;
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTheme.desktopBreakpoint;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Merhaba, $firstName',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              _roleLabel(user.roleId),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
        ),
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
            onPressed: _isRefreshing ? null : _refreshData,
          ),
          if (authRepo.isAdmin)
            IconButton(
              key: const Key('dashboard_user_approvals_button'),
              tooltip: 'Üye Onayları',
              icon: Badge(
                isLabelVisible: pendingUsersCount > 0,
                label: Text('$pendingUsersCount'),
                child: const Icon(Icons.how_to_reg_outlined),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const UserApprovalScreen(),
                  ),
                );
              },
            ),
          IconButton(
            key: const Key('dashboard_notifications_button'),
            tooltip: 'Bildirimler ve Ayarlar',
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationsSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 24 : 16,
            vertical: isDesktop ? 20 : 16,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (authRepo.isAdmin) _buildAdminDashboard(context),
                  if (authRepo.isResident) _buildResidentDashboard(context),
                  if (authRepo.isStaff) _buildStaffDashboard(context),
                  if (authRepo.isGuard) _buildGuardDashboard(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdminDashboard(BuildContext context) {
    final appState = AppScope.of(context);
    final totalApartments = appState.adminRepository.apartments.length;
    final pendingUsers =
        appState.adminRepository.users.where((u) => !u.isApproved).length;
    final pendingPayments = appState.financeRepository.payments
        .where((p) => p.status == 'pending')
        .length;
    final pendingReservations = appState.communityRepository.reservations
        .where((r) => r.status == 'pending')
        .length;
    final openMaintenance = appState.maintenanceRepository.requests
        .where((r) => r.status != 'resolved' && r.status != 'cancelled')
        .length;
    final netBalance = appState.financeRepository.netBalance;
    final announcements = _sortedAnnouncements(
      appState.communityRepository.announcements,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (appState.authRepository.currentSite?.isSubscriptionExpiringSoon ==
            true) ...[
          Builder(
            builder: (context) {
              final site = appState.authRepository.currentSite!;
              final days = site.daysUntilSubscriptionExpiry ?? 0;
              final expiryText = site.subscriptionExpiresAt != null
                  ? DateFormatter.formatDate(site.subscriptionExpiresAt!)
                  : '';
              return Card(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(
                    Icons.event_outlined,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                  title: Text(
                    days == 0
                        ? 'Site lisansı bugün sona eriyor'
                        : 'Site lisansı $days gün sonra sona eriyor',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                  ),
                  subtitle: Text(
                    'Bitiş tarihi: $expiryText. Kesinti yaşamamak için platform yönetimiyle iletişime geçiniz.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        _buildGrid(
          context,
          [
            _buildStatTile(
              icon: Icons.apartment_rounded,
              title: 'Toplam Daire',
              value: '$totalApartments',
              color: Colors.indigo,
            ),
            _buildStatTile(
              icon: Icons.how_to_reg_outlined,
              title: 'Onay Bekleyen Üye',
              value: '$pendingUsers',
              color: Colors.orange,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const UserApprovalScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.fact_check_outlined,
              title: 'Bekleyen Ödeme',
              value: '$pendingPayments',
              color: Colors.deepOrange,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PaymentSubmitScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.event_note_outlined,
              title: 'Bekleyen Rezervasyon',
              value: '$pendingReservations',
              color: Colors.teal,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ReservationsScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.build_circle_outlined,
              title: 'Açık Arıza',
              value: '$openMaintenance',
              color: Colors.red,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MaintenanceListScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.account_balance_wallet_rounded,
              title: 'Site Bakiyesi',
              value: DateFormatter.formatCurrency(netBalance),
              color: netBalance >= 0 ? Colors.green : Colors.red,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DuesListScreen(),
                ),
              ),
            ),
          ],
        ),
        _buildHighlightedAnnouncement(context, announcements),
      ],
    );
  }

  Widget _buildResidentDashboard(BuildContext context) {
    final appState = AppScope.of(context);
    final user = appState.authRepository.currentUser!;
    final aptId = user.apartmentId ?? '';
    final now = DateTime.now();

    final debt = aptId.isNotEmpty
        ? appState.financeRepository.remainingDebtForApartment(aptId)
        : 0.0;
    final extraDebt = aptId.isNotEmpty
        ? appState.financeRepository.extraDebtForApartment(aptId)
        : 0.0;
    final activeRequests = aptId.isNotEmpty
        ? appState.maintenanceRepository.requests
            .where(
              (r) =>
                  r.apartmentId == aptId &&
                  r.status != 'resolved' &&
                  r.status != 'cancelled',
            )
            .length
        : 0;
    final upcomingReservations = appState.communityRepository.reservations
        .where(
          (res) =>
              (res.userId == user.id ||
                  (aptId.isNotEmpty && res.apartmentId == aptId)) &&
              res.status == 'confirmed' &&
              res.endTime.isAfter(now),
        )
        .length;
    final pendingReservations = appState.communityRepository.reservations
        .where(
          (res) =>
              (res.userId == user.id ||
                  (aptId.isNotEmpty && res.apartmentId == aptId)) &&
              res.status == 'pending',
        )
        .length;
    final unvotedPollsCount = appState.communityRepository.polls
        .where(
          (p) =>
              p.isActive &&
              !p.expiresAt.isBefore(now) &&
              !appState.communityRepository.hasUserVoted(p.id, user.id),
        )
        .length;
    final announcements = _sortedAnnouncements(
      appState.communityRepository.announcements,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (aptId.isEmpty) ...[
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(
                Icons.info_outline,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              title: Text(
                'Daire Ataması Bekleniyor',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
              subtitle: Text(
                'Borç ve arıza bilgilerinizi görebilmek için site yöneticisinin hesabınıza daire ataması gerekiyor.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _buildGrid(
          context,
          [
            _buildStatTile(
              icon: Icons.payments_outlined,
              title: 'Güncel Aidat Borcu',
              value: DateFormatter.formatCurrency(debt),
              color: debt > 0 ? Colors.red : Colors.green,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DuesListScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.receipt_long_outlined,
              title: 'Ek Ödeme / Arıza',
              value: DateFormatter.formatCurrency(extraDebt),
              color: extraDebt > 0 ? Colors.deepPurple : Colors.green,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ExtraChargesScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.build_outlined,
              title: 'Aktif Arıza Taleplerim',
              value: '$activeRequests',
              color: Colors.orange,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MaintenanceListScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.event_available_outlined,
              title: 'Yaklaşan Rezervasyon',
              value: '$upcomingReservations',
              color: Colors.indigo,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ReservationsScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.hourglass_top_rounded,
              title: 'Bekleyen Rezervasyon',
              value: '$pendingReservations',
              color: Colors.teal,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ReservationsScreen(),
                ),
              ),
            ),
          ],
        ),
        if (unvotedPollsCount > 0) ...[
          const SizedBox(height: 16),
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              leading: Icon(
                Icons.poll_outlined,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
              title: Text(
                '$unvotedPollsCount aktif anket oyunuzu bekliyor',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              trailing: Icon(
                Icons.chevron_right,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PollVoteScreen(),
                ),
              ),
            ),
          ),
        ],
        _buildHighlightedAnnouncement(context, announcements),
      ],
    );
  }

  Widget _buildStaffDashboard(BuildContext context) {
    final appState = AppScope.of(context);
    final user = appState.authRepository.currentUser!;

    final assigned = appState.maintenanceRepository.requests
        .where(
          (r) =>
              r.assignedTo == user.id &&
              r.status != 'resolved' &&
              r.status != 'cancelled',
        )
        .toList();
    final highPriority = assigned.where((r) => r.priority == 'high').length;
    final announcements = _sortedAnnouncements(
      appState.communityRepository.announcements,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildGrid(
          context,
          [
            _buildStatTile(
              icon: Icons.assignment_ind_outlined,
              title: 'Bana Atanan Arızalar',
              value: '${assigned.length}',
              color: Colors.indigo,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MaintenanceListScreen(),
                ),
              ),
            ),
            _buildStatTile(
              icon: Icons.priority_high_rounded,
              title: 'Yüksek Öncelikli İşler',
              value: '$highPriority',
              color: Colors.red,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MaintenanceListScreen(),
                ),
              ),
            ),
          ],
        ),
        _buildHighlightedAnnouncement(context, announcements),
      ],
    );
  }

  Widget _buildGuardDashboard(BuildContext context) {
    final appState = AppScope.of(context);
    final apartments = appState.adminRepository.apartments;
    final blockNames = <String, String>{
      for (final b in appState.adminRepository.blocks) b.id: b.name.trim(),
    };
    final users = appState.adminRepository.users;
    final currentUserId = appState.authRepository.currentUser?.id ?? '';
    final assignedTasks = appState.maintenanceRepository.requests
        .where(
          (r) =>
              r.assignedTo == currentUserId &&
              r.status != 'resolved' &&
              r.status != 'cancelled',
        )
        .toList();
    final announcements = _sortedAnnouncements(
      appState.communityRepository.announcements,
    ).take(5).toList();

    final matches = <ApartmentModel>[];
    if (_searchedPlate && _lastPlateQuery.isNotEmpty) {
      for (final apt in apartments) {
        final hasPlate = apt.licensePlates.any((p) {
          final norm = _normalizePlate(p);
          return norm == _lastPlateQuery || norm.contains(_lastPlateQuery);
        });
        if (hasPlate) {
          matches.add(apt);
        }
      }
    }

    List<UserModel> residentsOf(String apartmentId) {
      return users
          .where(
            (u) => u.isApproved && u.isActive && u.apartmentId == apartmentId,
          )
          .toList();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Hızlı Araç Plaka Sorgulama',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('guard_plate_search_field'),
                        controller: _plateController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Örn: 34 ABC 123',
                          prefixIcon: const Icon(Icons.directions_car_outlined),
                          suffixIcon: _plateController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Temizle',
                                  icon: const Icon(Icons.clear),
                                  onPressed: _clearPlateSearch,
                                )
                              : null,
                        ),
                        onChanged: (val) {
                          setState(() {
                            if (val.trim().isEmpty) {
                              _lastPlateQuery = '';
                              _searchedPlate = false;
                            }
                          });
                        },
                        onSubmitted: (_) => _searchPlate(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('guard_plate_search_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(84, 48),
                      ),
                      onPressed: _searchPlate,
                      child: const Text('Sorgula'),
                    ),
                  ],
                ),
                if (_searchedPlate) ...[
                  const SizedBox(height: 12),
                  if (matches.isNotEmpty)
                    ...matches.map((apt) {
                      final aptResidents = residentsOf(apt.id);
                      final residentSummary = aptResidents
                          .map(
                            (r) => r.phone.trim().isNotEmpty
                                ? '${r.fullName} (${r.phone.trim()})'
                                : r.fullName,
                          )
                          .join(', ');
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            const Icon(Icons.check_circle, color: Colors.green),
                        title: Text(
                          (blockNames[apt.blockId] ?? '').isNotEmpty
                              ? '${blockNames[apt.blockId]} • Daire No: ${apt.doorNumber}'
                              : 'Daire No: ${apt.doorNumber}',
                        ),
                        subtitle: Text(
                          'Kat ${apt.floor} • Kayıtlı Araç'
                          '${residentSummary.isNotEmpty ? '\n$residentSummary' : ''}',
                        ),
                      );
                    })
                  else
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.cancel, color: Colors.red),
                      title: Text('Kayıtlı plaka bulunamadı.'),
                      subtitle: Text('Misafir araç olabilir, teyit alınız.'),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAssignedTasksSection(context, assignedTasks),
                ),
                const SizedBox(height: 8),
                if (assignedTasks.isEmpty)
                  const Text('Üzerinizde açık görev bulunmuyor.')
                else
                  ...assignedTasks.take(3).map((task) {
                final statusText = switch (task.status) {
                  'assigned' => 'Atandı',
                  'in_progress' => 'İşlemde',
                  _ => 'Açık',
                };
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<String>(
                        builder: (_) => MaintenanceStaffUpdateScreen(request: task),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '• ${task.title} ($statusText)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Son Duyurular',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (announcements.isEmpty)
          const EmptyState(
            icon: Icons.campaign_outlined,
            message: 'Henüz duyuru bulunmuyor.',
          )
        else
          ...announcements.map((a) {
            final color = _categoryColor(a.category);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.14),
                  foregroundColor: color,
                  child: Icon(
                    a.isPinned
                        ? Icons.push_pin_rounded
                        : a.category == 'Acil'
                            ? Icons.warning_amber_rounded
                            : Icons.campaign_rounded,
                  ),
                ),
                title: Text(
                  a.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${a.category} • ${DateFormatter.formatDate(a.createdAt)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showAnnouncementSheet(context, a),
              ),
            );
          }),
      ],
    );
  }

Widget _buildAssignedTasksSection(
BuildContext context,
List<dynamic> tasks,
) {
return Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Row(
      children: [
        Expanded(
          child: Text(
            'Atanan Görevler',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Text(
          '${tasks.length} aktif',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
    const SizedBox(height: 8),
    if (tasks.isEmpty)
      const Text('Üzerinizde açık görev bulunmuyor.')
    else
      ...tasks.take(3).map((task) {
        final status = (task.status ?? '').toString();
        final title = (task.title ?? '').toString();
        final statusText = switch (status) {
          'in_progress' => 'İşlemde',
          'assigned' => 'Atandı',
          _ => status,
        };
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<String>(
              builder: (_) => MaintenanceStaffUpdateScreen(request: task),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '• $title ($statusText)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        );
      }),
  ],
);
}
  String _roleLabel(String roleId) {
    switch (roleId) {
      case 'admin':
        return 'Site Yöneticisi';
      case 'staff':
        return 'Teknik Personel';
      case 'guard':
        return 'Güvenlik Görevlisi';
      default:
        return 'Daire Sakini';
    }
  }
}
