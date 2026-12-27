// P-7.1 – Role göre alt menülü, canlı rozetli ve güvenli yüklemeli ana kabuk (HomeShell)
import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../community/announcements_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../finance/dues_list_screen.dart';
import '../maintenance/maintenance_list_screen.dart';
import '../profile/profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  String? _lastLoadedSessionKey;
  String? _scheduledReloadKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialData());
  }

  String _sessionKeyFor(UserModel user) {
    return '${user.id}|${user.siteId}|${user.roleId}|${user.apartmentId ?? ''}';
  }

  Future<void> _runSafe(Future<void> task, String label) async {
    try {
      await task;
    } catch (e, st) {
      debugPrint('HomeShell ($label) yüklenirken hata: $e\n$st');
    }
  }

  Future<void> _loadInitialData({bool force = false}) async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null) {
      _lastLoadedSessionKey = null;
      _scheduledReloadKey = null;
      return;
    }

    final sessionKey = _sessionKeyFor(user);
    _scheduledReloadKey = null;
    if (!force && _lastLoadedSessionKey == sessionKey) return;
    _lastLoadedSessionKey = sessionKey;

    final hasSite = user.siteId.trim().isNotEmpty;
    final hasApartment =
        user.apartmentId != null && user.apartmentId!.trim().isNotEmpty;
    final apartmentFilter = authRepo.isResident ? user.apartmentId : null;
    final assignedFilter =
        (authRepo.isStaff || authRepo.isGuard) ? user.id : null;

    final shouldLoadFinance =
        hasSite && (authRepo.isAdmin || (authRepo.isResident && hasApartment));
    final shouldLoadMaintenance = hasSite &&
        (authRepo.isAdmin ||
            authRepo.isStaff ||
            authRepo.isGuard ||
            (authRepo.isResident && hasApartment));

    await Future.wait<void>([
      if (hasSite && (authRepo.isAdmin || authRepo.isGuard))
        _runSafe(
          appState.adminRepository.loadUsers(user.siteId),
          'users',
        ),
      if (hasSite && authRepo.isResident && hasApartment)
        _runSafe(
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim()),
          'apartments',
        )
      else if (hasSite)
        _runSafe(
          appState.adminRepository.loadApartments(user.siteId),
          'apartments',
        ),
      if (shouldLoadFinance)
        _runSafe(
          appState.financeRepository.loadAll(
            user.siteId,
            apartmentId: apartmentFilter,
          ),
          'finance',
        )
      else
        _runSafe(appState.financeRepository.clear(), 'finance.clear'),
      if (shouldLoadMaintenance)
        _runSafe(
          appState.maintenanceRepository.loadRequests(
            user.siteId,
            apartmentId: apartmentFilter,
            assignedTo: assignedFilter,
          ),
          'maintenance',
        )
      else
        _runSafe(
          appState.maintenanceRepository.clear(),
          'maintenance.clear',
        ),
      if (hasSite)
        _runSafe(
          appState.communityRepository.loadAll(user.siteId),
          'community',
        )
      else
        _runSafe(appState.communityRepository.clear(), 'community.clear'),
      _runSafe(
        appState.notificationRepository.loadNotifications(
          user.id,
          siteId: user.siteId,
          roleId: user.roleId,
        ),
        'notifications',
      ),
    ]);
  }

  Widget _buildNavIcon(IconData icon, int badgeCount) {
    if (badgeCount <= 0) return Icon(icon);
    return Badge(
      label: Text(badgeCount > 99 ? '99+' : '$badgeCount'),
      child: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;

    if (user == null) {
      _lastLoadedSessionKey = null;
      _scheduledReloadKey = null;
    } else {
      final currentKey = _sessionKeyFor(user);
      if (_lastLoadedSessionKey != currentKey &&
          _scheduledReloadKey != currentKey) {
        _scheduledReloadKey = currentKey;
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialData());
      }
    }

    final pendingPaymentsCount = authRepo.isAdmin
        ? appState.financeRepository.payments.where((p) => p.isPending).length
        : 0;

    final pendingReservationsCount = authRepo.isAdmin
        ? appState.communityRepository.reservations
            .where((r) => r.status == 'pending')
            .length
        : 0;

    final now = DateTime.now();
    final unvotedActivePollsCount = (user != null && authRepo.isResident)
        ? appState.communityRepository.polls
            .where(
              (p) =>
                  p.isActive &&
                  !p.expiresAt.isBefore(now) &&
                  !appState.communityRepository.hasUserVoted(p.id, user.id),
            )
            .length
        : 0;

    final communityBadge =
        authRepo.isAdmin ? pendingReservationsCount : unvotedActivePollsCount;

    final navItems = _buildNavItems(
      isAdmin: authRepo.isAdmin,
      isStaff: authRepo.isStaff,
      isGuard: authRepo.isGuard,
      financeBadge: pendingPaymentsCount,
      communityBadge: communityBadge,
    );

    final safeIndex = _selectedIndex >= navItems.length ? 0 : _selectedIndex;

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: navItems.map((item) => item.page).toList(),
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('home_navigation_bar'),
        selectedIndex: safeIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: navItems
            .map(
              (item) => NavigationDestination(
                icon: _buildNavIcon(item.icon, item.badgeCount),
                selectedIcon: _buildNavIcon(item.selectedIcon, item.badgeCount),
                label: item.label,
              ),
            )
            .toList(),
      ),
    );
  }

  List<_NavItem> _buildNavItems({
    required bool isAdmin,
    required bool isStaff,
    required bool isGuard,
    required int financeBadge,
    required int communityBadge,
  }) {
    if (isAdmin) {
      return [
        const _NavItem(
          label: 'Panel',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
          page: DashboardScreen(),
        ),
        _NavItem(
          label: 'Finans',
          icon: Icons.account_balance_wallet_outlined,
          selectedIcon: Icons.account_balance_wallet,
          page: const DuesListScreen(),
          badgeCount: financeBadge,
        ),
        const _NavItem(
          label: 'Arıza',
          icon: Icons.build_outlined,
          selectedIcon: Icons.build,
          page: MaintenanceListScreen(),
        ),
        _NavItem(
          label: 'Topluluk',
          icon: Icons.campaign_outlined,
          selectedIcon: Icons.campaign,
          page: const AnnouncementsScreen(),
          badgeCount: communityBadge,
        ),
        const _NavItem(
          label: 'Profil',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          page: ProfileScreen(),
        ),
      ];
    }

    if (isStaff) {
      return const [
        _NavItem(
          label: 'Panel',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
          page: DashboardScreen(),
        ),
        _NavItem(
          label: 'İşlerim',
          icon: Icons.handyman_outlined,
          selectedIcon: Icons.handyman,
          page: MaintenanceListScreen(),
        ),
        _NavItem(
          label: 'Profil',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          page: ProfileScreen(),
        ),
      ];
    }

    if (isGuard) {
      return const [
        _NavItem(
          label: 'Panel',
          icon: Icons.shield_outlined,
          selectedIcon: Icons.shield,
          page: DashboardScreen(),
        ),
        _NavItem(
          label: 'Duyurular',
          icon: Icons.campaign_outlined,
          selectedIcon: Icons.campaign,
          page: AnnouncementsScreen(),
        ),
        _NavItem(
          label: 'Profil',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          page: ProfileScreen(),
        ),
      ];
    }

    return [
      const _NavItem(
        label: 'Panel',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        page: DashboardScreen(),
      ),
      const _NavItem(
        label: 'Aidatlar',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long,
        page: DuesListScreen(),
      ),
      const _NavItem(
        label: 'Arıza',
        icon: Icons.build_outlined,
        selectedIcon: Icons.build,
        page: MaintenanceListScreen(),
      ),
      _NavItem(
        label: 'Topluluk',
        icon: Icons.groups_outlined,
        selectedIcon: Icons.groups,
        page: const AnnouncementsScreen(),
        badgeCount: communityBadge,
      ),
      const _NavItem(
        label: 'Profil',
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        page: ProfileScreen(),
      ),
    ];
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
  final int badgeCount;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
    this.badgeCount = 0,
  });
}