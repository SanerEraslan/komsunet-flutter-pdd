# Modül P-6 – P-8: Kimlik Doğrulama, Ana Kabuk ve Yönetim

## P-6: Giriş, Kayıt ve Yönlendirme

- `lib/screens/auth/splash_onboarding_screen.dart` (`P-6.1`) — Tanıtım ekranı ve oturum/onay/site aktiflik durumuna göre yönlendiren `AuthGate`.
- `lib/screens/auth/login_screen.dart` (`P-6.2`) — Kullanıcı giriş ekranı.
- `lib/screens/auth/register_screen.dart` (`P-6.3`) — Üyelik türüne göre (Sakin, Teknik Personel, Güvenlik, Kurulum Kodu ile Yönetici) kayıt ekranı.

## P-7: Ana Kabuk, Panel, Profil ve Platform Yönetimi

- `lib/screens/home/home_shell.dart` (`P-7.1`) — Mobilde `NavigationBar`, masaüstünde `NavigationRail` sunan responsive ana kabuk; canlı rozetli ve rol bazlı yükleme (`financeRepository`, `maintenanceRepository`, `communityRepository` `userId`/`roleId`/`apartmentId` ile çağrılır).
- `lib/screens/dashboard/dashboard_screen.dart` (`P-7.2`) — `StatCard` tabanlı, taşma korumalı, rol bazlı özet panel. `communityRepository.loadAll` rol/daire bilgisiyle çağrılır (`a4b57e4`).
- `lib/screens/profile/profile_screen.dart` (`P-7.3`) — Kullanıcı profili, plaka yönetimi, sistem teması uyumu ve merkezi çıkış.
- `lib/screens/admin/platform_admin_screen.dart` (`P-7.8`) — `super_admin` için 4 sekmeli platform yönetimi (siteler, bloklar, yöneticiler ve sekmeler; büyük dosya, ileride alt bileşenlere bölünmeye uygundur).
- `lib/screens/admin/platform_admin_tabs.dart` (`P-7.9`) — `PlatformAdminScreen` sekmeleri (Davet Kodları, Platform Duyuruları ve Denetim Günlüğü).

## P-8: Site Kullanıcı Yönetimi

- `lib/screens/admin/user_management_screen.dart` (`P-8.1`) — Birleşik kullanıcı, onay, aktiflik, daire ve rol yönetim ekranı.
- `lib/screens/admin/user_approval_screen.dart` (`P-8.2`) — `UserManagementScreen` ekranına *Onay Bekleyenler* filtresiyle yönlendiren sarmalayıcı (13 satır).
