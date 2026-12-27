// P-7.8 – PlatformAdminScreen (super_admin için 4 sekmeli platform yönetimi)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/block_model.dart';
import '../../models/site_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import 'platform_admin_tabs.dart';

enum _SiteFilter { all, active, suspended, expired, withoutAdmin, pendingApproval }

enum _UserTab { pending, admins, all }

String _roleLabel(String roleId) {
  switch (roleId) {
    case 'admin':
      return 'Yönetici';
    case 'staff':
      return 'Personel';
    case 'guard':
      return 'Güvenlik';
    case 'super_admin':
      return 'Süper Admin';
    default:
      return 'Sakin';
  }
}

String _displayName(UserModel user) {
  final name = user.fullName.trim();
  return name.isNotEmpty ? name : user.email;
}

class PlatformAdminScreen extends StatefulWidget {
  const PlatformAdminScreen({super.key});

  @override
  State<PlatformAdminScreen> createState() => _PlatformAdminScreenState();
}

class _PlatformAdminScreenState extends State<PlatformAdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  _SiteFilter _filter = _SiteFilter.all;
  bool _isRefreshing = false;
  String? _loadError;
  String? _invitesError;
  String? _announcementsError;
  String? _auditError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this)
      ..addListener(() {
        if (mounted) setState(() {});
      });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (!mounted || _isRefreshing) return;
    final adminRepo = AppScope.read(context).adminRepository;
    setState(() {
      _isRefreshing = true;
      _loadError = null;
      _invitesError = null;
      _announcementsError = null;
      _auditError = null;
    });

    try {
      await adminRepo.loadSites();
      final sitesError = adminRepo.error;
      await adminRepo.loadAllUsers();
      final usersError = adminRepo.error;

      String? invitesErr;
      try {
        await adminRepo.loadAdminInvites();
      } catch (e) {
        invitesErr = formatPlatformError(e);
      }

      String? announcementsErr;
      try {
        await adminRepo.loadPlatformAnnouncements();
      } catch (e) {
        announcementsErr = formatPlatformError(e);
      }

      String? auditErr;
      try {
        await adminRepo.loadAuditLogs();
      } catch (e) {
        auditErr = formatPlatformError(e);
      }

      if (!mounted) return;
      setState(() {
        _loadError = sitesError ?? usersError;
        _invitesError = invitesErr;
        _announcementsError = announcementsErr;
        _auditError = auditErr;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = formatPlatformError(e));
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _createSite() async {
    final result = await showDialog<_SiteFormData>(
      context: context,
      builder: (_) => const _SiteFormDialog(title: 'Yeni Site Ekle'),
    );
    if (result == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await appState.adminRepository.createSite(
        name: result.name,
        city: result.city,
        address: result.address,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('"${created.name}" oluşturuldu.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Site eklenemedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _editSite(SiteModel site) async {
    final result = await showDialog<_SiteFormData>(
      context: context,
      builder: (_) => _SiteFormDialog(
        title: 'Siteyi Düzenle',
        initialName: site.name,
        initialCity: site.city,
        initialAddress: site.address,
      ),
    );
    if (result == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.updateSite(
        siteId: site.id,
        name: result.name,
        city: result.city,
        address: result.address,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Site bilgileri güncellendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Site güncellenemedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _toggleSiteActive(SiteModel site) async {
    final nextActive = !site.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(nextActive ? 'Siteyi Aktif Et' : 'Siteyi Pasife Al'),
        content: Text(
          nextActive
              ? '"${site.name}" sitesi tekrar erişime açılacak. Onaylıyor musunuz?'
              : '"${site.name}" sitesi pasife alınacak. Veriler silinmez; ancak bu sitedeki tüm kullanıcıların erişimi ve yeni kayıtlar dondurulur.',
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
            child: Text(nextActive ? 'Aktif Et' : 'Pasife Al'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.setSiteActive(
        site.id,
        isActive: nextActive,
        siteName: site.name,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            nextActive
                ? '"${site.name}" tekrar aktif edildi.'
                : '"${site.name}" pasife alındı.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Site durumu değişmedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _editSubscription(SiteModel site) async {
    final activeUserCount = AppScope.read(context)
        .adminRepository
        .users
        .where(
          (u) =>
              u.siteId == site.id &&
              u.roleId != 'super_admin' &&
              u.isActive,
        )
        .length;
    final result = await showDialog<_SubscriptionFormData>(
      context: context,
      builder: (_) => _SubscriptionDialog(
        site: site,
        activeUserCount: activeUserCount,
      ),
    );
    if (result == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.updateSiteSubscription(
        siteId: site.id,
        plan: result.plan,
        maxApartments: result.maxApartments,
        maxUsers: result.maxUsers,
        subscriptionExpiresAt: result.expiresAt,
        siteName: site.name,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Paket ve kota bilgileri güncellendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Güncelleme başarısız: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _openSupportSummary(SiteModel site) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SiteSupportSummarySheet(site: site),
    );
  }

  Future<void> _openBlocksSheet(SiteModel site) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SiteBlocksSheet(site: site),
    );
  }

  Future<void> _openUsersScreen(SiteModel site) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SiteUsersScreen(site: site),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Çıkış Yap'),
        content: const Text(
          'Platform yönetimi oturumundan çıkmak istiyor musunuz?',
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
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.read(context).authRepository.signOut();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Çıkış yapılamadı: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Widget? _buildFab() {
    switch (_tabController.index) {
      case 0:
        return FloatingActionButton.extended(
          heroTag: 'platform_create_site_fab',
          onPressed: _createSite,
          icon: const Icon(Icons.add_business),
          label: const Text('Yeni Site'),
        );
      case 1:
        return FloatingActionButton.extended(
          heroTag: 'platform_create_invite_fab',
          onPressed: () => showCreateInviteDialog(context),
          icon: const Icon(Icons.vpn_key),
          label: const Text('Yeni Kod'),
        );
      case 2:
        return FloatingActionButton.extended(
          heroTag: 'platform_send_announcement_fab',
          onPressed: () => showSendAnnouncementDialog(context),
          icon: const Icon(Icons.campaign),
          label: const Text('Duyuru Gönder'),
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final adminRepo = appState.adminRepository;
    final currentUid = appState.authRepository.currentUser?.id;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final usersBySite = <String, List<UserModel>>{};
    int totalAdmins = 0;
    int totalPending = 0;
    for (final user in adminRepo.users) {
      if (user.roleId == 'super_admin' || user.id == currentUid) continue;
      usersBySite.putIfAbsent(user.siteId, () => []).add(user);
      if (user.roleId == 'admin' && user.isApproved && user.isActive) {
        totalAdmins++;
      }
      if (!user.isApproved && user.isActive) {
        totalPending++;
      }
    }

    final query = _searchController.text.trim().toLowerCase();
    final filteredSites = adminRepo.sites.where((site) {
      final siteUsers = usersBySite[site.id] ?? const [];
      final adminCount = siteUsers
          .where((u) => u.roleId == 'admin' && u.isApproved && u.isActive)
          .length;
      final pendingCount =
          siteUsers.where((u) => !u.isApproved && u.isActive).length;

      if (_filter == _SiteFilter.active && !site.isActive) return false;
      if (_filter == _SiteFilter.suspended && site.isActive) return false;
      if (_filter == _SiteFilter.expired && !site.isSubscriptionExpired) return false;
      if (_filter == _SiteFilter.withoutAdmin && adminCount > 0) return false;
      if (_filter == _SiteFilter.pendingApproval && pendingCount == 0) {
        return false;
      }

      if (query.isEmpty) return true;
      return site.name.toLowerCase().contains(query) ||
          site.city.toLowerCase().contains(query) ||
          site.address.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final isInitialLoading =
        (_isRefreshing || adminRepo.isLoading) && adminRepo.sites.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Platform Yönetimi'),
        actions: [
          IconButton(
            tooltip: appState.isDarkMode(context) ? 'Açık Tema' : 'Koyu Tema',
            onPressed: () => appState.toggleTheme(
              platformBrightness: MediaQuery.platformBrightnessOf(context),
            ),
            icon: Icon(
              appState.isDarkMode(context) ? Icons.light_mode : Icons.dark_mode,
            ),
          ),
          IconButton(
            tooltip: 'Yenile',
            onPressed: _isRefreshing ? null : _reload,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Çıkış Yap',
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(icon: Icon(Icons.apartment), text: 'Siteler'),
            Tab(icon: Icon(Icons.vpn_key), text: 'Davetler'),
            Tab(icon: Icon(Icons.campaign), text: 'Duyurular'),
            Tab(icon: Icon(Icons.history), text: 'Denetim'),
          ],
        ),
      ),
      floatingActionButton: _buildFab(),
      body: isInitialLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              label: 'Toplam Site',
                              value: '${adminRepo.sites.length}',
                              icon: Icons.apartment,
                              color: colorScheme.primaryContainer,
                              onColor: colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatCard(
                              label: 'Yönetici',
                              value: '$totalAdmins',
                              icon: Icons.admin_panel_settings,
                              color: colorScheme.secondaryContainer,
                              onColor: colorScheme.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatCard(
                              label: 'Bekleyen',
                              value: '$totalPending',
                              icon: Icons.hourglass_top,
                              color: totalPending > 0
                                  ? colorScheme.tertiaryContainer
                                  : colorScheme.surfaceContainerHighest,
                              onColor: totalPending > 0
                                  ? colorScheme.onTertiaryContainer
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (_loadError != null) ...[
                        const SizedBox(height: 12),
                        Card(
                          color: colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _loadError!,
                                    style: TextStyle(
                                      color: colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  style: compactButtonStyle,
                                  onPressed: _isRefreshing ? null : _reload,
                                  child: const Text('Tekrar'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Site adı, şehir veya adres ara...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.clear),
                                )
                              : null,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in const [
                            (_SiteFilter.all, 'Tümü'),
                            (_SiteFilter.active, 'Aktif'),
                            (_SiteFilter.suspended, 'Pasif'),
                            (_SiteFilter.expired, 'Süresi Dolan'),
                            (_SiteFilter.withoutAdmin, 'Yöneticisiz'),
                            (_SiteFilter.pendingApproval, 'Bekleyen Onaylı'),
                          ])
                            ChoiceChip(
                              label: Text(entry.$2),
                              selected: _filter == entry.$1,
                              onSelected: (_) =>
                                  setState(() => _filter = entry.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (filteredSites.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Column(
                            children: [
                              Icon(
                                Icons.domain_disabled,
                                size: 48,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                adminRepo.sites.isEmpty
                                    ? 'Henüz kayıtlı site yok.'
                                    : 'Filtreye uygun site bulunamadı.',
                                style: theme.textTheme.titleMedium,
                              ),
                            ],
                          ),
                        )
                      else
                        for (final site in filteredSites)
                          _SiteCard(
                            site: site,
                            users: usersBySite[site.id] ?? const [],
                            onEdit: () => _editSite(site),
                            onToggleActive: () => _toggleSiteActive(site),
                            onEditSubscription: () => _editSubscription(site),
                            onOpenSupportSummary: () =>
                                _openSupportSummary(site),
                            onOpenBlocks: () => _openBlocksSheet(site),
                            onOpenUsers: () => _openUsersScreen(site),
                          ),
                    ],
                  ),
                ),
                PlatformInvitesTab(
                  onRefresh: _reload,
                  tabError: _invitesError,
                ),
                PlatformAnnouncementsTab(
                  onRefresh: _reload,
                  tabError: _announcementsError,
                ),
                PlatformAuditLogsTab(
                  onRefresh: _reload,
                  tabError: _auditError,
                ),
              ],
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color onColor;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      color: color,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: onColor, size: 20),
            const SizedBox(height: 8),
            Text(
              value,
              style: textTheme.headlineSmall?.copyWith(
                color: onColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(color: onColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  final SiteModel site;
  final List<UserModel> users;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onEditSubscription;
  final VoidCallback onOpenSupportSummary;
  final VoidCallback onOpenBlocks;
  final VoidCallback onOpenUsers;

  const _SiteCard({
    required this.site,
    required this.users,
    required this.onEdit,
    required this.onToggleActive,
    required this.onEditSubscription,
    required this.onOpenSupportSummary,
    required this.onOpenBlocks,
    required this.onOpenUsers,
  });

  @override
  Widget build(BuildContext context) {
    final activeUsersCount = users.where((u) => u.isActive).length;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final admins = users
        .where((u) => u.roleId == 'admin' && u.isApproved && u.isActive)
        .toList();
    final pendingCount = users.where((u) => !u.isApproved && u.isActive).length;
    final pendingAdminCandidates = users
        .where(
          (u) =>
              !u.isApproved &&
              u.isActive &&
              u.roleId == 'resident' &&
              !u.isLockedOutOfAdmin,
        )
        .length;
    final isExpired = site.isSubscriptionExpired;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: site.isActive
                      ? colorScheme.primaryContainer
                      : colorScheme.errorContainer,
                  foregroundColor: site.isActive
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onErrorContainer,
                  child: Icon(
                    site.isActive ? Icons.apartment : Icons.domain_disabled,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        site.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (site.city.trim().isNotEmpty ||
                          site.address.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          [site.city, site.address]
                              .where((s) => s.trim().isNotEmpty)
                              .join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Siteyi Düzenle',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (!site.isActive)
                  PlatformBadgeChip(
                    icon: Icons.pause_circle_outline,
                    label: 'Pasif Site',
                    backgroundColor: colorScheme.errorContainer,
                    foregroundColor: colorScheme.onErrorContainer,
                  ),
                PlatformBadgeChip(
                  icon: Icons.workspace_premium_outlined,
                  label: site.planLabel,
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
                if (site.subscriptionExpiresAt != null)
                  PlatformBadgeChip(
                    icon: isExpired
                        ? Icons.event_busy_outlined
                        : Icons.event_available_outlined,
                    label: isExpired
                        ? 'Lisans Doldu'
                        : 'Bitiş: ${formatDateShort(site.subscriptionExpiresAt!)}',
                    backgroundColor: isExpired
                        ? colorScheme.errorContainer
                        : colorScheme.secondaryContainer,
                    foregroundColor: isExpired
                        ? colorScheme.onErrorContainer
                        : colorScheme.onSecondaryContainer,
                  ),
                PlatformBadgeChip(
                  icon: admins.isEmpty
                      ? Icons.warning_amber_rounded
                      : Icons.verified_user_outlined,
                  label: admins.isEmpty
                      ? 'Yönetici Atanmadı'
                      : '${admins.length} Yönetici',
                  backgroundColor: admins.isEmpty
                      ? colorScheme.errorContainer
                      : colorScheme.primaryContainer,
                  foregroundColor: admins.isEmpty
                      ? colorScheme.onErrorContainer
                      : colorScheme.onPrimaryContainer,
                ),
                if (pendingCount > 0)
                  PlatformBadgeChip(
                    icon: Icons.hourglass_top,
                    label: '$pendingCount Bekleyen',
                    backgroundColor: colorScheme.tertiaryContainer,
                    foregroundColor: colorScheme.onTertiaryContainer,
                  ),
                PlatformBadgeChip(
                  icon: Icons.people_outline,
                  label: '$activeUsersCount/${site.maxUsers} aktif',
                  backgroundColor: activeUsersCount >= site.maxUsers
                      ? colorScheme.errorContainer
                      : colorScheme.surfaceContainerHighest,
                  foregroundColor: activeUsersCount >= site.maxUsers
                      ? colorScheme.onErrorContainer
                      : colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            if (admins.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Yönetici: ${admins.map(_displayName).join(', ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: compactButtonStyle,
                  onPressed: onOpenBlocks,
                  icon: const Icon(Icons.view_module_outlined),
                  label: const Text('Bloklar'),
                ),
                FilledButton.tonalIcon(
                  style: compactButtonStyle,
                  onPressed: onOpenUsers,
                  icon: const Icon(Icons.manage_accounts_outlined),
                  label: Text(
                    pendingAdminCandidates > 0
                        ? 'Yönetici Ata ($pendingAdminCandidates)'
                        : pendingCount > 0
                            ? 'Kullanıcılar ($pendingCount)'
                            : 'Kullanıcılar',
                  ),
                ),
                OutlinedButton.icon(
                  style: compactButtonStyle,
                  onPressed: onOpenSupportSummary,
                  icon: const Icon(Icons.insights_outlined),
                  label: const Text('Destek Özeti'),
                ),
                OutlinedButton.icon(
                  style: compactButtonStyle,
                  onPressed: onEditSubscription,
                  icon: const Icon(Icons.tune_outlined),
                  label: const Text('Paket / Kota'),
                ),
                TextButton.icon(
                  style: compactButtonStyle,
                  onPressed: onToggleActive,
                  icon: Icon(
                    site.isActive
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                  ),
                  label: Text(site.isActive ? 'Pasife Al' : 'Aktif Et'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SiteFormData {
  final String name;
  final String city;
  final String address;

  const _SiteFormData({
    required this.name,
    required this.city,
    required this.address,
  });
}

class _SiteFormDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final String initialCity;
  final String initialAddress;

  const _SiteFormDialog({
    required this.title,
    this.initialName = '',
    this.initialCity = '',
    this.initialAddress = '',
  });

  @override
  State<_SiteFormDialog> createState() => _SiteFormDialogState();
}

class _SiteFormDialogState extends State<_SiteFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cityController;
  late final TextEditingController _addressController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _cityController = TextEditingController(text: widget.initialCity);
    _addressController = TextEditingController(text: widget.initialAddress);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _SiteFormData(
        name: _nameController.text.trim(),
        city: _cityController.text.trim(),
        address: _addressController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Site Adı *',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Site adı zorunludur.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityController,
                decoration: const InputDecoration(
                  labelText: 'Şehir',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressController,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Adres',
                  border: OutlineInputBorder(),
                ),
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
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _SubscriptionFormData {
  final String plan;
  final int maxApartments;
  final int maxUsers;
  final DateTime? expiresAt;

  const _SubscriptionFormData({
    required this.plan,
    required this.maxApartments,
    required this.maxUsers,
    this.expiresAt,
  });
}

class _SubscriptionDialog extends StatefulWidget {
  final SiteModel site;
  final int activeUserCount;

  const _SubscriptionDialog({
    required this.site,
    required this.activeUserCount,
  });

  @override
  State<_SubscriptionDialog> createState() => _SubscriptionDialogState();
}

class _SubscriptionDialogState extends State<_SubscriptionDialog> {
  static const _validPlans = {'trial', 'standard', 'pro', 'enterprise'};
  final _formKey = GlobalKey<FormState>();
  late String _plan;
  late final TextEditingController _maxAptController;
  late final TextEditingController _maxUsersController;
  DateTime? _expiresAt;

  @override
  void initState() {
    super.initState();
    _plan =
        _validPlans.contains(widget.site.plan) ? widget.site.plan : 'standard';
    _maxAptController =
        TextEditingController(text: widget.site.maxApartments.toString());
    _maxUsersController =
        TextEditingController(text: widget.site.maxUsers.toString());
    _expiresAt = widget.site.subscriptionExpiresAt;
  }

  @override
  void dispose() {
    _maxAptController.dispose();
    _maxUsersController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresAt ?? now.add(const Duration(days: 365)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() {
        _expiresAt = DateTime(picked.year, picked.month, picked.day, 23, 59);
      });
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _SubscriptionFormData(
        plan: _plan,
        maxApartments: int.parse(_maxAptController.text.trim()),
        maxUsers: int.parse(_maxUsersController.text.trim()),
        expiresAt: _expiresAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Paket / Kota • ${widget.site.name}'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _plan,
                decoration: const InputDecoration(
                  labelText: 'Paket Türü',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'trial', child: Text('Deneme')),
                  DropdownMenuItem(value: 'standard', child: Text('Standart')),
                  DropdownMenuItem(value: 'pro', child: Text('Pro')),
                  DropdownMenuItem(
                    value: 'enterprise',
                    child: Text('Kurumsal'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _plan = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _maxAptController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Daire Kotası',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n < 1) return 'En az 1 giriniz.';
                  if (n < widget.site.apartmentCount) {
                    return 'Mevcut daire sayısının (${widget.site.apartmentCount}) altında olamaz.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _maxUsersController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kullanıcı Kotası',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n < 1) return 'En az 1 giriniz.';
                  if (n < widget.activeUserCount) {
                    return 'Aktif kullanıcı sayısının (${widget.activeUserCount}) altında olamaz.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: compactButtonStyle,
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(
                      _expiresAt == null
                          ? 'Bitiş Tarihi Seç'
                          : 'Bitiş: ${formatDateShort(_expiresAt!)}',
                    ),
                  ),
                  if (_expiresAt != null)
                    TextButton(
                      style: compactButtonStyle,
                      onPressed: () => setState(() => _expiresAt = null),
                      child: const Text('Süresiz Yap'),
                    ),
                ],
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
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _SiteSupportSummarySheet extends StatefulWidget {
  final SiteModel site;

  const _SiteSupportSummarySheet({required this.site});

  @override
  State<_SiteSupportSummarySheet> createState() =>
      _SiteSupportSummarySheetState();
}

class _SiteSupportSummarySheetState extends State<_SiteSupportSummarySheet> {
  bool _isLoadingBlocks = true;
  String? _blocksError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      await AppScope.read(context).adminRepository.loadBlocks(widget.site.id);
    } on Object catch (e) {
      if (mounted) {
        setState(() => _blocksError = formatPlatformError(e));
      }
    } finally {
      if (mounted) setState(() => _isLoadingBlocks = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminRepo = AppScope.of(context).adminRepository;
    final site = adminRepo.sites.firstWhere(
      (s) => s.id == widget.site.id,
      orElse: () => widget.site,
    );
    final blocks =
        adminRepo.blocks.where((b) => b.siteId == site.id).toList();
    final totalFloors = blocks.fold<int>(0, (sum, b) => sum + b.floorCount);
    final siteUsers = adminRepo.users
        .where((u) => u.siteId == site.id && u.roleId != 'super_admin')
        .toList();
    final admins = siteUsers.where((u) => u.roleId == 'admin').length;
    final residents = siteUsers.where((u) => u.roleId == 'resident').length;
    final staff = siteUsers.where((u) => u.roleId == 'staff').length;
    final guards = siteUsers.where((u) => u.roleId == 'guard').length;
    final pending = siteUsers.where((u) => !u.isApproved && u.isActive).length;
    final passive = siteUsers.where((u) => !u.isActive).length;
    final recentLogs =
        adminRepo.auditLogs.where((l) => l.siteId == site.id).take(5).toList();

    final aptRatio = site.maxApartments > 0
        ? (site.apartmentCount / site.maxApartments).clamp(0.0, 1.0)
        : 0.0;
    final activeUsersCount = siteUsers.where((u) => u.isActive).length;
    final userRatio = site.maxUsers > 0
        ? (activeUsersCount / site.maxUsers).clamp(0.0, 1.0)
        : 0.0;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      site.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Destek Özeti (salt okunur, KVKK uyumlu)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: compactButtonStyle,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: site.id));
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Site ID kopyalandı.')),
                  );
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Site ID'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              PlatformBadgeChip(
                icon: site.isActive ? Icons.check_circle : Icons.block,
                label: site.isActive ? 'Aktif' : 'Pasif',
                backgroundColor: site.isActive
                    ? colorScheme.primaryContainer
                    : colorScheme.errorContainer,
                foregroundColor: site.isActive
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onErrorContainer,
              ),
              PlatformBadgeChip(
                icon: Icons.workspace_premium,
                label: site.planLabel,
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
              ),
              if (site.subscriptionExpiresAt != null)
                PlatformBadgeChip(
                  icon: Icons.calendar_today,
                  label:
                      'Bitiş: ${formatDateShort(site.subscriptionExpiresAt!)}',
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _isLoadingBlocks
                ? 'Blok & Kat: Yükleniyor...'
                : _blocksError != null
                    ? 'Blok & Kat: Yüklenemedi ($_blocksError)'
                    : 'Blok & Kat: ${blocks.length} blok / $totalFloors kat',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          Text('Daire Kotası (${site.apartmentCount} / ${site.maxApartments})'),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: aptRatio),
          const SizedBox(height: 10),
          Text('Kullanıcı Kotası ($activeUsersCount aktif / ${siteUsers.length} toplam • Kota: ${site.maxUsers})'),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: userRatio),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Chip(label: Text('Yönetici: $admins')),
              Chip(label: Text('Sakin: $residents')),
              Chip(label: Text('Personel: $staff')),
              Chip(label: Text('Güvenlik: $guards')),
              Chip(label: Text('Bekleyen: $pending')),
              Chip(label: Text('Pasif: $passive')),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Not: Gizlilik gereği daire, plaka, aidat ve ödeme detayları platform yöneticisine açılmaz.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (recentLogs.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Son Denetim Kayıtları',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final log in recentLogs)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(log.summary),
                subtitle: Text(
                  '${log.actorName} • ${formatDateTimeShort(log.createdAt)}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SiteBlocksSheet extends StatefulWidget {
  final SiteModel site;

  const _SiteBlocksSheet({required this.site});

  @override
  State<_SiteBlocksSheet> createState() => _SiteBlocksSheetState();
}

class _SiteBlocksSheetState extends State<_SiteBlocksSheet> {
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBlocks());
  }

  Future<void> _loadBlocks() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await AppScope.read(context).adminRepository.loadBlocks(widget.site.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = formatPlatformError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addBlock() async {
    final result = await showDialog<_BlockFormData>(
      context: context,
      builder: (_) => const _BlockFormDialog(title: 'Yeni Blok Ekle'),
    );
    if (result == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.createBlock(
        siteId: widget.site.id,
        name: result.name,
        floorCount: result.floorCount,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('"${result.name}" eklendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Blok eklenemedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _editBlock(BlockModel block) async {
    final result = await showDialog<_BlockFormData>(
      context: context,
      builder: (_) => _BlockFormDialog(
        title: 'Bloku Düzenle',
        initialName: block.name,
        initialFloorCount: block.floorCount,
      ),
    );
    if (result == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.updateBlock(
        blockId: block.id,
        name: result.name,
        floorCount: result.floorCount,
        siteId: widget.site.id,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Blok güncellendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Blok güncellenemedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  Future<void> _deleteBlock(BlockModel block) async {
    if (block.apartmentCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${block.name}" blokunda ${block.apartmentCount} kayıtlı daire var. Önce site yöneticisi daireleri taşımalı veya silmelidir.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bloku Sil'),
        content: Text('"${block.name}" silinsin mi?'),
        actions: [
          TextButton(
            style: compactButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: compactButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appState.adminRepository.deleteBlock(
        block.id,
        blockName: block.name,
        siteId: widget.site.id,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('"${block.name}" silindi.')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Blok silinemedi: ${formatPlatformError(e)}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocks = AppScope.of(context)
        .adminRepository
        .blocks
        .where((b) => b.siteId == widget.site.id)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.site.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Blok Yönetimi',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    style: compactButtonStyle,
                    onPressed: _isLoading ? null : _addBlock,
                    icon: const Icon(Icons.add),
                    label: const Text('Blok Ekle'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(_error!),
                      const SizedBox(height: 8),
                      TextButton(
                        style: compactButtonStyle,
                        onPressed: _loadBlocks,
                        child: const Text('Tekrar Dene'),
                      ),
                    ],
                  ),
                )
              else if (blocks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Bu siteye henüz blok eklenmemiş.'),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: blocks.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final block = blocks[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.domain),
                        title: Text(block.name),
                        subtitle: Text(
                          '${block.floorCount} kat • ${block.apartmentCount} daire',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Düzenle',
                              onPressed: () => _editBlock(block),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Sil',
                              onPressed: () => _deleteBlock(block),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockFormData {
  final String name;
  final int floorCount;

  const _BlockFormData({required this.name, required this.floorCount});
}

class _BlockFormDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final int initialFloorCount;

  const _BlockFormDialog({
    required this.title,
    this.initialName = '',
    this.initialFloorCount = 5,
  });

  @override
  State<_BlockFormDialog> createState() => _BlockFormDialogState();
}

class _BlockFormDialogState extends State<_BlockFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _floorController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _floorController =
        TextEditingController(text: widget.initialFloorCount.toString());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _floorController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _BlockFormData(
        name: _nameController.text.trim(),
        floorCount: int.parse(_floorController.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Blok Adı (ör. A Blok) *',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Blok adı zorunludur.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _floorController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kat Sayısı *',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = int.tryParse(value?.trim() ?? '');
                if (parsed == null || parsed < 1) {
                  return '1 veya daha büyük bir sayı giriniz.';
                }
                return null;
              },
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
          onPressed: _submit,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _SiteUsersScreen extends StatefulWidget {
  final SiteModel site;

  const _SiteUsersScreen({required this.site});

  @override
  State<_SiteUsersScreen> createState() => _SiteUsersScreenState();
}

class _SiteUsersScreenState extends State<_SiteUsersScreen> {
  _UserTab _tab = _UserTab.pending;
  final Set<String> _busyUserIds = {};
  bool _isRefreshing = false;

  Future<void> _reloadUsers() async {
    if (!mounted || _isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await AppScope.read(context).adminRepository.loadAllUsers();
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _promoteToAdmin(UserModel user) async {
    if (user.isLockedOutOfAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Teknik personel veya güvenlik geçmişi olan hesaplar site yöneticisi olarak atanamaz.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Site Yöneticisi Yap'),
        content: Text(
          '"${_displayName(user)}" (${user.email}) "${widget.site.name}" için site yöneticisi olarak atanacak.',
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
            child: const Text('Yönetici Yap'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyUserIds.add(user.id));
    try {
      await appState.adminRepository.promoteToSiteAdmin(
        user.id,
        userName: _displayName(user),
        siteId: user.siteId,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      await appState.notificationRepository.notifyUserSafe(
        siteId: user.siteId,
        userId: user.id,
        title: 'Site Yöneticisi Yetkisi Verildi',
        body: '${widget.site.name} için site yöneticisi olarak atandınız.',
        type: 'system',
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('${_displayName(user)} site yöneticisi yapıldı.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Atama başarısız: ${formatPlatformError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  Future<void> _demoteAdmin(UserModel user) async {
    final newRole = await showDialog<String>(
      context: context,
      builder: (_) => _RolePickDialog(
        title: 'Yöneticilikten Al',
        prompt: '"${_displayName(user)}" için yeni rolü seçiniz:',
        initialRole: 'resident',
        includeAdmin: false,
      ),
    );
    if (newRole == null || !mounted) return;

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyUserIds.add(user.id));
    try {
      await appState.adminRepository.demoteSiteAdmin(
        user.id,
        newRoleId: newRole,
        userName: _displayName(user),
        siteId: user.siteId,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      await appState.notificationRepository.notifyUserSafe(
        siteId: user.siteId,
        userId: user.id,
        title: 'Rol Güncellendi',
        body:
            '${widget.site.name} üzerindeki rolünüz "${_roleLabel(newRole)}" olarak güncellendi.',
        type: 'system',
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${_displayName(user)} artık "${_roleLabel(newRole)}" rolünde.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('İşlem başarısız: ${formatPlatformError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  Future<void> _transferUser(UserModel user) async {
    final appState = AppScope.read(context);
    final otherSites = appState.adminRepository.sites
        .where((s) => s.id != widget.site.id)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    if (otherSites.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Taşınabilecek başka bir site yok.')),
      );
      return;
    }

    final result = await showDialog<_TransferFormData>(
      context: context,
      builder: (_) => _TransferUserDialog(
        user: user,
        currentSiteName: widget.site.name,
        targetSites: otherSites,
      ),
    );
    if (result == null || !mounted) return;

    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    final targetSite =
        otherSites.firstWhere((s) => s.id == result.targetSiteId);
    setState(() => _busyUserIds.add(user.id));
    try {
      await appState.adminRepository.transferUserToSite(
        userId: user.id,
        targetSiteId: targetSite.id,
        targetSiteName: targetSite.name,
        newRoleId: result.roleId,
        userName: _displayName(user),
        fromSiteName: widget.site.name,
        actorId: actor?.id ?? '',
        actorName: actor?.fullName ?? actor?.email ?? '',
      );
      await appState.notificationRepository.notifyUserSafe(
        siteId: targetSite.id,
        userId: user.id,
        title: 'Site Kaydınız Taşındı',
        body:
            'Hesabınız "${targetSite.name}" sitesine aktarıldı. Daire ataması yeniden yapılabilir.',
        type: 'system',
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${_displayName(user)} "${targetSite.name}" sitesine taşındı.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Taşıma başarısız: ${formatPlatformError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  Future<void> _toggleActive(UserModel user) async {
    final nextActive = !user.isActive;
    if (!nextActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Hesabı Pasife Al'),
          content: Text(
            '"${_displayName(user)}" hesabını pasife almak istiyor musunuz?',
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
              child: const Text('Pasife Al'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final appState = AppScope.read(context);
    final actor = appState.authRepository.currentUser;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyUserIds.add(user.id));
    try {
      await appState.adminRepository.setUserActive(
        user.id,
        isActive: nextActive,
        userName: _displayName(user),
        siteId: user.siteId,
        actorId: actor?.id,
        actorName: actor?.fullName ?? actor?.email,
      );
      await appState.notificationRepository.notifyUserSafe(
        siteId: user.siteId,
        userId: user.id,
        title: nextActive ? 'Hesabınız Aktifleştirildi' : 'Hesabınız Pasife Alındı',
        body: nextActive
            ? '${widget.site.name} üzerindeki hesabınız platform yöneticisi tarafından yeniden aktif edildi.'
            : '${widget.site.name} üzerindeki hesabınız platform yöneticisi tarafından pasife alındı.',
        type: 'system',
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            nextActive ? 'Hesap tekrar aktif edildi.' : 'Hesap pasife alındı.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Durum güncellenemedi: ${formatPlatformError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final currentUid = appState.authRepository.currentUser?.id;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final siteUsers = appState.adminRepository.users
        .where(
          (u) =>
              u.siteId == widget.site.id &&
              u.roleId != 'super_admin' &&
              u.id != currentUid,
        )
        .toList()
      ..sort(
        (a, b) => _displayName(a)
            .toLowerCase()
            .compareTo(_displayName(b).toLowerCase()),
      );

    final pendingUsers =
        siteUsers.where((u) => !u.isApproved && u.isActive).toList();
    final adminUsers = siteUsers.where((u) => u.roleId == 'admin').toList();

    final visibleUsers = switch (_tab) {
      _UserTab.pending => pendingUsers,
      _UserTab.admins => adminUsers,
      _UserTab.all => siteUsers,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.site.name),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: _isRefreshing ? null : _reloadUsers,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reloadUsers,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Bekleyen (${pendingUsers.length})'),
                  selected: _tab == _UserTab.pending,
                  onSelected: (_) => setState(() => _tab = _UserTab.pending),
                ),
                ChoiceChip(
                  label: Text('Yöneticiler (${adminUsers.length})'),
                  selected: _tab == _UserTab.admins,
                  onSelected: (_) => setState(() => _tab = _UserTab.admins),
                ),
                ChoiceChip(
                  label: Text('Tümü (${siteUsers.length})'),
                  selected: _tab == _UserTab.all,
                  onSelected: (_) => setState(() => _tab = _UserTab.all),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (visibleUsers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 46,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      switch (_tab) {
                        _UserTab.pending => 'Bekleyen başvuru yok.',
                        _UserTab.admins => 'Bu sitede atanmış yönetici yok.',
                        _UserTab.all => 'Bu sitede henüz kullanıcı yok.',
                      },
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              )
            else
              for (final user in visibleUsers)
                _UserActionCard(
                  user: user,
                  isBusy: _busyUserIds.contains(user.id),
                  onPromote: () => _promoteToAdmin(user),
                  onDemote: () => _demoteAdmin(user),
                  onTransfer: () => _transferUser(user),
                  onToggleActive: () => _toggleActive(user),
                ),
          ],
        ),
      ),
    );
  }
}

class _UserActionCard extends StatelessWidget {
  final UserModel user;
  final bool isBusy;
  final VoidCallback onPromote;
  final VoidCallback onDemote;
  final VoidCallback onTransfer;
  final VoidCallback onToggleActive;

  const _UserActionCard({
    required this.user,
    required this.isBusy,
    required this.onPromote,
    required this.onDemote,
    required this.onTransfer,
    required this.onToggleActive,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isAdmin = user.roleId == 'admin';
    final isStaffOrGuard = user.isLockedOutOfAdmin;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isAdmin
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHighest,
                  foregroundColor: isAdmin
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                  child: Icon(
                    isAdmin ? Icons.admin_panel_settings : Icons.person_outline,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _displayName(user),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        user.email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (user.phone.trim().isNotEmpty)
                        Text(
                          user.phone,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (isBusy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                PlatformBadgeChip(
                  icon: isAdmin ? Icons.shield_outlined : Icons.badge_outlined,
                  label: _roleLabel(user.roleId),
                  backgroundColor: isAdmin
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHighest,
                  foregroundColor: isAdmin
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                ),
                PlatformBadgeChip(
                  icon: user.isApproved
                      ? Icons.check_circle_outline
                      : Icons.hourglass_top,
                  label: user.isApproved ? 'Onaylı' : 'Onay Bekliyor',
                  backgroundColor: user.isApproved
                      ? colorScheme.secondaryContainer
                      : colorScheme.tertiaryContainer,
                  foregroundColor: user.isApproved
                      ? colorScheme.onSecondaryContainer
                      : colorScheme.onTertiaryContainer,
                ),
                if (!user.isActive)
                  PlatformBadgeChip(
                    icon: Icons.block,
                    label: 'Pasif',
                    backgroundColor: colorScheme.errorContainer,
                    foregroundColor: colorScheme.onErrorContainer,
                  ),
              ],
            ),
            if (isStaffOrGuard) ...[
              const SizedBox(height: 8),
              Text(
                'Teknik personel veya güvenlik geçmişi olan hesaplar site yöneticisi olarak atanamaz.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isAdmin)
                  OutlinedButton.icon(
                    style: compactButtonStyle,
                    onPressed: isBusy ? null : onDemote,
                    icon: const Icon(Icons.person_remove_outlined),
                    label: const Text('Görevden Al'),
                  )
                else if (!isStaffOrGuard)
                  FilledButton.icon(
                    style: compactButtonStyle,
                    onPressed: isBusy ? null : onPromote,
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: const Text('Site Yöneticisi Yap'),
                  ),
                OutlinedButton.icon(
                  style: compactButtonStyle,
                  onPressed: isBusy ? null : onTransfer,
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Siteye Taşı'),
                ),
                TextButton.icon(
                  style: compactButtonStyle,
                  onPressed: isBusy ? null : onToggleActive,
                  icon: Icon(
                    user.isActive
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                  ),
                  label: Text(user.isActive ? 'Pasife Al' : 'Aktif Et'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RolePickDialog extends StatefulWidget {
  final String title;
  final String prompt;
  final String initialRole;
  final bool includeAdmin;

  const _RolePickDialog({
    required this.title,
    required this.prompt,
    required this.initialRole,
    required this.includeAdmin,
  });

  @override
  State<_RolePickDialog> createState() => _RolePickDialogState();
}

class _RolePickDialogState extends State<_RolePickDialog> {
  late String _selectedRole;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.initialRole;
  }

  @override
  Widget build(BuildContext context) {
    final roles = [
      ('resident', 'Sakin'),
      ('staff', 'Personel'),
      ('guard', 'Güvenlik'),
      if (widget.includeAdmin) ('admin', 'Yönetici'),
    ];
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.prompt),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in roles)
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _selectedRole == entry.$1,
                  onSelected: (_) => setState(() => _selectedRole = entry.$1),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          style: compactButtonStyle,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: compactButtonStyle,
          onPressed: () => Navigator.of(context).pop(_selectedRole),
          child: const Text('Güncelle'),
        ),
      ],
    );
  }
}

class _TransferFormData {
  final String targetSiteId;
  final String roleId;

  const _TransferFormData({required this.targetSiteId, required this.roleId});
}

class _TransferUserDialog extends StatefulWidget {
  final UserModel user;
  final String currentSiteName;
  final List<SiteModel> targetSites;

  const _TransferUserDialog({
    required this.user,
    required this.currentSiteName,
    required this.targetSites,
  });

  @override
  State<_TransferUserDialog> createState() => _TransferUserDialogState();
}

class _TransferUserDialogState extends State<_TransferUserDialog> {
  late String _targetSiteId;
  late String _roleId;

  @override
  void initState() {
    super.initState();
    _targetSiteId = widget.targetSites.first.id;
    _roleId = widget.user.roleId == 'super_admin'
        ? 'resident'
        : widget.user.roleId;
  }

  @override
  Widget build(BuildContext context) {
    final isStaffOrGuard = widget.user.isLockedOutOfAdmin;
    return AlertDialog(
      title: const Text('Kullanıcıyı Siteye Taşı'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"${_displayName(widget.user)}" kullanıcısını "${widget.currentSiteName}" sitesinden başka bir siteye aktarın. Daire ataması güvenlik nedeniyle sıfırlanacaktır.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _targetSiteId,
              decoration: const InputDecoration(
                labelText: 'Hedef Site',
                border: OutlineInputBorder(),
              ),
              items: widget.targetSites
                  .map(
                    (s) => DropdownMenuItem(value: s.id, child: Text(s.name)),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _targetSiteId = v);
              },
            ),
            const SizedBox(height: 12),
            const Text('Yeni Sitedeki Rol'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in [
                  ('resident', 'Sakin'),
                  ('staff', 'Personel'),
                  ('guard', 'Güvenlik'),
                  if (!isStaffOrGuard) ('admin', 'Yönetici'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: _roleId == entry.$1,
                    onSelected: (_) => setState(() => _roleId = entry.$1),
                  ),
              ],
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
            _TransferFormData(targetSiteId: _targetSiteId, roleId: _roleId),
          ),
          child: const Text('Taşı'),
        ),
      ],
    );
  }
}
