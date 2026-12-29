# KomşuNet PDD Dokümantasyonu

Bu klasör, **KomşuNet** Flutter + Firebase site/apartman yönetimi projesinin kod yapısına birebir karşılık gelen Prompt-Driven Development (PDD) dokümantasyonunu içerir.

- **Depo:** `SanerEraslan/komsunet-flutter-pdd` (`origin/main`)
- **Firebase Projesi:** `komsunet-c6765`
- **Geliştirme Ortamı:** Windows 11, Flutter `3.47.7`, Dart SDK `^3.13.5`
- **Kapsam:** `lib/` altında **66 Dart dosyası**, **20 model** (`firestore.rules` içinde **19 aktif koleksiyon kuralı** + `RoleModel`), `lib/screens/` altında **23 ekran dosyası**, **5 test dosyası** (toplam **32 test**)

## Doküman Haritası

| Dosya | İçerik |
| :--- | :--- |
| `docs/architecture.md` | Katmanlı mimari, rol modeli, yarış korumalı dinleme, çapraz platform stratejisi ve bilinen sınırlar |
| `docs/firestore-schema.md` | `firestore.rules` içindeki 19 koleksiyon kuralı, `roles` modeli, tek aidat ve `extra_charges` kuralları |
| `docs/testing-and-release.md` | Otomatik testler (32 test), doğrulama/deploy komutları, APK durumu ve teslim kontrol listesi |
| `docs/modules/p01-p05-core-data-layer.md` | Altyapı (`P-1.x`), modeller (`P-2.x`), yardımcılar (`P-3.x`), servisler (`P-4.x`) ve repository katmanı (`P-5.x`) |
| `docs/modules/p06-p08-auth-shell-admin.md` | Auth/Başlangıç (`P-6.x`), ana kabuk/panel/profil/platform yönetimi (`P-7.x`) ve kullanıcı yönetimi (`P-8.x`) |
| `docs/modules/p09-finance.md` | Aylık tek aidat, `extra_charges` / arıza ödeme istemi, ödeme onayı ve gelir-gider raporu (`P-9.x`) |
| `docs/modules/p10-maintenance.md` | Arıza listesi, talep formu, canlı detay/atama ve arıza üzerinden ek ödeme istemi kısayolu (`P-10.x`) |
| `docs/modules/p11-community-notifications.md` | Duyuru, anket, rezervasyon, ortak alan yönetimi ve bildirim ayarları (`P-11.x`) |
| `docs/prompts/komsunet-master-prompt.md` | Korunan ana prompt kaynağı (değiştirilmemiştir) |

## Son Doğrulanan Commit Geçmişi

- `1395578` — Dashboard sakin paneline ayrı *Ek Ödeme / Arıza* kartı ve Finans Raporu'na *Aidat Geliri* / *Ek Ödeme / Arıza* kırılımı eklendi.
- `85f0b0d` — `ExtraChargesScreen` ekranı ve `dues_list_screen.dart`, `payment_submit_screen.dart`, `maintenance_detail_screen.dart` kısayol/rozet bağlantıları eklendi.
- `a994b89` — `extra_charges` veri modeli, `PaymentModel.chargeType`/`extraChargeId`, `FinanceCalculator` aidat/ek ödeme borcu ayrımı, `FinanceRepository` akışları, `firestore.rules` ve `test/extra_charge_test.dart` (+4 test).
- `f8ea22b` — `dues_definitions` için deterministik belge kimliği (`siteId_YYYY_MM`), eski kayıt kontrolü ve `firestore.rules` ay/yıl tekillik kuralı.
- `17fb846` — Yönetici rol güncellemesinde `requestedBlockId`, `requestedBlockName`, `requestedDoorNumber` alanlarına `firestore.rules` izni verildi (`resident -> staff/guard`).
- `6afe16f` — `docs/` ve `docs/modules/` PDD dokümanları eklendi.
- `e5b5a60` — `test/community_repository_test.dart` (harici paketsiz `_FakeFirestore` ile 11 birim testi).
- `8f4a3ee` — `user_approval_screen.txt` temizliği ve `docs/prompts/komsunet-master-prompt.md` eklenmesi.

## Önemli Kapsam Notu (`storage.rules`)

Belge/dosya yükleme özelliği kullanıcı kararıyla şimdilik **kullanım dışı** bırakılmıştır. `lib/services/storage_service.dart` servisi ve ekran bağlantıları ileride aktive edilebilmek üzere depoda mevcuttur; ancak **`storage.rules` dosyasında hiçbir değişiklik veya yayınlama yapılmamıştır.**
