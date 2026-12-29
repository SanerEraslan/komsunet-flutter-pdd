// P-6.1 – KomşuNet tanıtım ekranı ve oturum/onay/site aktiflik durumuna göre yönlendiren AuthGate
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../providers/app_scope.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/status_chip.dart';
import '../admin/platform_admin_screen.dart';
import '../home/home_shell.dart';
import 'login_screen.dart';
import 'register_screen.dart';

enum _AccountBlockReason {
  pendingApproval,
  suspended,
  siteSuspended,
  subscriptionExpired,
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final authRepo = appState.authRepository;

    if (authRepo.isLoading) {
      return const Scaffold(
        body: LoadingView(message: 'Oturum kontrol ediliyor...'),
      );
    }

    final user = authRepo.currentUser;
    if (user != null) {
      if (!user.isActive) {
        return _AccountStatusScreen(
          user: user,
          reason: _AccountBlockReason.suspended,
        );
      }
      if (!user.isApproved) {
        return _AccountStatusScreen(
          user: user,
          reason: _AccountBlockReason.pendingApproval,
        );
      }
      if (authRepo.isSuperAdmin) {
        return const PlatformAdminScreen();
      }
      if (!authRepo.isCurrentSiteActive) {
        return _AccountStatusScreen(
          user: user,
          reason: _AccountBlockReason.siteSuspended,
          siteName: authRepo.currentSite?.name,
        );
      }
      if (authRepo.isCurrentSiteSubscriptionExpired) {
        return _AccountStatusScreen(
          user: user,
          reason: _AccountBlockReason.subscriptionExpired,
          siteName: authRepo.currentSite?.name,
        );
      }
      return const HomeShell();
    }

    return const SplashOnboardingScreen();
  }
}

class _AccountStatusScreen extends StatefulWidget {
  final UserModel user;
  final _AccountBlockReason reason;
  final String? siteName;

  const _AccountStatusScreen({
    required this.user,
    required this.reason,
    this.siteName,
  });

  @override
  State<_AccountStatusScreen> createState() => _AccountStatusScreenState();
}

class _AccountStatusScreenState extends State<_AccountStatusScreen> {
  bool _isRefreshing = false;
  bool _isSigningOut = false;

  String _formatError(Object e) {
    final text = e.toString().trim();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return text;
  }

  String _roleLabel(String roleId) {
    switch (roleId) {
      case 'super_admin':
        return 'Platform Yöneticisi';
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

  Future<void> _checkStatus() async {
    if (_isRefreshing || _isSigningOut) return;
    setState(() => _isRefreshing = true);
    final authRepo = AppScope.read(context).authRepository;
    try {
      await authRepo.refreshCurrentUser();
      if (!mounted) return;
      final refreshed = authRepo.currentUser;
      if (refreshed != null) {
        if (!refreshed.isActive) {
          showMessage(context, 'Hesabınız hâlâ askıda görünüyor.');
        } else if (!refreshed.isApproved) {
          showMessage(
            context,
            'Hesabınız henüz yönetici tarafından onaylanmadı.',
          );
        } else if (!authRepo.isCurrentSiteActive) {
          showMessage(context, 'Bağlı olduğunuz site hâlâ pasif görünüyor.');
        } else if (authRepo.isCurrentSiteSubscriptionExpired) {
          showMessage(
            context,
            'Bağlı olduğunuz sitenin lisans süresi dolmuş görünüyor.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _signOut() async {
    if (_isRefreshing || _isSigningOut) return;
    setState(() => _isSigningOut = true);
    try {
      await AppScope.read(context).authRepository.signOut();
    } catch (e) {
      if (mounted) {
        showMessage(context, _formatError(e), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSigningOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final roleText = _roleLabel(widget.user.roleId);
    final siteLabel = (widget.siteName?.trim().isNotEmpty ?? false)
        ? '"${widget.siteName!.trim()}" '
        : 'Bağlı olduğunuz site ';

    final (title, description, icon, accentColor, bgColor) = switch (
        widget.reason) {
      _AccountBlockReason.suspended => (
          'Hesabınız Askıya Alındı',
          'Hesabınız geçici olarak pasife alınmıştır. Bilgi için site yönetimiyle iletişime geçiniz.',
          Icons.block_rounded,
          colorScheme.error,
          colorScheme.errorContainer,
        ),
      _AccountBlockReason.siteSuspended => (
          'Site Erişimi Askıya Alındı',
          '${siteLabel}geçici olarak pasife alındığı için uygulama erişimi durdurulmuştur. Ayrıntılı bilgi için platform desteğiyle iletişime geçiniz.',
          Icons.domain_disabled_rounded,
          colorScheme.error,
          colorScheme.errorContainer,
        ),
      _AccountBlockReason.pendingApproval => (
          'Yönetici Onayı Bekleniyor',
          '$roleText başvurunuz site yöneticisine iletildi. Onay verildiğinde aşağıdaki butonla durumunuzu yenileyip uygulamaya giriş yapabilirsiniz.',
          Icons.hourglass_top_rounded,
          Colors.orange,
          Colors.orange.withAlpha(32),
        ),
      _AccountBlockReason.subscriptionExpired => (
          'Site Lisans Süresi Doldu',
          '${siteLabel}için tanımlanan abonelik süresi sona erdiğinden uygulama erişimi geçici olarak durdurulmuştur. Yenileme için platform desteğiyle iletişime geçiniz.',
          Icons.event_busy_rounded,
          colorScheme.error,
          colorScheme.errorContainer,
        ),
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.maxFormWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(icon, size: 46, color: accentColor),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    title,
                    style: textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  StatusChip(label: roleText, color: accentColor),
                  const SizedBox(height: 16),
                  Text(
                    description,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            if (widget.user.fullName.trim().isNotEmpty)
                              Text(
                                widget.user.fullName.trim(),
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            if (widget.user.email.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                widget.user.email,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('account_status_refresh_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      onPressed: (_isRefreshing || _isSigningOut)
                          ? null
                          : _checkStatus,
                      icon: _isRefreshing
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: const Text('Durumu Kontrol Et'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('account_status_logout_button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        foregroundColor: colorScheme.error,
                        side: BorderSide(color: colorScheme.error),
                      ),
                      onPressed:
                          (_isRefreshing || _isSigningOut) ? null : _signOut,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Çıkış Yap'),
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

class SplashOnboardingScreen extends StatelessWidget {
  const SplashOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 64).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppTheme.maxFormWidth,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Icon(
                            Icons.apartment_rounded,
                            size: 64,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'KomşuNet',
                          style: textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Akıllı Site ve Apartman Yönetim Sistemi',
                          style: textTheme.titleMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Aidat takibi, arıza bildirimi, duyurular, anketler ve ortak alan rezervasyonları tek platformda.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 40),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('onboarding_login_button'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const LoginScreen(),
                                ),
                              );
                            },
                            child: const Text('Giriş Yap'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            key: const Key('onboarding_register_button'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              );
                            },
                            child: const Text('Kayıt Ol'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Sitenize ait hesapla güvenle bağlanın',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.outline,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
