# Test, Doğrulama ve Teslim Rehberi

## Otomatik Testler (5 Dosya, 32 Test)

Son doğrulama (`1395578`): `flutter analyze` → `No issues found!`, `flutter test --concurrency=1` → `32/32` geçti.

- `test/finance_calculator_test.dart` — Finans hesaplama birim testleri.
- `test/login_screen_test.dart` — Giriş ekranı widget testleri.
- `test/validators_test.dart` — Form doğrulama testleri.
- `test/community_repository_test.dart` — `e5b5a60` ile eklenen 11 birim testi (harici paket gerektirmeyen bellek içi `_FakeFirestore`):
  - `loadAll` rol bazlı filtreleme (`admin`, `resident`, boş `apartmentId`, `staff`, rolsüz fail-closed)
  - Tek stream hatasında erken `_isLoading = false` olmama garantisi
  - `createPoll` `optionCounts` sıfırlama ve rezerve anahtar filtreleme
  - `votePoll` rezerve anahtar reddi ve atomik sayaç artışı
  - `createReservation` (`isAdmin: false` sorgusuz `pending`, `isAdmin: true` kapasite kontrolü, geçmiş saat ve kapasite üstü reddi)
  - `cancelReservation` `status` ve `updatedAt` güncellemesi
- `test/extra_charge_test.dart` — `a994b89` ile eklenen 4 birim testi:
  - Eski belgelerde `PaymentModel.chargeType` varsayılan `'dues'` geriye dönük uyumluluğu
  - `ExtraChargeModel` `toMap`/`fromMap`, `isSiteWide`/`targetsApartment` ve kategori etiketleme
  - Ek ödemelerin aylık aidat `remainingDebt()` ve `duesStatus()` hesabını düşürmeyip `totalIncome()` içine girmesi
  - Kısmi ödeme, bekleyen ödeme, iptal durumu ve `totalExtraDebt()` hesaplaması

## Doğrulama ve Deploy Komutları

```powershell
flutter analyze
flutter test --concurrency=1
firebase deploy --only firestore:rules
flutter build apk --release
```

*(Belge yükleme kullanım dışı olduğu için `firebase deploy --only storage` çalıştırılmamalıdır.)*

## Release APK ve Teslim Durumu

- Mevcut `build\app\outputs\flutter-apk\app-release.apk` (57,8 MB, 29.12.2026 13:49) **`8f4a3ee`** sürümündendir.
- `a4b57e4`–`1395578` arasındaki tüm düzeltme ve özelliklerin (rol geçişi, ayda tek aidat, `extra_charges`, Dashboard ve Finans Raporu güncellemeleri) kurulabilir APK'ya girmesi için `flutter build apk --release` yeniden çalıştırılmalıdır.
- Kalan teslim kontrolleri:
  1. Güncel release APK derlemesinin alınması ve boyut/tarih/SHA256 teyidi.
  2. İstenirse cihazda rol geçişi (`resident -> guard/staff`), aylık tek aidat reddi, ek ödeme bildirimi/onayı, rezervasyon ve anket oylama kontrolleri.
  3. GitHub deposundaki son commit ve 10 Aralık Excel kaydı/bağlantısının teyidi.
  4. (İsteğe bağlı) `upload-keystore.jks` yedeğinin alınması.
