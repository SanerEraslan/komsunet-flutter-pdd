# Firestore Şema ve Güvenlik Kuralları Özeti

`firestore.rules` dosyası **`komsunet-c6765`** projesinde canlıdır (`a4b57e4` commit'iyle yayınlandı). Kök kapsam satır 4'te (`match /databases/{database}/documents`) başlar, satır 726'daki `match /{document=**}` kuralıyla tanımlanmamış tüm yollar reddedilir.

## Koleksiyon Envanteri (18 Aktif Kural + 1 Model)

| Koleksiyon | `firestore.rules` Satırı | Model Dosyası | Temel Amaç ve Erişim Notu |
| :--- | :--- | :--- | :--- |
| `sites` | 282 | `site_model.dart` (`P-2.2`) | Site bilgileri, aktiflik, abonelik/kota ve özet sayaçlar |
| `blocks` | 301 | `block_model.dart` (`P-2.3`) | Siteye bağlı blok tanımları |
| `apartments` | 329 | `apartment_model.dart` (`P-2.4`) | Daire kayıtları (sakin kendi dairesini okur) |
| `users` | 354 | `user_model.dart` (`P-2.5`) | Kullanıcı profili, `roleId`, `siteId`, `apartmentId`, onay ve aktiflik |
| `admin_invites` | 407 | `admin_invite_model.dart` (`P-2.17`) | Tek kullanımlık kurulum / yönetici davet kodları (Yol B) |
| `audit_logs` | 426 | `audit_log_model.dart` (`P-2.16`) | Değiştirilemez platform denetim günlüğü |
| `platform_announcements` | 431 | `platform_announcement_model.dart` (`P-2.18`) | Site yöneticilerine gönderilen platform duyuruları |
| `dues_definitions` | 440 | `dues_definition_model.dart` (`P-2.6`) | Aidat dönem tanımları (`admin` ve `resident` erişimi) |
| `expenses` | 449 | `expense_model.dart` (`P-2.8`) | Site gider kayıtları (`admin` ve `resident` erişimi) |
| `payments` | 458 | `payment_model.dart` (`P-2.7`) | Aidat ödeme bildirimleri, yeniden gönderim ve onay akışı (sakin kendi dairesi) |
| `maintenance_requests` | 504 | `maintenance_request_model.dart` (`P-2.9`) | Arıza/bakım talepleri (rol, daire ve atanmış personel uyumlu) |
| `maintenance_logs` | 556 | `maintenance_log_model.dart` (`P-2.10`) | Arıza işlem/durum geçmişi |
| `announcements` | 569 | `announcement_model.dart` (`P-2.11`) | Site içi duyurular |
| `polls` | 577 | `poll_model.dart` (`P-2.12`) | Anketler, `optionCounts` ve `totalVotes` sayaçları |
| `poll_votes` | 587 | `poll_vote_model.dart` (`P-2.13`) | Kalıcı ve tekil oy kayıtları (`counted` takibiyle atomik sayım) |
| `facilities` | 618 | `facility_model.dart` (`P-2.14`) | Ortak alan tanımları (çalışma saatleri ve `maxCapacity`) |
| `reservations` | 626 | `reservation_model.dart` (`P-2.15`) | Ortak alan rezervasyonları (sakin yalnızca kendi dairesini okur) |
| `notifications` | 671 | `notification_model.dart` (`P-2.16`) | Kişisel ve rol bazlı canlı bildirimler |
| `roles` *(yalnız model)* | — | `role_model.dart` (`P-2.1`) | Doğrudan kural eşleşmesi yok (varsayılan deny); roller `users.roleId` üzerinden denetlenir |

## `a4b57e4` ile Uygulanan Kural İyileştirmeleri

- **Rezervasyon saat kayması toleransı:** `isValidFacilityReservation(data)` içinde `data.startTime >= request.time - duration.value(2, 'm')` kullanılarak cihaz/sunucu saati arasındaki kısa gecikmelerin yanlış `permission-denied` üretmesi önlendi.
- **Kapasite tip güvenliği:** Tesisin `maxCapacity` alanı `int` ve `> 0` olarak doğrulanır; talep edilen `guestCount` bu aralıkta olmalıdır.
- **Anket sayacı uyumluluğu:** `createPoll()` tüm seçenek anahtarlarını `0` ile başlatır ve rezerve anahtarları (`__proto__`, `constructor`, `prototype`) dışlar. Eski kayıtlarla uyum için `firestore.rules` içinde `optId in newCounts` yaklaşımı şimdilik korunur; tüm eski anketler doğrulandıktan sonra `optId in oldCounts` eklenebilir.

## `storage.rules` Durumu

Belge/dosya yükleme kullanılmadığı için `storage.rules` dosyasında düzenleme ve deploy yapılmamıştır.
