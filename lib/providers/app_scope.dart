// P-1.2 – InheritedNotifier tabanlı AppScope, güvenli yaşam döngüsü ve merkezi oturum temizliği
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../repositories/admin_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/community_repository.dart';
import '../repositories/finance_repository.dart';
import '../repositories/maintenance_repository.dart';
import '../repositories/notification_repository.dart';

class AppState extends ChangeNotifier {
  final AuthRepository authRepository;
  final AdminRepository adminRepository;
  final FinanceRepository financeRepository;
  final MaintenanceRepository maintenanceRepository;
  final CommunityRepository communityRepository;
  final NotificationRepository notificationRepository;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  String? _lastSessionKey;
  bool _isDisposed = false;
  bool _suppressChildNotify = false;

  AppState({
    AuthRepository? authRepository,
    AdminRepository? adminRepository,
    FinanceRepository? financeRepository,
    MaintenanceRepository? maintenanceRepository,
    CommunityRepository? communityRepository,
    NotificationRepository? notificationRepository,
  })  : authRepository = authRepository ?? AuthRepository(),
        adminRepository = adminRepository ?? AdminRepository(),
        financeRepository = financeRepository ?? FinanceRepository(),
        maintenanceRepository =
            maintenanceRepository ?? MaintenanceRepository(),
        communityRepository = communityRepository ?? CommunityRepository(),
        notificationRepository =
            notificationRepository ?? NotificationRepository() {
    _lastSessionKey = _sessionKeyFor(this.authRepository.currentUser);
    this.authRepository.addListener(_onAuthChanged);
    this.adminRepository.addListener(_onChildChanged);
    this.financeRepository.addListener(_onChildChanged);
    this.maintenanceRepository.addListener(_onChildChanged);
    this.communityRepository.addListener(_onChildChanged);
    this.notificationRepository.addListener(_onChildChanged);
  }

  String? _sessionKeyFor(UserModel? user) {
    if (user == null) return null;
    return '${user.id}|${user.siteId}|${user.roleId}';
  }

  void _onAuthChanged() {
    if (_isDisposed) return;
    final nextKey = _sessionKeyFor(authRepository.currentUser);
    if (nextKey != _lastSessionKey) {
      final hadPreviousSession = _lastSessionKey != null;
      _lastSessionKey = nextKey;
      if (nextKey == null || hadPreviousSession) {
        clearSessionData(notify: false);
      }
    }
    _safeNotify();
  }

  void _onChildChanged() {
    if (_isDisposed || _suppressChildNotify) return;
    _safeNotify();
  }

  void _safeNotify() {
    if (_isDisposed) return;
    notifyListeners();
  }

  void _clearAsync(Future<void> Function() task, String name) {
    unawaited(
      task().catchError((Object e, StackTrace st) {
        debugPrint('$name temizlenirken hata: $e\n$st');
      }),
    );
  }

  void clearSessionData({bool notify = true}) {
    if (_isDisposed || _suppressChildNotify) return;
    _suppressChildNotify = true;
    try {
      adminRepository.clear();
      _clearAsync(financeRepository.clear, 'FinanceRepository');
      _clearAsync(maintenanceRepository.clear, 'MaintenanceRepository');
      _clearAsync(communityRepository.clear, 'CommunityRepository');
      _clearAsync(notificationRepository.clear, 'NotificationRepository');
    } finally {
      _suppressChildNotify = false;
    }
    if (notify) _safeNotify();
  }

  bool isDarkMode(BuildContext context) {
    if (_themeMode == ThemeMode.system) {
      return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }

  void setThemeMode(ThemeMode mode) {
    if (_isDisposed || _themeMode == mode) return;
    _themeMode = mode;
    _safeNotify();
  }

  void toggleTheme({Brightness? platformBrightness}) {
    if (_isDisposed) return;
    final currentlyDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system &&
            platformBrightness == Brightness.dark);
    _themeMode = currentlyDark ? ThemeMode.light : ThemeMode.dark;
    _safeNotify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    authRepository.removeListener(_onAuthChanged);
    adminRepository.removeListener(_onChildChanged);
    financeRepository.removeListener(_onChildChanged);
    maintenanceRepository.removeListener(_onChildChanged);
    communityRepository.removeListener(_onChildChanged);
    notificationRepository.removeListener(_onChildChanged);
    authRepository.dispose();
    adminRepository.dispose();
    financeRepository.dispose();
    maintenanceRepository.dispose();
    communityRepository.dispose();
    notificationRepository.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({
    super.key,
    required AppState notifier,
    required super.child,
  }) : super(notifier: notifier);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    final notifier = scope?.notifier;
    if (notifier == null) {
      throw FlutterError('Widget ağacında AppScope bulunamadı.');
    }
    return notifier;
  }

  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    final notifier = scope?.notifier;
    if (notifier == null) {
      throw FlutterError('Widget ağacında AppScope bulunamadı.');
    }
    return notifier;
  }
}