// P-1.3 – Uygulama giriş noktası, Firebase başlatma ve AppScope sarmalayıcısı
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'providers/app_scope.dart';
import 'screens/auth/splash_onboarding_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final appState = AppState();
  runApp(
    AppScope(
      notifier: appState,
      child: const KomsuNetApp(),
    ),
  );
}

class KomsuNetApp extends StatelessWidget {
  const KomsuNetApp({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);

    return MaterialApp(
      title: 'KomşuNet',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: appState.themeMode,
      home: const AuthGate(),
    );
  }
}
