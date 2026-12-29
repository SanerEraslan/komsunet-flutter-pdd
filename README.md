# KomşuNet

Flutter ve Firebase tabanlı, rol kontrollü çoklu site/apartman yönetimi uygulaması (**Prompt-Driven Development** projesi).

- **Depo:** `SanerEraslan/komsunet-flutter-pdd` (`origin/main`)
- **Firebase Projesi:** `komsunet-c6765`
- **Ortam:** Windows 11, Flutter `3.47.7`, Dart SDK `^3.13.5`
- **Kapsam:** `lib/` altında **66 Dart dosyası**, **20 model**, `lib/screens/` altında **23 ekran dosyası**, `firestore.rules` içinde **19 aktif koleksiyon kuralı** (`+RoleModel`), **5 test dosyası (32 birim/widget testi)**

## Öne Çıkan Özellikler

- **Rol ve Onay Yönetimi:** `admin`, `resident`, `staff`, `guard` rolleri; daire ataması ve `resident -> staff/guard` geçişlerinde güvenli `requested*` alan temizliği (`17fb846`).
- **Aylık Tek Aidat ve Ayrı Ek Ödeme Sistemi:**
  - `dues_definitions` için deterministik belge kimliği (`siteId_YYYY_MM`) ile ayda tek aidat kısıtı (`f8ea22b`).
  - Arıza, hasar, tadilat vb. talepler için ayrı `extra_charges` koleksiyonu, `ExtraChargesScreen`, ödeme/onay akışı ve Dashboard/Finans Raporu gelir-borç ayrımı (`a994b89`, `85f0b0d`, `1395578`).
- **Arıza, Topluluk ve Bildirimler:** Canlı arıza takibi, duyuru, atomik sayaçlı anket oylama, ortak alan rezervasyonları ve bildirim ayarları.

## Doğrulama ve Derleme

```powershell
flutter analyze
flutter test --concurrency=1
firebase deploy --only firestore:rules
flutter build apk --release
```

> **Not (`storage.rules`):** Belge/dosya yükleme özelliği şimdilik kullanım dışı bırakıldığı için `storage.rules` dosyasında değişiklik ve deploy yapılmamıştır.

## Dokümantasyon

Ayrıntılı mimari, Firestore şeması, modül rehberleri ve teslim kontrolleri için [`docs/README.md`](docs/README.md) dosyasına bakın.
