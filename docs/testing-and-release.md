# Test, Doğrulama ve Teslim Rehberi

## Otomatik Testler (4 Dosya, 28 Test)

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

## Doğrulama ve Deploy Komutları

```powershell
flutter analyze
flutter test
firebase deploy --only firestore:rules
```

*(Belge yükleme kullanım dışı olduğu için `firebase deploy --only storage` çalıştırılmamalıdır.)*

## Release APK ve Teslim Durumu

- Mevcut `build\app\outputs\flutter-apk\app-release.apk` (57.8 MB, 29.12.2026) **`8f4a3ee`** sürümündendir.
- `a4b57e4`, `b0c0ba5` ve `e5b5a60` commit'lerinin kurulabilir APK'ya girmesi için teslim öncesi `flutter build apk --release` yeniden alınmalıdır.
- Kalan teslim kontrolleri:
  1. İstenirse cihaz/emülatörde normal sakin hesabıyla kritik akışların manuel teyidi.
  2. GitHub deposundaki son commit ve teslim formu/Excel bağlantısının teyidi.
  3. (İsteğe bağlı) `upload-keystore.jks` yedeğinin alınması.
