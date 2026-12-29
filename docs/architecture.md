# KomşuNet Mimari Özeti

## 1. Katmanlı Yapı

Proje `lib/` altında 64 Dart dosyasından oluşur ve sorumlulukları net biçimde ayırır:

- `lib/core/` — Tema (`app_theme.dart`), doğrulama (`validators.dart`), finans hesapları (`finance_calculator.dart`) ve tarih/para formatlama (`date_formatter.dart`).
- `lib/models/` — Firestore belgelerini tip güvenli haritalayan 19 model sınıfı.
- `lib/services/` — FirebaseAuth (`auth_service.dart`) ve byte tabanlı Storage (`storage_service.dart`) sarmalayıcıları (lazy instance).
- `lib/repositories/` — İş kurallarını, canlı `snapshots()` aboneliklerini ve yazma doğrulamalarını yöneten 6 repository sınıfı + `RepositoryException`.
- `lib/providers/` — `InheritedNotifier` tabanlı `AppScope` ile bağımlılık paylaşımı ve merkezi oturum temizliği (`clear()`).
- `lib/screens/` — 22 Dart dosyası (yönlendirme sarmalayıcısı `user_approval_screen.dart` ve sekme bileşen dosyası `platform_admin_tabs.dart` dahil).
- `lib/widgets/` — Tekrar kullanılabilir ortak bileşenler (`empty_state`, `loading_view`, `error_view`, `confirm_dialog`, `status_chip`, `stat_card`, `attachment_preview`).
- `lib/main.dart` ve `lib/firebase_options.dart` — Uygulama giriş noktası ve FlutterFire CLI yapılandırması.

## 2. Paket Bağımlılıkları (`pubspec.yaml`)

- `firebase_core: ^5.3.0`
- `firebase_auth: ^7.2.0`
- `cloud_firestore: ^7.3.0`
- `firebase_storage: ^14.2.0` (servis hazır; belge yükleme/kural güncellemesi şimdilik devre dışı)
- `image_picker: ^1.2.4`
- `file_picker: ^13.6.3`
- `url_launcher: ^6.3.3`
- `cupertino_icons: ^1.0.8`
- Geliştirme: `flutter_test`, `flutter_lints: ^6.0.0`

## 3. Rol Modeli

| Rol (`roleId`) | Erişim Özeti |
| :--- | :--- |
| `super_admin` | Platform genelinde site, blok, kurulum/davet kodu, platform duyurusu ve denetim günlüğü yönetimi. |
| `admin` | Kendi aktif sitesi kapsamında kullanıcı onayı, daireler, aidat/ödeme/gider, arıza, topluluk, tesis ve rezervasyon onayları. |
| `resident` | Kendi sitesindeki duyuru/anket/tesis okuma; yalnızca kendi dairesine ait ödeme, arıza ve rezervasyon kayıtları. |
| `staff` | Arıza yönetimi ve atanmış işler; finans ve rezervasyon dinleyicileri fail-closed boş bırakılır. |
| `guard` | Panel/bakım/bildirim kapsamı; finans ve rezervasyon dinleyicileri fail-closed boş bırakılır. |

## 4. Canlı Dinleme, Yarış Koruması ve Test Edilebilirlik

- **Yarış koruması (`_loadGeneration`):** `loadAll()` ve benzeri yükleyiciler her çağrıda nesil sayacını artırır; eski abonelikten gelen geç yanıtlar ve dispose sonrası çağrılar yok sayılır.
- **Güvenli oturum temizliği (`clear()`):** Çıkış veya site/rol/daire değişiminde abonelikler iptal edilir, bellek içi listeler ve yükleme bayrakları sıfırlanır.
- **Çoklu stream hata yönetimi:** `CommunityRepository` (5 stream) ve `FinanceRepository` (3 stream), tek bir stream hata verdiğinde kalan akışlar sonuçlanmadan `_isLoading = false` yapmaz.
- **Bağımlılık enjeksiyonu (`_firestoreOverride`):** Repository sınıfları `FirebaseFirestore?` parametresi alır; `test/community_repository_test.dart` bu sayede harici test paketi olmadan bellek içi sahte Firestore ile çalışır.

## 5. Responsive ve Çapraz Platform Tasarım

- **Ana kabuk (`home_shell.dart`):** Mobilde `NavigationBar`, masaüstünde `NavigationRail` düzenine geçer.
- **Tema (`app_theme.dart`):** Material 3 Light/Dark temaları; global buton yükseklikleri `ElevatedButton`/`FilledButton` için `Size(0, 48)`, `OutlinedButton` için `Size(0, 44)` olarak tanımlanır (`double.infinity` kullanılmaz).
- **Kamera desteği:** `payment_submit_screen.dart` ve `maintenance_form_screen.dart` içinde `_supportsCamera` getter'ı `!kIsWeb` ve mobil (`TargetPlatform.android` / `TargetPlatform.iOS`) kontrolü yapar.
- **Görsel önizleme (`attachment_preview.dart`):** Tam ekran görsel arka planı ve şeffaf koyu etiket rozetleri açık/koyu temada kontrastı korumak için bilinçli olarak siyah/beyaz tonlar kullanır.

## 6. Bilinen Mimari Sınırlar

1. **Belge yükleme ve `storage.rules`:** Kullanıcı kararıyla aktif belge yükleme kapsam dışı bırakıldığından `storage.rules` değiştirilmemiştir.
2. **Sakin -> Yönetici bildirimleri:** `firestore.rules` içinde `notifications` oluşturma izni yalnızca `super_admin` ve onaylı `admin` rollerindedir. Spark planda Cloud Functions bulunmadığından sakin tarafındaki `notifyRoleSafe(targetRole: 'admin')` çağrıları istemcide sessizce yutulur.
3. **Rezervasyon doluluk görünürlüğü:** Sakinler güvenlik gereği yalnızca kendi dairelerinin rezervasyonlarını okuyabilir. Bu nedenle form ekranında yöneticiye toplam doluluk, sakine ise yalnızca kendi dairesinin kayıtları gösterilir; tesis geneli doluluk kontrolü yönetici onayında yapılır.
4. **Anket `optionCounts`:** Yeni anketler `createPoll()` içinde tüm seçenekler `0` ile başlatılarak oluşturulur. Eski boş haritalı anket ihtimali nedeniyle `firestore.rules` şimdilik `optId in newCounts` kuralını korur.
5. **Başlık numarası tekrarları:** `P-2.16` (`audit_log_model.dart`, `notification_model.dart`) ve `P-11.5` (`facilities_management_screen.dart`, `notifications_settings_screen.dart`) kaynak dosya başlıklarında ortak kullanılmıştır; dosya işlevlerini etkilemez.
