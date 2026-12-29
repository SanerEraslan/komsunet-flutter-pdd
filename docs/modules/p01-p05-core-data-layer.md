# Modül P-1 – P-5: Altyapı, Modeller, Yardımcılar, Servisler ve Repository Katmanı

## P-1: Tema, Sağlayıcı ve Ortak Widget'lar

- `lib/core/theme/app_theme.dart` (`P-1.1`) — Material 3 Light ve Dark tema tanımlamaları (`ElevatedButton`/`FilledButton`: `Size(0, 48)`, `OutlinedButton`: `Size(0, 44)`).
- `lib/providers/app_scope.dart` (`P-1.2`) — `InheritedNotifier` tabanlı `AppScope`, güvenli yaşam döngüsü ve merkezi oturum temizliği.
- `lib/main.dart` (`P-1.3`) — Uygulama giriş noktası, Firebase başlatma ve `AppScope` sarmalayıcısı.
- `lib/widgets/empty_state.dart` (`P-1.4`) — Boş veri durumu ortak bileşeni.
- `lib/widgets/loading_view.dart` (`P-1.5`) — Yüklenme göstergesi ortak bileşeni.
- `lib/widgets/error_view.dart` (`P-1.6`) — Hata görünümü ve yeniden deneme butonu.
- `lib/widgets/confirm_dialog.dart` (`P-1.7`) — `showConfirmDialog` ve `showMessage` (SnackBar) yardımcıları.
- `lib/widgets/status_chip.dart` (`P-1.8`) — Durum metni ve rengine göre rozet bileşeni.
- `lib/widgets/stat_card.dart` (`P-1.9`) — Dashboard istatistik kartı bileşeni.
- `lib/widgets/attachment_preview.dart` (`Faz 2`) — Görsel/PDF önizleme, tam ekran yakınlaştırma ve harici açma bileşenleri.

## P-2: Veri Modelleri (19 Dosya)

`role_model.dart` (`P-2.1`), `site_model.dart` (`P-2.2`), `block_model.dart` (`P-2.3`), `apartment_model.dart` (`P-2.4`), `user_model.dart` (`P-2.5`), `dues_definition_model.dart` (`P-2.6`), `payment_model.dart` (`P-2.7`), `expense_model.dart` (`P-2.8`), `maintenance_request_model.dart` (`P-2.9`), `maintenance_log_model.dart` (`P-2.10`), `announcement_model.dart` (`P-2.11`), `poll_model.dart` (`P-2.12`), `poll_vote_model.dart` (`P-2.13`), `facility_model.dart` (`P-2.14`), `reservation_model.dart` (`P-2.15`), `audit_log_model.dart` (`P-2.16`), `notification_model.dart` (`P-2.16` — etiket tekrarı), `admin_invite_model.dart` (`P-2.17`), `platform_announcement_model.dart` (`P-2.18`).

*Not:* `PollModel.optionCounts` varsayılan olarak boş harita (`const {}`) döner; oluşturma sırasında sıfırlama sorumluluğu `CommunityRepository.createPoll()` metodundadır.

## P-3: Yardımcı Sınıflar

- `lib/core/utils/validators.dart` (`P-3.1`) — UI'dan bağımsız form doğrulama kuralları.
- `lib/core/utils/finance_calculator.dart` (`P-3.2`) — Gelir, gider, net bakiye ve aidat bazlı ödeme/yeniden bildirim hesapları.
- `lib/core/utils/date_formatter.dart` (`P-3.3`) — Tarih, tarih+saat ve Türk Lirası formatlayıcıları.

## P-4: Servis Katmanı

- `lib/services/auth_service.dart` (`P-4.1`) — `FirebaseAuth` sarmalayıcısı (lazy instance ve yetim hesap temizlik desteği).
- `lib/services/storage_service.dart` (`P-4.2`) — Byte tabanlı dosya yükleme servisi (10 MB sınır, `.toLowerCase()` uzantı normalizasyonu, magic-byte imza doğrulaması, `_truncateSafe` metadata kısaltması ve `_storageOverride` test enjeksiyonu). **Not:** Belge yükleme şimdilik kullanım dışı olduğundan `storage.rules` değiştirilmemiştir.

## P-5: Repository Katmanı

- `lib/repositories/repository_exception.dart` (`P-5.0`) — Repository katmanı özel hata sınıfı.
- `lib/repositories/auth_repository.dart` (`P-5.1`) — Oturum, kayıt, kurulum koduyla yönetici kaydı (Yol B) ve site aktiflik kontrolü.
- `lib/repositories/admin_repository.dart` (`P-5.2`) — Oturum temizliği, yarış koruması, site/blok/daire ve `super_admin` platform yönetimi.
- `lib/repositories/finance_repository.dart` (`P-5.3`) — Canlı finans akışı (`dues_definitions`, `payments`, `expenses` ve bileşik index gerektirmeyen iki eşitlik sorgulu `extra_charges`), daire filtresi, deterministik aylık tek aidat (`siteId_YYYY_MM`, `f8ea22b`), `createExtraCharge`/`cancelExtraCharge`/`submitExtraChargePayment` (`a994b89`) ve yeniden ödeme bildirimi. `handleError` içinde yönetici 4 / sakin 5 akış tamamlanmadan `_isLoading = false` yapılmaz.
- `lib/repositories/maintenance_repository.dart` (`P-5.4`) — Canlı arıza talepleri ve `staff` sorgu uyumu.
- `lib/repositories/community_repository.dart` (`P-5.5`) — Duyuru, anket, oy, tesis ve rezervasyon akışı:
  - `loadAll(siteId, {userId, roleId, apartmentId})`: `admin` tüm site rezervasyonlarını, `resident` yalnızca `apartmentId` eşleşenleri dinler; eksik rol veya `apartmentId` durumunda fail-closed boş bırakır.
  - `createPoll`: Seçenek anahtarlarını `0` ile başlatır; `__proto__`, `constructor`, `prototype` ve boş anahtarları atlar.
  - `votePoll`: Rezerve anahtarları `RepositoryException` ile reddeder; oyu ve sayacı transaction ile atomik günceller.
  - `createReservation(model, {bool isAdmin = false})`: Geçmiş saat, pasif tesis ve kapasite sınırlarını doğrular; yalnızca `isAdmin == true` iken çakışan onaylı kayıt kapasitesini sorgular.
  - `cancelReservation`: `status: 'cancelled'` ile birlikte `updatedAt: FieldValue.serverTimestamp()` yazar.
- `lib/repositories/notification_repository.dart` (`P-5.6`) — Canlı bildirim dinleme ve güvenli bildirim yardımcıları (`notifyUserSafe`, `notifyRoleSafe`).
