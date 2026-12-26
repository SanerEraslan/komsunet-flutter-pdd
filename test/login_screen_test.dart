// P-12.3 – LoginScreen boş form ve geçersiz e-posta validasyon widget testleri
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komsunet/providers/app_scope.dart';
import 'package:komsunet/screens/auth/login_screen.dart';

void main() {
  Widget buildTestableLogin() {
    return AppScope(
      notifier: AppState(),
      child: const MaterialApp(home: LoginScreen()),
    );
  }

  testWidgets('Boş form gönderildiğinde validasyon hataları gösterilmeli', (tester) async {
    await tester.pumpWidget(buildTestableLogin());
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();

    expect(find.text('E-posta adresi boş bırakılamaz.'), findsOneWidget);
    expect(find.text('Şifre boş bırakılamaz.'), findsOneWidget);
  });

  testWidgets('Geçersiz e-posta ve kısa şifre girildiğinde hata gösterilmeli', (tester) async {
    await tester.pumpWidget(buildTestableLogin());
    await tester.enterText(find.byKey(const Key('emailField')), 'gecersiz-mail');
    await tester.enterText(find.byKey(const Key('passwordField')), '123');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();

    expect(find.text('Geçerli bir e-posta adresi giriniz.'), findsOneWidget);
    expect(find.text('Şifre en az 6 karakter olmalıdır.'), findsOneWidget);
  });
}
