// P-6.3 – Üyelik türü (Sakin / Teknik Personel / Güvenlik / Kurulum Kodu ile Yönetici) kayıt ekranı
import 'package:flutter/material.dart';

import '../../core/utils/validators.dart';
import '../../models/block_model.dart';
import '../../models/site_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static final RegExp _inviteCodeRegex = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _doorNumberController = TextEditingController();
  final _inviteCodeController = TextEditingController();

  String _selectedRoleId = 'resident';
  String? _selectedSiteId;
  String? _selectedBlockId;

  int _blocksRequestId = 0;
  bool _isLoadingSites = true;
  bool _isLoadingBlocks = false;
  String? _locationError;
  String? _blocksError;
  bool _isSubmitting = false;
  bool _obscurePassword = true;

  bool get _isInviteRegistration => _selectedRoleId == 'admin_invite';
  bool get _requiresApartmentInfo => _selectedRoleId == 'resident';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSites());
  }

  @override
  void dispose() {
    _blocksRequestId++;
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _doorNumberController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  String _roleLabel(String roleId) {
    switch (roleId) {
      case 'staff':
        return 'Teknik Personel';
      case 'guard':
        return 'Güvenlik Görevlisi';
      case 'admin_invite':
        return 'Site Yöneticisi';
      default:
        return 'Daire Sakini';
    }
  }

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  Future<void> _loadSites() async {
    setState(() {
      _isLoadingSites = true;
      _locationError = null;
    });
    final adminRepo = AppScope.read(context).adminRepository;
    await adminRepo.loadSites();
    if (!mounted) return;
    setState(() {
      _isLoadingSites = false;
      _locationError = adminRepo.error;
    });
  }

  Future<void> _onRoleChanged(String? roleId) async {
    if (roleId == null || roleId == _selectedRoleId) return;
    setState(() {
      _selectedRoleId = roleId;
      if (!_requiresApartmentInfo) {
        _blocksRequestId++;
        _isLoadingBlocks = false;
        _selectedBlockId = null;
        _blocksError = null;
        _doorNumberController.clear();
      }
      if (!_isInviteRegistration) {
        _inviteCodeController.clear();
      }
    });
    if (_requiresApartmentInfo && _selectedSiteId != null) {
      await _loadBlocks(_selectedSiteId!);
    }
  }

  Future<void> _onSiteChanged(String? siteId) async {
    _blocksRequestId++;
    setState(() {
      _selectedSiteId = siteId;
      _selectedBlockId = null;
      _blocksError = null;
      if (siteId == null || !_requiresApartmentInfo) {
        _isLoadingBlocks = false;
      }
    });
    if (siteId == null || !_requiresApartmentInfo) return;
    await _loadBlocks(siteId);
  }

  Future<void> _loadBlocks(String siteId) async {
    final requestId = ++_blocksRequestId;
    setState(() {
      _isLoadingBlocks = true;
      _blocksError = null;
    });
    final adminRepo = AppScope.read(context).adminRepository;
    try {
      await adminRepo.loadBlocks(siteId);
    } catch (e) {
      if (mounted && requestId == _blocksRequestId) {
        setState(() => _blocksError = _formatError(e));
      }
    } finally {
      if (mounted && requestId == _blocksRequestId) {
        setState(() => _isLoadingBlocks = false);
      }
    }
  }

  BlockModel? _findBlock(List<BlockModel> blocks, String? blockId) {
    if (blockId == null || blockId.isEmpty) return null;
    for (final block in blocks) {
      if (block.id == blockId) return block;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSubmitting || (_requiresApartmentInfo && _isLoadingBlocks)) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final appState = AppScope.read(context);
    final authRepo = appState.authRepository;
    final adminRepo = appState.adminRepository;
    final notificationRepo = appState.notificationRepository;

    final fullName = _fullNameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;

    if (_isInviteRegistration) {
      final inviteCode = _inviteCodeController.text.trim().toUpperCase();
      setState(() => _isSubmitting = true);
      try {
        await authRepo.registerWithInvite(
          email: email,
          password: password,
          fullName: fullName,
          phone: phone,
          inviteCode: inviteCode,
        );
        if (!mounted || !authRepo.isAuthenticated) return;
        showMessage(
          context,
          'Site yöneticisi hesabınız oluşturuldu. Yönetim paneline yönlendiriliyorsunuz.',
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      } catch (e) {
        if (mounted) {
          showMessage(context, _formatError(e), isError: true);
        }
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
      return;
    }

    final siteId = _selectedSiteId;
    if (siteId == null ||
        !adminRepo.sites.any((s) => s.id == siteId && s.isAccessible)) {
      showMessage(
        context,
        'Lütfen aktif ve lisansı geçerli bir site seçiniz.',
        isError: true,
      );
      return;
    }

    if (_requiresApartmentInfo && _blocksError != null) {
      showMessage(
        context,
        'Blok bilgileri yüklenemedi. Lütfen tekrar deneyiniz.',
        isError: true,
      );
      return;
    }

    final siteBlocks =
        adminRepo.blocks.where((b) => b.siteId == siteId).toList();
    final block = _requiresApartmentInfo
        ? _findBlock(siteBlocks, _selectedBlockId)
        : null;
    if (_requiresApartmentInfo && siteBlocks.isNotEmpty && block == null) {
      showMessage(context, 'Lütfen bir blok seçiniz.', isError: true);
      return;
    }

    final roleId = _selectedRoleId;
    final doorNumber =
        _requiresApartmentInfo ? _doorNumberController.text.trim() : '';

    setState(() => _isSubmitting = true);

    try {
      await authRepo.register(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
        siteId: siteId,
        apartmentId: null,
        requestedBlockId: block?.id,
        requestedBlockName: block?.name,
        requestedDoorNumber: doorNumber.isNotEmpty ? doorNumber : null,
        roleId: roleId,
      );
      if (!mounted || !authRepo.isAuthenticated) return;

      final roleText = _roleLabel(roleId);
      final locationParts = <String>[
        if (block != null && block.name.isNotEmpty) block.name,
        if (doorNumber.isNotEmpty) 'Daire No $doorNumber',
      ];
      final aptSuffix =
          locationParts.isNotEmpty ? ' • ${locationParts.join(' - ')}' : '';
      try {
        await notificationRepo.notifyRoleSafe(
          siteId: siteId,
          targetRole: 'admin',
          title: 'Yeni $roleText Başvurusu',
          body: '$fullName ($roleText)$aptSuffix onayınızı bekliyor.',
          type: 'system',
        );
      } on Object catch (e) {
        debugPrint('Registration notification skipped: $e');
      }

      if (mounted) {
        showMessage(
          context,
          _requiresApartmentInfo
              ? 'Kaydınız alındı. Yönetici onayından ve daire atamasından sonra hesabınız aktif olacaktır.'
              : 'Kaydınız alındı. Yönetici onayından sonra hesabınız aktif olacaktır.',
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminRepo = AppScope.of(context).adminRepository;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final List<SiteModel> sites = adminRepo.sites
        .where((s) => s.isAccessible)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final effectiveSiteId =
        sites.any((s) => s.id == _selectedSiteId) ? _selectedSiteId : null;

    final List<BlockModel> blocks = adminRepo.blocks
        .where((b) => effectiveSiteId != null && b.siteId == effectiveSiteId)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final effectiveBlockId =
        blocks.any((b) => b.id == _selectedBlockId) ? _selectedBlockId : null;

    final isSubmitBlocked =
        _isSubmitting || (_requiresApartmentInfo && _isLoadingBlocks);

    final showEmptySites = !_isInviteRegistration &&
        !_isLoadingSites &&
        _locationError == null &&
        sites.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Kayıt Ol')),
      body: SafeArea(
        child: _isLoadingSites && !_isInviteRegistration
            ? const LoadingView(message: 'Site bilgileri yükleniyor...')
            : _locationError != null && !_isInviteRegistration
                ? ErrorView(message: _locationError!, onRetry: _loadSites)
                : showEmptySites
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.location_city_outlined,
                                size: 48,
                                color: colorScheme.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Kayıt olunabilecek aktif ve lisansı geçerli bir site bulunamadı.',
                                style: textTheme.titleMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: _loadSites,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Tekrar Dene'),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => _onRoleChanged('admin_invite'),
                                icon: const Icon(Icons.vpn_key_outlined),
                                label: const Text(
                                  'Kurulum Kodu ile Yönetici Kaydı',
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Form(
                          key: _formKey,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                DropdownButtonFormField<String>(
                                  key: const Key('registerRoleDropdown'),
                                  initialValue: _selectedRoleId,
                                  decoration: const InputDecoration(
                                    labelText: 'Üyelik Türü',
                                    prefixIcon: Icon(Icons.badge_outlined),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'resident',
                                      child: Text('Daire Sakini'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'staff',
                                      child: Text('Teknik Personel'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'guard',
                                      child: Text('Güvenlik Görevlisi'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'admin_invite',
                                      child:
                                          Text('Site Yöneticisi (Kurulum Kodu)'),
                                    ),
                                  ],
                                  onChanged:
                                      _isSubmitting ? null : _onRoleChanged,
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        _isInviteRegistration
                                            ? Icons.vpn_key_outlined
                                            : Icons.info_outline,
                                        size: 18,
                                        color: colorScheme.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _isInviteRegistration
                                              ? 'Platform yöneticisinin verdiği tek kullanımlık kurulum kodu ile hesabınız doğrudan Site Yöneticisi olarak onaylanır.'
                                              : _requiresApartmentInfo
                                                  ? 'Kaydınız site yöneticisinin onayı ve daire ataması sonrasında aktif olur.'
                                                  : 'Personel ve güvenlik hesapları daire bilgisi gerektirmez; yönetici onayı sonrasında ilgili panel açılır.',
                                          style: textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextFormField(
                                  key: const Key('registerFullNameField'),
                                  controller: _fullNameController,
                                  enabled: !_isSubmitting,
                                  autofillHints: const [AutofillHints.name],
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  validator: (v) =>
                                      Validators.requiredText(v, 'Ad Soyad'),
                                  decoration: const InputDecoration(
                                    labelText: 'Ad Soyad',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const Key('registerEmailField'),
                                  controller: _emailController,
                                  enabled: !_isSubmitting,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [AutofillHints.email],
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  validator: Validators.email,
                                  decoration: const InputDecoration(
                                    labelText: 'E-posta',
                                    prefixIcon: Icon(Icons.email_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const Key('registerPhoneField'),
                                  controller: _phoneController,
                                  enabled: !_isSubmitting,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.next,
                                  validator: Validators.phone,
                                  decoration: const InputDecoration(
                                    labelText: 'Telefon (05xx...)',
                                    prefixIcon: Icon(Icons.phone_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const Key('registerPasswordField'),
                                  controller: _passwordController,
                                  enabled: !_isSubmitting,
                                  autofillHints: const [
                                    AutofillHints.newPassword,
                                  ],
                                  obscureText: _obscurePassword,
                                  textInputAction: (_requiresApartmentInfo ||
                                          _isInviteRegistration)
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  onFieldSubmitted: (_) =>
                                      (!_requiresApartmentInfo &&
                                              !_isInviteRegistration &&
                                              !isSubmitBlocked)
                                          ? _submit()
                                          : null,
                                  validator: Validators.password,
                                  decoration: InputDecoration(
                                    labelText: 'Şifre',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Şifreyi göster'
                                          : 'Şifreyi gizle',
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () {
                                        setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                if (_isInviteRegistration)
                                  TextFormField(
                                    key: const Key('registerInviteCodeField'),
                                    controller: _inviteCodeController,
                                    enabled: !_isSubmitting,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) =>
                                        isSubmitBlocked ? null : _submit(),
                                    validator: (v) {
                                      final code = v?.trim() ?? '';
                                      if (code.isEmpty) {
                                        return 'Kurulum kodu zorunludur.';
                                      }
                                      if (!_inviteCodeRegex.hasMatch(code)) {
                                        return 'Kurulum kodu 16-64 karakter (harf, rakam, - veya _) olmalıdır.';
                                      }
                                      return null;
                                    },
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Kurulum Kodu (KN-XXXX-XXXX-XXXX-XXXX)',
                                      prefixIcon: Icon(Icons.vpn_key_outlined),
                                      helperText:
                                          'Kod tek kullanımlıktır ve siteyi otomatik seçer.',
                                    ),
                                  )
                                else ...[
                                  DropdownButtonFormField<String>(
                                    key: const Key('registerSiteDropdown'),
                                    initialValue: effectiveSiteId,
                                    decoration: const InputDecoration(
                                      labelText: 'Site Seçiniz',
                                      prefixIcon:
                                          Icon(Icons.location_city_outlined),
                                    ),
                                    items: sites
                                        .map(
                                          (s) => DropdownMenuItem(
                                            value: s.id,
                                            child: Text(s.name),
                                          ),
                                        )
                                        .toList(),
                                    onChanged:
                                        _isSubmitting ? null : _onSiteChanged,
                                    validator: (v) => v == null
                                        ? 'Site seçimi zorunludur.'
                                        : null,
                                  ),
                                  if (_requiresApartmentInfo) ...[
                                    if (_isLoadingBlocks) ...[
                                      const SizedBox(height: 16),
                                      const LinearProgressIndicator(),
                                    ] else if (_blocksError != null) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        'Bloklar yüklenemedi: $_blocksError',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: colorScheme.error,
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton.icon(
                                          onPressed: effectiveSiteId == null
                                              ? null
                                              : () =>
                                                  _loadBlocks(effectiveSiteId),
                                          icon: const Icon(
                                            Icons.refresh,
                                            size: 18,
                                          ),
                                          label: const Text('Tekrar Dene'),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    KeyedSubtree(
                                      key: ValueKey(
                                        'block_field_$effectiveSiteId',
                                      ),
                                      child: DropdownButtonFormField<String>(
                                        key: const Key('registerBlockDropdown'),
                                        initialValue: effectiveBlockId,
                                        decoration: InputDecoration(
                                          labelText: 'Blok Seçiniz',
                                          prefixIcon: const Icon(
                                            Icons.domain_outlined,
                                          ),
                                          helperText: effectiveSiteId != null &&
                                                  !_isLoadingBlocks &&
                                                  _blocksError == null &&
                                                  blocks.isEmpty
                                              ? 'Bu sitede tanımlı blok bulunamadı; daire numaranızı yazabilirsiniz.'
                                              : null,
                                        ),
                                        items: blocks
                                            .map(
                                              (b) => DropdownMenuItem(
                                                value: b.id,
                                                child: Text(b.name),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: _isSubmitting ||
                                                effectiveSiteId == null ||
                                                _isLoadingBlocks ||
                                                blocks.isEmpty
                                            ? null
                                            : (v) => setState(
                                                  () => _selectedBlockId = v,
                                                ),
                                        validator: (v) =>
                                            _requiresApartmentInfo &&
                                                    blocks.isNotEmpty &&
                                                    v == null
                                                ? 'Blok seçimi zorunludur.'
                                                : null,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    TextFormField(
                                      key: const Key('registerDoorNumberField'),
                                      controller: _doorNumberController,
                                      enabled: !_isSubmitting,
                                      maxLength: 20,
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => isSubmitBlocked
                                          ? null
                                          : _submit(),
                                      validator: (v) => _requiresApartmentInfo
                                          ? Validators.requiredText(
                                              v,
                                              'Daire No',
                                            )
                                          : null,
                                      decoration: const InputDecoration(
                                        labelText: 'Daire No (Örn. 12)',
                                        prefixIcon: Icon(
                                          Icons.door_front_door_outlined,
                                        ),
                                        helperText:
                                            'Başvurunuza kaydedilir; blok/daire çakışması onay sırasında kontrol edilir.',
                                      ),
                                    ),
                                  ],
                                ],
                                const SizedBox(height: 24),
                                FilledButton(
                                  key: const Key('registerButton'),
                                  onPressed: isSubmitBlocked ? null : _submit,
                                  child: _isSubmitting
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          _isInviteRegistration
                                              ? 'Yönetici Kaydını Tamamla'
                                              : 'Kayıt Ol',
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
      ),
    );
  }
}