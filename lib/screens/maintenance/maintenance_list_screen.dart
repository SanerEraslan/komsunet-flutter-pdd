// P-10.1 – Sayaçlı filtreler, öncelik/daire özeti, sıralama ve hata korumalı arıza listesi
import 'package:flutter/material.dart';

import '../../core/utils/date_formatter.dart';
import '../../models/apartment_model.dart';
import '../../models/maintenance_request_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';
import 'maintenance_detail_screen.dart';
import 'maintenance_form_screen.dart';

class MaintenanceListScreen extends StatefulWidget {
  const MaintenanceListScreen({super.key});

  @override
  State<MaintenanceListScreen> createState() => _MaintenanceListScreenState();
}

class _MaintenanceListScreenState extends State<MaintenanceListScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedStatus;
  bool _isRefreshing = false;

  static const List<({String label, String? value})> _statusFilters = [
    (label: 'Tümü', value: null),
    (label: 'Açık', value: 'open'),
    (label: 'Atandı', value: 'assigned'),
    (label: 'İşlemde', value: 'in_progress'),
    (label: 'Çözüldü', value: 'resolved'),
    (label: 'İptal', value: 'cancelled'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRequests());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _loadRequests({bool force = false}) async {
    if (!mounted) return;
    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final user = authRepo.currentUser;
    if (user == null || user.siteId.isEmpty) return;

    final hasApartment =
        user.apartmentId != null && user.apartmentId!.isNotEmpty;
    if (authRepo.isResident && !hasApartment) return;

    final repo = appState.maintenanceRepository;
    if (!force && (repo.isLoading || repo.requests.isNotEmpty)) {
      return;
    }

    if (force) setState(() => _isRefreshing = true);
    final apartmentFilter = authRepo.isResident ? user.apartmentId : null;
    final assignedFilter =
        (authRepo.isStaff || authRepo.isGuard) ? user.id : null;
    final hasUserApt = user.apartmentId?.trim().isNotEmpty ?? false;
    try {
      await Future.wait([
        repo.loadRequests(
          user.siteId,
          apartmentId: apartmentFilter,
          assignedTo: assignedFilter,
        ),
        if (appState.adminRepository.apartments.isEmpty &&
            authRepo.isResident &&
            hasUserApt)
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim())
        else if (appState.adminRepository.apartments.isEmpty)
          appState.adminRepository.loadApartments(user.siteId),
        if (authRepo.isAdmin && appState.adminRepository.users.isEmpty)
          appState.adminRepository.loadUsers(user.siteId),
      ]);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          'Arıza talepleri yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    } finally {
      if (mounted && force) setState(() => _isRefreshing = false);
    }
  }

  List<MaintenanceRequestModel> _applyRoleScope(
    List<MaintenanceRequestModel> list,
  ) {
    final authRepo = AppScope.read(context).authRepository;
    final user = authRepo.currentUser;
    if (user == null) return list;

    if (authRepo.isResident) {
      final hasApartment =
          user.apartmentId != null && user.apartmentId!.trim().isNotEmpty;
      if (!hasApartment) return const [];
      return list.where((r) => r.apartmentId == user.apartmentId).toList();
    }

    if (authRepo.isStaff || authRepo.isGuard) {
      return list.where((r) => r.assignedTo == user.id).toList();
    }

    return list;
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedStatus = null;
    });
  }

  String _statusLabel(String status) {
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

  Color _statusColor(String status) {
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

  String _priorityLabel(String priority) {
    switch (priority) {
      case 'high':
        return 'Yüksek';
      case 'low':
        return 'Düşük';
      default:
        return 'Orta';
    }
  }

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'high':
        return Colors.deepOrange;
      case 'low':
        return Colors.blueGrey;
      default:
        return Colors.indigo;
    }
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

  Widget _buildRefreshableEmpty({
    required IconData icon,
    required String message,
    Widget? action,
  }) {
    return RefreshIndicator(
      onRefresh: () => _loadRequests(force: true),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyState(icon: icon, message: message),
                    if (action != null) ...[
                      const SizedBox(height: 8),
                      action,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final maintenanceRepo = appState.maintenanceRepository;
    final apartments = appState.adminRepository.apartments;
    final users = appState.adminRepository.users;
    final user = authRepo.currentUser;
    final hasApartment =
        user?.apartmentId != null && user!.apartmentId!.trim().isNotEmpty;
    final canCreate = authRepo.isAdmin || (authRepo.isResident && hasApartment);

    final roleScopedAll = _applyRoleScope(maintenanceRepo.requests);
    final trimmedQuery = _searchQuery.trim();
    final filtered = _applyRoleScope(
      maintenanceRepo.filterRequests(
        status: _selectedStatus,
        query: trimmedQuery,
      ),
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final hasActiveFilter = _selectedStatus != null || trimmedQuery.isNotEmpty;
    final showBlockingLoading =
        maintenanceRepo.isLoading && roleScopedAll.isEmpty;
    final showBlockingError =
        maintenanceRepo.error != null && roleScopedAll.isEmpty;

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Arıza Talepleri'),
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
            onPressed: _isRefreshing ? null : () => _loadRequests(force: true),
          ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              heroTag: 'create_maintenance_fab',
              key: const Key('create_maintenance_fab'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MaintenanceFormScreen(),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Yeni Talep'),
            )
          : null,
      body: Column(
        children: [
          if (authRepo.isResident && !hasApartment)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                color: colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(
                    Icons.info_outline,
                    color: colorScheme.onErrorContainer,
                  ),
                  title: Text(
                    'Daire Ataması Bekleniyor',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                  subtitle: Text(
                    'Dairenize ait arıza taleplerini görebilmek için yöneticinin hesabınıza daire ataması gerekiyor.',
                    style: TextStyle(color: colorScheme.onErrorContainer),
                  ),
                ),
              ),
            ),
          if (maintenanceRepo.error != null && roleScopedAll.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                color: colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(
                    Icons.error_outline,
                    color: colorScheme.onErrorContainer,
                  ),
                  title: Text(
                    maintenanceRepo.error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                  trailing: TextButton(
                    onPressed: () => _loadRequests(force: true),
                    child: const Text('Tekrar Dene'),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              key: const Key('maintenance_search_field'),
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Arıza başlığı veya açıklama ara...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Temizle',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: _statusFilters.map((filter) {
                final val = filter.value;
                final count = val == null
                    ? roleScopedAll.length
                    : roleScopedAll.where((r) => r.status == val).length;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    key: Key('maintenance_filter_${val ?? 'all'}'),
                    label: Text(
                      count > 0 ? '${filter.label} ($count)' : filter.label,
                    ),
                    selected: _selectedStatus == val,
                    onSelected: (_) => setState(() => _selectedStatus = val),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: showBlockingLoading
                ? const LoadingView(message: 'Arıza talepleri yükleniyor...')
                : showBlockingError
                    ? ErrorView(
                        message: maintenanceRepo.error!,
                        onRetry: () => _loadRequests(force: true),
                      )
                    : filtered.isEmpty
                        ? _buildRefreshableEmpty(
                            icon: hasActiveFilter
                                ? Icons.filter_alt_off_outlined
                                : Icons.build_circle_outlined,
                            message: hasActiveFilter
                                ? 'Arama veya filtreye uygun arıza talebi bulunamadı.'
                                : 'Gösterilecek arıza talebi bulunamadı.',
                            action: hasActiveFilter
                                ? TextButton(
                                    onPressed: _clearFilters,
                                    child: const Text('Filtreleri Temizle'),
                                  )
                                : null,
                          )
                        : RefreshIndicator(
                            onRefresh: () => _loadRequests(force: true),
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                canCreate ? 96 : 16,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final req = filtered[index];
                                final apartment = authRepo.isResident
                                    ? null
                                    : _findApartment(
                                        apartments,
                                        req.apartmentId,
                                      );
                                final assignedStaff = authRepo.isAdmin
                                    ? _findUser(users, req.assignedTo)
                                    : null;
                                final photoCount = req.imageUrls
                                    .where((u) => u.trim().isNotEmpty)
                                    .length;
                                final isHighPriority = req.priority == 'high' &&
                                    req.status != 'resolved' &&
                                    req.status != 'cancelled';

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: isHighPriority
                                      ? RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          side: BorderSide(
                                            color: Colors.deepOrange.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                        )
                                      : null,
                                  child: InkWell(
                                    key: Key('maintenance_item_${req.id}'),
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            MaintenanceDetailScreen(
                                          request: req,
                                        ),
                                      ),
                                    ),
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
                                                  req.title,
                                                  style: textTheme.titleMedium
                                                      ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              StatusChip(
                                                label: _statusLabel(req.status),
                                                color: _statusColor(req.status),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${req.category} • ${DateFormatter.formatDate(req.createdAt)}'
                                            '${apartment != null ? ' • Daire ${apartment.doorNumber}' : ''}',
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            req.description,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              StatusChip(
                                                label:
                                                    'Öncelik: ${_priorityLabel(req.priority)}',
                                                color: _priorityColor(
                                                  req.priority,
                                                ),
                                              ),
                                              if (authRepo.isAdmin)
                                                Text(
                                                  assignedStaff != null
                                                      ? '${assignedStaff.roleId == 'guard' ? 'Güvenlik' : 'Personel'}: ${assignedStaff.fullName}'
                                                      : (req.assignedTo !=
                                                                  null &&
                                                              req.assignedTo!
                                                                  .isNotEmpty)
                                                          ? 'Görevli atandı'
                                                          : 'Atama bekliyor',
                                                  style: textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                    fontWeight:
                                                        FontWeight.w500,
                                                  ),
                                                ),
                                              if (photoCount > 0)
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.photo_outlined,
                                                      size: 16,
                                                      color: colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      '$photoCount fotoğraf',
                                                      style: textTheme.bodySmall
                                                          ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}