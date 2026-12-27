// P-8.1 – Birleşik kullanıcı, onay, aktiflik, daire ve rol yönetim ekranı
import 'package:flutter/material.dart';

import '../../models/apartment_model.dart';
import '../../models/role_model.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../repositories/admin_repository.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';

enum _UserFilter { all, pending, inactive, resident, staff, guard, admin }

class UserManagementScreen extends StatefulWidget {
  final bool initialPendingFilter;
  const UserManagementScreen({super.key, this.initialPendingFilter = false});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  static const _noApartmentValue = '__none__';

  final _searchController = TextEditingController();
  late _UserFilter _selectedFilter;
  String _searchQuery = '';

  static final List<RoleModel> _availableRoles = [
    RoleModel(
      id: 'admin',
      name: 'Site Yöneticisi',
      description:
          'Tüm site, finans, kullanıcı ve sistem ayarlarına tam yetkili.',
      permissions: const ['all'],
      createdAt: DateTime(2026),
    ),
    RoleModel(
      id: 'resident',
      name: 'Daire Sakini',
      description:
          'Aidat ödeme, arıza bildirimi, anket ve rezervasyon işlemleri.',
      permissions: const ['dues_read', 'payment_create', 'maintenance_create'],
      createdAt: DateTime(2026),
    ),
    RoleModel(
      id: 'staff',
      name: 'Teknik Personel',
      description: 'Atanan arıza kayıtlarını görüntüleme ve durum güncelleme.',
      permissions: const ['maintenance_update'],
      createdAt: DateTime(2026),
    ),
    RoleModel(
      id: 'guard',
      name: 'Güvenlik Görevlisi',
      description: 'Araç plaka sorgulama ve duyuru görüntüleme.',
      permissions: const ['plate_lookup', 'announcements_read'],
      createdAt: DateTime(2026),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _selectedFilter =
        widget.initialPendingFilter ? _UserFilter.pending : _UserFilter.all;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final appState = AppScope.read(context);
    final siteId = appState.authRepository.currentUser?.siteId;
    if (siteId == null || siteId.isEmpty) return;
    String? auxError;
    await Future.wait([
      appState.adminRepository.loadUsers(siteId),
      appState.adminRepository.loadApartments(siteId).catchError((Object e) {
        auxError = 'Daireler yüklenemedi: $e';
      }),
      appState.adminRepository.loadBlocks(siteId).catchError((Object e) {
        auxError ??= 'Bloklar yüklenemedi: $e';
      }),
    ]);
    if (auxError != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auxError!),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  ApartmentModel? _findApartment(
    List<ApartmentModel> apartments,
    String? apartmentId,
  ) {
    if (apartmentId == null || apartmentId.isEmpty) return null;
    for (final apt in apartments) {
      if (apt.id == apartmentId) return apt;
    }
    return null;
  }

  List<ApartmentModel> _sortedApartments(
    List<ApartmentModel> apartments, [
    Map<String, String> blockNames = const {},
  ]) {
    final list = List<ApartmentModel>.from(apartments);
    list.sort((a, b) {
      final blockA = (blockNames[a.blockId] ?? '').toLowerCase();
      final blockB = (blockNames[b.blockId] ?? '').toLowerCase();
      final blockCmp = blockA.compareTo(blockB);
      if (blockCmp != 0) return blockCmp;
      final numA = int.tryParse(a.doorNumber.replaceAll(RegExp(r'\D'), ''));
      final numB = int.tryParse(b.doorNumber.replaceAll(RegExp(r'\D'), ''));
      if (numA != null && numB != null && numA != numB) {
        return numA.compareTo(numB);
      }
      return a.doorNumber.compareTo(b.doorNumber);
    });
    return list;
  }

  List<UserModel> _filterUsers(
    List<UserModel> users,
    List<ApartmentModel> apartments, [
    Map<String, String> blockNames = const {},
  ]) {
    final filtered = users.where((user) {
      switch (_selectedFilter) {
        case _UserFilter.pending:
          if (user.isApproved || !user.isActive) return false;
          break;
        case _UserFilter.inactive:
          if (user.isActive) return false;
          break;
        case _UserFilter.resident:
          if (user.roleId != 'resident') return false;
          break;
        case _UserFilter.staff:
          if (user.roleId != 'staff') return false;
          break;
        case _UserFilter.guard:
          if (user.roleId != 'guard') return false;
          break;
        case _UserFilter.admin:
          if (user.roleId != 'admin') return false;
          break;
        case _UserFilter.all:
          break;
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final apt = _findApartment(apartments, user.apartmentId);
        final aptBlock = apt != null ? (blockNames[apt.blockId] ?? '') : '';
        final doorText =
            apt != null ? '$aptBlock daire ${apt.doorNumber}'.toLowerCase() : '';
        final reqText =
            '${user.requestedBlockName ?? ''} ${user.requestedDoorNumber ?? ''}'
                .toLowerCase();
        if (!user.fullName.toLowerCase().contains(q) &&
            !user.email.toLowerCase().contains(q) &&
            !user.phone.toLowerCase().contains(q) &&
            !doorText.contains(q) &&
            !reqText.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isApproved != b.isApproved) return a.isApproved ? 1 : -1;
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
    });
    return filtered;
  }

  Future<void> _approveUser(UserModel user) async {
    final appState = AppScope.read(context);
    final isResidentWithoutApt = user.roleId == 'resident' &&
        (user.apartmentId == null || user.apartmentId!.trim().isEmpty);

    if (isResidentWithoutApt) {
      final proceed = await showConfirmDialog(
        context,
        title: 'Daire Atanmamış',
        message: (user.requestedDoorNumber?.trim().isNotEmpty ?? false)
            ? '${user.fullName} (${(user.requestedBlockName?.trim().isNotEmpty ?? false) ? '${user.requestedBlockName!.trim()} • ' : ''}Daire No ${user.requestedDoorNumber!.trim()} talebi) için henüz daire ataması yapılmadı. Daire atamadan onaylamak istiyor musunuz?'
            : '${user.fullName} daire sakini olarak kayıtlı ancak henüz bir dairesi atanmadı. Daire atamadan onaylamak istiyor musunuz?',
        confirmText: 'Yine de Onayla',
      );
      if (!proceed || !mounted) return;
    }

    try {
      await appState.adminRepository.approveUser(user.id, approved: true);
      await appState.notificationRepository.notifyUserSafe(
        siteId: user.siteId,
        userId: user.id,
        title: 'Üyeliğiniz Onaylandı',
        body:
            'Hesabınız ${_roleLabel(user.roleId)} olarak onaylandı. KomşuNet özelliklerini kullanabilirsiniz.',
        type: 'system',
      );
      if (mounted) {
        showMessage(
          context,
          '${user.fullName} (${_roleLabel(user.roleId)}) onaylandı.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    }
  }

  Future<void> _toggleActive(UserModel user, bool newValue) async {
    final appState = AppScope.read(context);
    if (!newValue) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Hesabı Askıya Al',
        message:
            '${user.fullName} hesabını askıya almak istediğinize emin misiniz? Onay kaydı korunur, ancak hesap pasife alınır.',
        confirmText: 'Askıya Al',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    try {
      await appState.adminRepository
          .setUserActive(user.id, isActive: newValue);
      await appState.notificationRepository.notifyUserSafe(
        siteId: user.siteId,
        userId: user.id,
        title: newValue ? 'Hesabınız Aktifleştirildi' : 'Hesabınız Askıya Alındı',
        body: newValue
            ? 'Hesabınız yönetici tarafından yeniden aktif hale getirildi.'
            : 'Hesabınız yönetici tarafından geçici olarak askıya alındı.',
        type: 'system',
      );
      if (mounted) {
        showMessage(
          context,
          newValue
              ? '${user.fullName} aktif hale getirildi.'
              : '${user.fullName} askıya alındı.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), isError: true);
    }
  }

  Future<void> _showRoleDialog(UserModel user) async {
    String selectedRoleId = user.roleId;
    final allowedRoles = _availableRoles
        .where(
          (r) =>
              r.id != 'admin' ||
              !user.isLockedOutOfAdmin ||
              user.roleId == 'admin',
        )
        .toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${user.fullName} – Rol Ata'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioGroup<String>(
                  groupValue: selectedRoleId,
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedRoleId = val);
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: allowedRoles.map((role) {
                      return RadioListTile<String>(
                        key: Key('role_option_${role.id}'),
                        value: role.id,
                        title: Text(role.name),
                        subtitle: Text(
                          role.description,
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      );
                    }).toList(),
                  ),
                ),
                if (user.isLockedOutOfAdmin && user.roleId != 'admin')
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 12, right: 12),
                    child: Text(
                      'Teknik personel veya güvenlik geçmişi olan hesaplar site yöneticisi olarak atanamaz.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('İptal'),
            ),
            FilledButton(
              key: const Key('role_assign_confirm_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && selectedRoleId != user.roleId && mounted) {
      final movingToWorker =
          selectedRoleId == 'staff' || selectedRoleId == 'guard';
      if (movingToWorker &&
          user.apartmentId != null &&
          user.apartmentId!.trim().isNotEmpty) {
        final proceed = await showConfirmDialog(
          context,
          title: 'Daire Ataması Kaldırılacak',
          message:
              '${user.fullName} rolü "${_roleLabel(selectedRoleId)}" olarak değiştirildiğinde mevcut daire ataması kaldırılacaktır. Devam edilsin mi?',
          confirmText: 'Devam Et',
        );
        if (!proceed || !mounted) return;
      }
      final appState = AppScope.read(context);
      try {
        await appState.adminRepository.assignRole(
          user.id,
          selectedRoleId,
          syncApartmentOwnership: true,
        );
        await appState.notificationRepository.notifyUserSafe(
          siteId: user.siteId,
          userId: user.id,
          title: 'Rolünüz Güncellendi',
          body:
              'Site yöneticisi hesabınızın rolünü "${_roleLabel(selectedRoleId)}" olarak güncelledi.',
          type: 'system',
        );
        if (mounted) {
          showMessage(
            context,
            '${user.fullName} rolü "${_roleLabel(selectedRoleId)}" olarak güncellendi.',
          );
        }
      } catch (e) {
        if (mounted) showMessage(context, e.toString(), isError: true);
      }
    }
  }

  Future<void> _showApartmentDialog(UserModel user) async {
    final appState = AppScope.read(context);
    final blockNames = <String, String>{
      for (final b in appState.adminRepository.blocks) b.id: b.name.trim(),
    };
    final apartments = _sortedApartments(
      appState.adminRepository.apartments,
      blockNames,
    );
    if (apartments.isEmpty) {
      showMessage(
        context,
        'Bu sitede tanımlı daire bulunamadı.',
        isError: true,
      );
      return;
    }

    final occupantsByApt = <String, List<String>>{};
    for (final other in appState.adminRepository.users) {
      if (other.id == user.id || !other.isActive) continue;
      final aptId = other.apartmentId?.trim() ?? '';
      if (aptId.isEmpty) continue;
      occupantsByApt.putIfAbsent(aptId, () => []).add(
            other.fullName.trim().isNotEmpty
                ? other.fullName.trim()
                : other.email,
          );
    }

    String selectedKey =
        (user.apartmentId != null && user.apartmentId!.trim().isNotEmpty)
            ? user.apartmentId!.trim()
            : _noApartmentValue;
    if (selectedKey == _noApartmentValue &&
        (user.requestedDoorNumber?.trim().isNotEmpty ?? false)) {
      final reqDoor = user.requestedDoorNumber!.trim().toLowerCase();
      final reqBlockId = user.requestedBlockId?.trim() ?? '';
      for (final apt in apartments) {
        final doorMatch = apt.doorNumber.trim().toLowerCase() == reqDoor;
        final blockMatch =
            reqBlockId.isEmpty || apt.blockId.trim() == reqBlockId;
        if (doorMatch && blockMatch) {
          selectedKey = apt.id;
          break;
        }
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${user.fullName} – Daire Ata'),
          content: SingleChildScrollView(
            child: RadioGroup<String>(
              groupValue: selectedKey,
              onChanged: (val) {
                if (val != null) setDialogState(() => selectedKey = val);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const RadioListTile<String>(
                    value: _noApartmentValue,
                    title: Text('Daire Atamasını Kaldır'),
                    subtitle: Text('Personel, görevli veya boş kayıtlar için'),
                  ),
                  const Divider(height: 8),
                  ...apartments.map((apt) {
                    final bName = blockNames[apt.blockId] ?? '';
                    final titleText = bName.isNotEmpty
                        ? '$bName • Daire No: ${apt.doorNumber}'
                        : 'Daire No: ${apt.doorNumber}';
                    final occ = occupantsByApt[apt.id] ?? const [];
                    final occText = occ.isNotEmpty
                        ? ' • Dolu: ${occ.join(', ')}'
                        : ' • Boş';
                    return RadioListTile<String>(
                      value: apt.id,
                      title: Text(titleText),
                      subtitle: Text('Kat ${apt.floor}$occText'),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('İptal'),
            ),
            FilledButton(
              key: const Key('apartment_assign_confirm_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final newApartmentId =
          selectedKey == _noApartmentValue ? null : selectedKey;
      final currentApartmentId =
          (user.apartmentId != null && user.apartmentId!.trim().isNotEmpty)
              ? user.apartmentId!.trim()
              : null;
      if (newApartmentId == currentApartmentId) return;

      var allowOccupied = false;
      if (newApartmentId != null) {
        final existingOccupants = occupantsByApt[newApartmentId] ?? const [];
        if (existingOccupants.isNotEmpty) {
          final proceed = await showConfirmDialog(
            context,
            title: 'Daire Zaten Dolu',
            message:
                'Bu dairede zaten kayıtlı kullanıcı var (${existingOccupants.join(', ')}). Aynı daireye ikinci kullanıcı atamak istiyor musunuz?',
            confirmText: 'Yine de Ata',
          );
          if (!proceed || !mounted) return;
          allowOccupied = true;
        }
      }

      try {
        await appState.adminRepository.assignApartment(
          user.id,
          newApartmentId,
          allowOccupied: allowOccupied,
        );
        final apt = _findApartment(apartments, newApartmentId);
        final bName = apt != null ? (blockNames[apt.blockId] ?? '') : '';
        final aptLabel = apt == null
            ? ''
            : (bName.isNotEmpty
                ? '$bName Daire No ${apt.doorNumber} (Kat ${apt.floor})'
                : 'Daire No ${apt.doorNumber} (Kat ${apt.floor})');
        await appState.notificationRepository.notifyUserSafe(
          siteId: user.siteId,
          userId: user.id,
          title: apt != null ? 'Daire Atamanız Yapıldı' : 'Daire Atamanız Kaldırıldı',
          body: apt != null
              ? 'Hesabınız $aptLabel ile ilişkilendirildi.'
              : 'Hesabınızdaki daire eşleştirmesi yönetici tarafından kaldırıldı.',
          type: 'system',
        );
        if (mounted) {
          showMessage(
            context,
            apt != null
                ? '${user.fullName} → $aptLabel olarak güncellendi.'
                : '${user.fullName} daire ataması kaldırıldı.',
          );
        }
      } catch (e) {
        if (mounted) showMessage(context, e.toString(), isError: true);
      }
    }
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

  Color _roleColor(String roleId) {
    switch (roleId) {
      case 'admin':
        return Colors.indigo;
      case 'staff':
        return Colors.teal;
      case 'guard':
        return Colors.deepPurple;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;
    final adminRepo = appState.adminRepository;

    if (!authRepo.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kullanıcı & Rol Yönetimi')),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Yetkisiz Erişim',
          message: 'Bu ekrana sadece Site Yöneticisi erişebilir.',
        ),
      );
    }

    final users = adminRepo.users;
    final apartments = adminRepo.apartments;
    final blockNames = <String, String>{
      for (final b in adminRepo.blocks) b.id: b.name.trim(),
    };
    final pendingCount = users.where((u) => !u.isApproved && u.isActive).length;
    final inactiveCount = users.where((u) => !u.isActive).length;
    final filteredUsers = _filterUsers(users, apartments, blockNames);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kullanıcı & Rol Yönetimi'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              key: const Key('userSearchField'),
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Ad, e-posta, telefon veya daire ara...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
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
              children: [
                _buildFilterChip(_UserFilter.all, 'Tümü (${users.length})'),
                const SizedBox(width: 8),
                _buildFilterChip(
                  _UserFilter.pending,
                  'Onay Bekleyenler ($pendingCount)',
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  _UserFilter.inactive,
                  'Pasif ($inactiveCount)',
                ),
                const SizedBox(width: 8),
                _buildFilterChip(_UserFilter.resident, 'Daire Sakini'),
                const SizedBox(width: 8),
                _buildFilterChip(_UserFilter.staff, 'Teknik Personel'),
                const SizedBox(width: 8),
                _buildFilterChip(_UserFilter.guard, 'Güvenlik'),
                const SizedBox(width: 8),
                _buildFilterChip(_UserFilter.admin, 'Yönetici'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildBody(
              adminRepo,
              filteredUsers,
              apartments,
              authRepo.currentUser?.id,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(_UserFilter filter, String label) {
    return FilterChip(
      key: Key('user_filter_${filter.name}'),
      label: Text(label),
      selected: _selectedFilter == filter,
      onSelected: (_) => setState(() => _selectedFilter = filter),
    );
  }

  Widget _buildBody(
    AdminRepository adminRepo,
    List<UserModel> filteredUsers,
    List<ApartmentModel> apartments,
    String? currentUserId,
  ) {
    if (adminRepo.isLoading) {
      return const LoadingView(message: 'Kullanıcılar yükleniyor...');
    }
    if (adminRepo.error != null) {
      return ErrorView(message: adminRepo.error!, onRetry: _loadData);
    }
    if (filteredUsers.isEmpty) {
      return const EmptyState(
        icon: Icons.group_off_outlined,
        message: 'Seçilen kritere uygun kullanıcı bulunamadı.',
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: filteredUsers.length,
        itemBuilder: (context, index) {
          final user = filteredUsers[index];
          final apartment = _findApartment(apartments, user.apartmentId);
          final isSelf = user.id == currentUserId;
          final displayName = user.fullName.trim().isNotEmpty
              ? user.fullName.trim()
              : 'İsimsiz Kullanıcı';

          final adminRepo = AppScope.of(context).adminRepository;
          final allUsers = adminRepo.users;
          final blockNames = <String, String>{
            for (final b in adminRepo.blocks) b.id: b.name.trim(),
          };
          final aptBlockName =
              apartment != null ? (blockNames[apartment.blockId] ?? '') : '';
          final reqBlockText = (user.requestedBlockName ?? '').trim().isNotEmpty
              ? user.requestedBlockName!.trim()
              : (blockNames[user.requestedBlockId ?? ''] ?? '');
          final reqDoorText = (user.requestedDoorNumber ?? '').trim();
          final reqBlockId = (user.requestedBlockId ?? '').trim();
          final hasDuplicateRequest = apartment == null &&
              user.roleId == 'resident' &&
              reqDoorText.isNotEmpty &&
              allUsers.any((other) {
                if (other.id == user.id || !other.isActive) return false;
                final otherAptId = (other.apartmentId ?? '').trim();
                final sameReq = otherAptId.isEmpty &&
                    (other.requestedDoorNumber ?? '').trim().toLowerCase() ==
                        reqDoorText.toLowerCase() &&
                    (other.requestedBlockId ?? '').trim() == reqBlockId;
                final matchesOccupied = otherAptId.isNotEmpty &&
                    apartments.any((a) =>
                        a.id == otherAptId &&
                        a.doorNumber.trim().toLowerCase() ==
                            reqDoorText.toLowerCase() &&
                        (reqBlockId.isEmpty ||
                            a.blockId.trim() == reqBlockId));
                return sameReq || matchesOccupied;
              });

          final apartmentText = apartment != null
              ? (aptBlockName.isNotEmpty
                  ? 'Daire: $aptBlockName • No ${apartment.doorNumber} • Kat ${apartment.floor}'
                  : 'Daire: No ${apartment.doorNumber} • Kat ${apartment.floor}')
              : user.roleId == 'resident'
                  ? (reqDoorText.isNotEmpty
                      ? 'Talep: ${reqBlockText.isNotEmpty ? '$reqBlockText • ' : ''}Daire No $reqDoorText'
                          '${hasDuplicateRequest ? ' (⚠ Çakışan kayıt var)' : ''}'
                      : 'Daire: Henüz atanmadı')
                  : 'Daire: Atanmamış (Personel / Görevli)';

          final apartmentColor = apartment != null
              ? colorScheme.onSurface
              : user.roleId == 'resident'
                  ? colorScheme.error
                  : colorScheme.onSurfaceVariant;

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
                        backgroundColor: colorScheme.primaryContainer,
                        child: Text(
                          displayName[0].toUpperCase(),
                          style: TextStyle(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSelf ? '$displayName (Siz)' : displayName,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (user.email.isNotEmpty)
                              Text(
                                user.email,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (user.phone.isNotEmpty)
                              Text(
                                user.phone,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          StatusChip(
                            label: _roleLabel(user.roleId),
                            color: _roleColor(user.roleId),
                          ),
                          if (!user.isApproved) ...[
                            const SizedBox(height: 6),
                            const StatusChip(
                              label: 'Onay Bekliyor',
                              color: Colors.orange,
                            ),
                          ],
                          if (!user.isActive) ...[
                            const SizedBox(height: 6),
                            const StatusChip(
                              label: 'Pasif',
                              color: Colors.red,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          apartmentText,
                          style: textTheme.bodySmall?.copyWith(
                            color: apartmentColor,
                          ),
                        ),
                      ),
                      if (user.roleId == 'resident' ||
                          user.roleId == 'admin' ||
                          apartment != null)
                        TextButton.icon(
                          key: Key('assign_apartment_button_${user.id}'),
                          onPressed: () => _showApartmentDialog(user),
                          icon: const Icon(
                            Icons.door_front_door_outlined,
                            size: 18,
                          ),
                          label: Text(
                            apartment != null ? 'Daire Değiştir' : 'Daire Ata',
                          ),
                        ),
                    ],
                  ),
                  if (!isSelf) ...[
                    const Divider(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        if (user.isApproved)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('Aktif'),
                              Switch(
                                key: Key('active_switch_${user.id}'),
                                value: user.isActive,
                                onChanged: (val) => _toggleActive(user, val),
                              ),
                            ],
                          )
                        else
                          FilledButton.icon(
                            key: Key('approve_user_button_${user.id}'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            onPressed: () => _approveUser(user),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('Onayla'),
                          ),
                        TextButton.icon(
                          key: Key('assign_role_button_${user.id}'),
                          onPressed: () => _showRoleDialog(user),
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          label: const Text('Rol Ata'),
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
  }
}