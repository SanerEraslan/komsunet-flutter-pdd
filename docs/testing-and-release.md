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

- Güncel `build\app\outputs\flutter-apk\app-release.apk` (57,8 MB, 29.12.2026 16:35) **`9ce49e8`** sürümünden derlendi (personel arıza not/durum düzeltmesi dahil; `notifications` kuralı bu commit ile yayınlandı).
- **SHA256:** `AD2A35FA4E5C9CBEA9459D1BE97C81716A917A832D078A7574E66D625B7AD09E`
- Kalan teslim kontrolleri:
  1. Cihazda rol geçişi (`resident -> guard/staff`), personel arıza not/durum güncellemesi ve bildirim düşmesi, aylık tek aidat reddi, ek ödeme bildirimi/onayı, rezervasyon ve anket oylama kontrolleri.
  2. GitHub deposundaki son commit ve 10 Aralık Excel kaydı/bağlantısının teyidi.
  3. (İsteğe bağlı) `upload-keystore.jks` yedeğinin alınması.
