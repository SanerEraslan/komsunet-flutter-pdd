// P-7.3 – Kullanıcı profili, güvenli plaka yönetimi, sistem teması uyumlu ayar ve merkezi çıkış (ProfileScreen)
import 'package:flutter/material.dart';

import '../../models/apartment_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/status_chip.dart';
import '../settings/notifications_settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final Set<String> _removingPlates = {};
  bool _isSigningOut = false;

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
        return Colors.deepOrange;
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _reload() async {
    final appState = AppScope.read(context);
    final user = appState.authRepository.currentUser;
    if (user == null) return;
    try {
      await Future.wait([
        if (user.siteId.isNotEmpty &&
            appState.authRepository.isResident &&
            (user.apartmentId?.trim().isNotEmpty ?? false))
          appState.adminRepository.loadApartmentById(user.apartmentId!.trim())
        else if (user.siteId.isNotEmpty)
          appState.adminRepository.loadApartments(user.siteId),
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
          'Bilgiler yenilenemedi: ${_formatError(e)}',
          isError: true,
        );
      }
    }
  }

  Future<void> _showAddPlateDialog(
    ApartmentModel apartment,
    String siteId,
    List<ApartmentModel> allApartments,
  ) async {
    final ownNormalized = apartment.licensePlates.map(_normalizePlate).toSet();
    final otherApartmentPlates = <String, String>{};
    for (final apt in allApartments) {
      if (apt.id == apartment.id) continue;
      for (final p in apt.licensePlates) {
        final norm = _normalizePlate(p);
        if (norm.isNotEmpty) {
          otherApartmentPlates[norm] = apt.doorNumber;
        }
      }
    }

    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddPlateDialog(
        apartmentId: apartment.id,
        siteId: siteId,
        ownNormalizedPlates: ownNormalized,
        otherApartmentPlates: otherApartmentPlates,
      ),
    );
    if (added == true && mounted) {
      showMessage(context, 'Araç plakası eklendi.');
    }
  }

  Future<void> _confirmRemovePlate(
    ApartmentModel apartment,
    String siteId,
    String plate,
  ) async {
    if (_removingPlates.contains(plate)) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Plakayı Sil',
      message: '$plate plakasını dairenizden kaldırmak istediğinize emin misiniz?',
      confirmText: 'Sil',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _removingPlates.add(plate));
    try {
      final appState = AppScope.read(context);
      await appState.adminRepository.removeLicensePlate(
        apartmentId: apartment.id,
        siteId: siteId,
        plate: plate,
        reloadSingle: appState.authRepository.isResident,
      );
      if (mounted) {
        showMessage(context, 'Plaka kaldırıldı.');
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _removingPlates.remove(plate));
      }
    }
  }

  Future<void> _signOut() async {
    if (_isSigningOut) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Çıkış Yap',
      message: 'Hesabınızdan çıkış yapmak istediğinize emin misiniz?',
      confirmText: 'Çıkış Yap',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isSigningOut = true);
    try {
      await AppScope.read(context).authRepository.signOut();
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  Widget _buildInitialAvatar(BuildContext context, String fullName) {
    final colorScheme = Theme.of(context).colorScheme;
    final trimmed = fullName.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : '?';
    return Text(
      initial,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.bold,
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
          message: 'Kullanıcı bilgileri yüklenemedi.',
        ),
      );
    }

    final allApartments = appState.adminRepository.apartments;
    ApartmentModel? apartment;
    if (user.apartmentId != null && user.apartmentId!.isNotEmpty) {
      for (final a in allApartments) {
        if (a.id == user.apartmentId) {
          apartment = a;
          break;
        }
      }
    }

    final isDark = appState.isDarkMode(context);
    final photoUrl = user.photoUrl?.trim() ?? '';
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: colorScheme.primaryContainer,
                      child: photoUrl.isNotEmpty
                          ? ClipOval(
                              child: Image.network(
                                photoUrl,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (ctx, error, stackTrace) =>
                                    _buildInitialAvatar(ctx, user.fullName),
                              ),
                            )
                          : _buildInitialAvatar(context, user.fullName),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName.trim().isNotEmpty
                                ? user.fullName.trim()
                                : 'Kullanıcı',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusChip(
                                label: _roleLabel(user.roleId),
                                color: _roleColor(user.roleId),
                              ),
                              if (!user.isApproved)
                                const StatusChip(
                                  label: 'Onay Bekliyor',
                                  color: Colors.orange,
                                ),
                            ],
                          ),
                          if (user.email.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              user.email.trim(),
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          if (user.phone.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              user.phone.trim(),
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (apartment != null) ...[
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.door_front_door_outlined),
                      title: const Text('Daire Bilgisi'),
                      subtitle: Text(
                        'No: ${apartment.doorNumber} • Kat: ${apartment.floor}',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.directions_car_outlined),
                      title: const Text('Kayıtlı Araç Plakaları'),
                      trailing: TextButton.icon(
                        key: const Key('profile_add_plate_button'),
                        onPressed: () => _showAddPlateDialog(
                          apartment!,
                          user.siteId,
                          allApartments,
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Ekle'),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: apartment.licensePlates.isEmpty
                          ? Text(
                              'Kayıtlı araç plakası bulunmuyor.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            )
                          : Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: apartment.licensePlates.map((plate) {
                                final isRemoving =
                                    _removingPlates.contains(plate);
                                return Chip(
                                  avatar: isRemoving
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.directions_car,
                                          size: 16,
                                        ),
                                  label: Text(plate),
                                  onDeleted: isRemoving
                                      ? null
                                      : () => _confirmRemovePlate(
                                            apartment!,
                                            user.siteId,
                                            plate,
                                          ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else if (authRepo.isResident) ...[
              Card(
                child: ListTile(
                  leading: Icon(
                    Icons.door_front_door_outlined,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  title: const Text('Daire Bilgisi'),
                  subtitle: const Text(
                    'Hesabınıza henüz bir daire atanmamış. Yöneticiyle iletişime geçiniz.',
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('profile_dark_mode_switch'),
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Koyu Tema'),
                    subtitle: Text(isDark ? 'Açık' : 'Kapalı'),
                    value: isDark,
                    onChanged: (_) => appState.toggleTheme(
                      platformBrightness:
                          MediaQuery.platformBrightnessOf(context),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Bildirimler ve Ayarlar'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NotificationsSettingsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              key: const Key('profile_logout_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colorScheme.error,
                side: BorderSide(color: colorScheme.error),
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _isSigningOut ? null : _signOut,
              icon: _isSigningOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded),
              label: const Text('Çıkış Yap'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddPlateDialog extends StatefulWidget {
  final String apartmentId;
  final String siteId;
  final Set<String> ownNormalizedPlates;
  final Map<String, String> otherApartmentPlates;

  const _AddPlateDialog({
    required this.apartmentId,
    required this.siteId,
    required this.ownNormalizedPlates,
    required this.otherApartmentPlates,
  });

  @override
  State<_AddPlateDialog> createState() => _AddPlateDialogState();
}

class _AddPlateDialogState extends State<_AddPlateDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  String? _serverError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _normalize(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_]+'), '');
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    setState(() => _serverError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final formattedPlate = _controller.text
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-_]+'), ' ');
    setState(() => _isSaving = true);
    try {
      final appState = AppScope.read(context);
      await appState.adminRepository.addLicensePlate(
        apartmentId: widget.apartmentId,
        siteId: widget.siteId,
        plate: formattedPlate,
        reloadSingle: appState.authRepository.isResident,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        final msg = e.toString().trim();
        setState(() {
          _isSaving = false;
          _serverError = msg.startsWith('Exception: ') ? msg.substring(11) : msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni Araç Plakası Ekle'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('add_plate_field'),
              controller: _controller,
              enabled: !_isSaving,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Plaka',
                hintText: 'Örn: 44 ABC 123',
                prefixIcon: Icon(Icons.directions_car_outlined),
              ),
              validator: (value) {
                final normalized = _normalize(value ?? '');
                if (normalized.length < 5 || normalized.length > 12) {
                  return 'Plaka 5–12 harf/rakam arasında olmalıdır.';
                }
                if (!RegExp(r'^[A-Z0-9]+$').hasMatch(normalized)) {
                  return 'Yalnızca İngilizce harf, rakam ve boşluk kullanınız.';
                }
                if (widget.ownNormalizedPlates.contains(normalized)) {
                  return 'Bu plaka dairenizde zaten kayıtlı.';
                }
                final otherDoor = widget.otherApartmentPlates[normalized];
                if (otherDoor != null) {
                  return 'Bu plaka başka bir dairede (No: $otherDoor) kayıtlı.';
                }
                return null;
              },
            ),
            if (_serverError != null) ...[
              const SizedBox(height: 8),
              Text(
                _serverError!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('İptal'),
        ),
        FilledButton(
          key: const Key('save_plate_button'),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Ekle'),
        ),
      ],
    );
  }
}