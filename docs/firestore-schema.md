# Firestore Şema ve Güvenlik Kuralları Özeti

`firestore.rules` dosyası **`komsunet-c6765`** projesinde canlıdır (`17fb846`, `f8ea22b` ve `a994b89` commit'leriyle güncellenip yayınlandı). Kök kapsam satır 4'te (`match /databases/{database}/documents`) başlar, satır 792'daki `match /{document=**}` kuralıyla tanımlanmamış tüm yollar reddedilir.

## Koleksiyon Envanteri (19 Aktif Kural + 1 Model)

| Koleksiyon | `firestore.rules` Satırı | Model Dosyası | Temel Amaç ve Erişim Notu |
| :--- | :--- | :--- | :--- |
| `sites` | 282 | `site_model.dart` (`P-2.2`) | Site bilgileri, aktiflik, abonelik/kota ve özet sayaçlar |
| `blocks` | 301 | `block_model.dart` (`P-2.3`) | Siteye bağlı blok tanımları |
| `apartments` | 329 | `apartment_model.dart` (`P-2.4`) | Daire kayıtları (sakin kendi dairesini okur) |
| `users` | 354 | `user_model.dart` (`P-2.5`) | Kullanıcı profili, `roleId`, `siteId`, `apartmentId`, `requested*` temizliği ve onay/aktiflik |
| `admin_invites` | 407 | `admin_invite_model.dart` (`P-2.17`) | Tek kullanımlık kurulum / yönetici davet kodları (Yol B) |
| `audit_logs` | 426 | `audit_log_model.dart` (`P-2.16`) | Değiştirilemez platform denetim günlüğü |
| `platform_announcements` | 431 | `platform_announcement_model.dart` (`P-2.18`) | Site yöneticilerine gönderilen platform duyuruları |
| `dues_definitions` | 440 | `dues_definition_model.dart` (`P-2.6`) | Aylık tek aidat tanımları (`siteId_YYYY_MM` deterministik kimlik, `admin` ve `resident` erişimi) |
| `expenses` | 464 | `expense_model.dart` (`P-2.8`) | Site gider kayıtları (`admin` ve `resident` erişimi) |
| `extra_charges` | 473 | `extra_charge_model.dart` | Aidat dışı ek ödeme / arıza istemleri (`all` veya tek daire; sakin yalnızca kendisine/tüm siteye açık kayıtları okur) |
| `payments` | 506 | `payment_model.dart` (`P-2.7`) | Aidat ve ek ödeme bildirimleri (`chargeType: 'dues' | 'extra'`, `extraChargeId`; sakin kendi dairesi) |
| `maintenance_requests` | 570 | `maintenance_request_model.dart` (`P-2.9`) | Arıza/bakım talepleri (rol, daire ve atanmış personel uyumlu) |
| `maintenance_logs` | 622 | `maintenance_log_model.dart` (`P-2.10`) | Arıza işlem/durum geçmişi |
| `announcements` | 635 | `announcement_model.dart` (`P-2.11`) | Site içi duyurular |
| `polls` | 643 | `poll_model.dart` (`P-2.12`) | Anketler, `optionCounts` ve `totalVotes` sayaçları |
| `poll_votes` | 653 | `poll_vote_model.dart` (`P-2.13`) | Kalıcı ve tekil oy kayıtları (`counted` takibiyle atomik sayım) |
| `facilities` | 684 | `facility_model.dart` (`P-2.14`) | Ortak alan tanımları (çalışma saatleri ve `maxCapacity`) |
| `reservations` | 692 | `reservation_model.dart` (`P-2.15`) | Ortak alan rezervasyonları (sakin yalnızca kendi dairesini okur) |
| `notifications` | 737 | `notification_model.dart` (`P-2.16`) | Kişisel ve rol bazlı canlı bildirimler |
| `roles` *(yalnız model)* | — | `role_model.dart` (`P-2.1`) | Doğrudan kural eşleşmesi yok (varsayılan deny); roller `users.roleId` üzerinden denetlenir |

## Son Kural Güncellemeleri

- **`17fb846` (`users`):** Yönetici rol değişiminde (`resident -> staff/guard`) `assignRole()` çağrısının temizlediği `requestedBlockId`, `requestedBlockName` ve `requestedDoorNumber` alanları `affectedKeys().hasOnly(...)` listesine eklendi.
- **`f8ea22b` (`dues_definitions`):** `create` kuralı `periodMonth` (`1..12`), `periodYear` (`2000..2100`) ve `docId == siteId_YYYY_MM` şartlarını doğrular; `update` kuralında dönem alanları değiştirilemez.
- **`a994b89` (`extra_charges` ve `payments`):**
  - `extra_charges`: `category in ['repair', 'damage', 'renovation', 'other']`, `status == 'open'`, tutar `> 0` ve `<= 10000000`, `targetApartmentId` zorunlu; sakin yalnızca `'all'` veya kendi `apartmentId` değerine sahip kayıtları okuyabilir.
  - `payments`: `chargeType == 'dues'` için `dues_definitions` doğrulaması, `chargeType == 'extra'` için `duesId == ''`, açık `extra_charges` varlığı, aynı `siteId` ve hedef daire doğrulaması uygulanır; yönetici `update` sırasında `chargeType` ve `extraChargeId` sabittir.
- **`a4b57e4` (`reservations` ve `polls`):** Rezervasyonlarda `2m` saat kayması toleransı, `maxCapacity` tip kontrolü ve anketlerde rezerve anahtar dışlama kuralları korunmaktadır.

## `storage.rules` Durumu

Belge/dosya yükleme kullanılmadığı için `storage.rules` dosyasında düzenleme ve deploy yapılmamıştır.
