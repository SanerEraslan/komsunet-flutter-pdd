# KomşuNet PDD Dokümantasyonu

Bu klasör, **KomşuNet** Flutter + Firebase site/apartman yönetimi projesinin kod yapısına birebir karşılık gelen Prompt-Driven Development (PDD) dokümantasyonunu içerir.

- **Depo:** `SanerEraslan/komsunet-flutter-pdd` (`origin/main`)
- **Firebase Projesi:** `komsunet-c6765`
- **Geliştirme Ortamı:** Windows 11, Flutter `3.47.7`, Dart SDK `^3.13.5`
- **Kapsam:** `lib/` altında **64 Dart dosyası**, **19 model** (`firestore.rules` içinde **18 aktif koleksiyon kuralı** + `RoleModel`), **4 test dosyası** (toplam 28 test)

## Doküman Haritası

| Dosya | İçerik |
| :--- | :--- |
| `docs/architecture.md` | Katmanlı mimari, rol modeli, yarış korumalı dinleme, çapraz platform stratejisi ve bilinen sınırlar |
| `docs/firestore-schema.md` | `firestore.rules` içindeki 18 koleksiyon kuralı, `roles` modeli, güvenlik ve anket/rezervasyon notları |
| `docs/testing-and-release.md` | Otomatik testler, doğrulama/deploy komutları, APK durumu ve teslim kontrol listesi |
| `docs/modules/p01-p05-core-data-layer.md` | Altyapı (`P-1.x`), modeller (`P-2.x`), yardımcılar (`P-3.x`), servisler (`P-4.x`) ve repository katmanı (`P-5.x`) |
| `docs/modules/p06-p08-auth-shell-admin.md` | Auth/Başlangıç (`P-6.x`), ana kabuk/panel/profil/platform yönetimi (`P-7.x`) ve kullanıcı yönetimi (`P-8.x`) |
| `docs/modules/p09-finance.md` | Aidat, ödeme bildirimi/yeniden gönderim ve gelir-gider raporu (`P-9.x`) |
| `docs/modules/p10-maintenance.md` | Arıza listesi, talep formu ve canlı detay/atama (`P-10.x`) |
| `docs/modules/p11-community-notifications.md` | Duyuru, anket, rezervasyon, ortak alan yönetimi ve bildirim ayarları (`P-11.x`) |
| `docs/prompts/komsunet-master-prompt.md` | Korunan ana prompt kaynağı (bu güncellemede değiştirilmemiştir) |

## Son Doğrulanan Commit Geçmişi

- `8f4a3ee` — `user_approval_screen.txt` temizliği ve `docs/prompts/komsunet-master-prompt.md` eklenmesi (mevcut `app-release.apk` bu sürümdedir).
- `a4b57e4` — Rezervasyon rol filtreleri, anket `optionCounts` sıfırlama/rezerve anahtar engeli, `FinanceRepository` erken `_isLoading=false` düzeltmesi, 6 ekranda `communityRepository.loadAll` rol/daire geçişi ve `firestore.rules` saat kayması toleransı (`2m`) yayını.
- `b0c0ba5` — `reservations_screen.dart` doluluk ve kontenjan metinlerinin yönetici ve sakin için ayrılması.
- `e5b5a60` — `test/community_repository_test.dart` (harici paketsiz `_FakeFirestore` ile 11 birim testi).

## Önemli Kapsam Notu (`storage.rules`)

Belge/dosya yükleme özelliği kullanıcı kararıyla şimdilik **kullanım dışı** bırakılmıştır. `lib/services/storage_service.dart` servisi ve ekran bağlantıları ileride aktive edilebilmek üzere depoda mevcuttur; ancak **`storage.rules` dosyasında hiçbir değişiklik veya yayınlama yapılmamıştır.**
