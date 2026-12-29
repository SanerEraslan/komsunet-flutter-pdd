# Modül P-9: Finans, Aidat, Ek Ödemeler ve Rapor

## Ekranlar

- `lib/screens/finance/dues_list_screen.dart` (`P-9.1`) — Aidat listesi, filtreli özet, tahsilat ilerlemesi, bağımsız dönemli aidat tanımlama (ayda tek aidat kısıtı), üst menüde *Ek Ödemeler / Arıza İstemleri* kısayolu ve sakin özetinde aidattan ayrı ek ödeme borcu satırı (`85f0b0d`).
- `lib/screens/finance/extra_charges_screen.dart` — Arıza, hasar, tadilat ve diğer ek ödeme istemlerinin yönetimi (`repair`, `damage`, `renovation`, `other`); hedef seçimi (*Tüm Daireler* veya tek daire), isteğe bağlı arıza kaydı bağlantısı, yönetici iptal aksiyonu ve sakin ödeme/yeniden bildirim diyalogu (`85f0b0d`).
- `lib/screens/finance/payment_submit_screen.dart` (`P-9.2`) — Aidat ödeme bildirimi, reddedilen ödemeyi yeniden gönderme ve yönetici onay/red ekranı. Yönetici listesinde `chargeType == 'extra'` ödemeleri *Ek Ödeme / Arıza* rozeti ve ilgili istem başlığıyla gösterilir (`85f0b0d`). Yenileme metodu yalnızca yönetici durumda `financeRepository.loadAll(user.siteId)` çağırır.
- `lib/screens/finance/finance_report_screen.dart` (`P-9.3`) — Gelir/Gider/Net bakiye, kategori dağılımı, tarih seçicili gider ekleme, filtreli rapor ve onaylı gelirin *Aidat Geliri* / *Ek Ödeme / Arıza* kırılım çubukları (`1395578`).

## İş Kuralları ve Hesaplama Ayrımı

- **Aylık tek aidat (`f8ea22b`):** `FinanceRepository.createDuesDefinition()` yeni aidatları `${siteId}_${periodYear}_${MM}` deterministik belge kimliğiyle transaction içinde oluşturur ve eski rastgele ID'li aynı ay/yıl kayıtlarını da sorgulayarak reddeder; `firestore.rules` aynı ay/yılı sunucu tarafında da engeller.
- **Aidat / Ek Ödeme ayrımı (`a994b89`, `1395578`):** `PaymentModel` geriye dönük uyumlu `chargeType` (varsayılan `'dues'`) ve `extraChargeId` alanlarını taşır. Ek ödemeler `FinanceCalculator.remainingDebt()` ve aylık aidat durumunu düşürmez; site toplam gelirine (`totalIncome`) dahil edilir ve `duesIncome` / `extraChargeIncome` ile ayrı raporlanır.
- **Dashboard yansıması (`1395578`):** `dashboard_screen.dart` sakin panelinde *Güncel Aidat Borcu* ile birlikte `ExtraChargesScreen` ekranına giden ayrı *Ek Ödeme / Arıza* kartı gösterir.

## Güvenlik ve Veri Akışı

- `dashboard_screen.dart`, `home_shell.dart` ve `extra_charges_screen.dart` sakinlerde `apartmentId` filtresi uygular; `staff` ve `guard` rollerinde finans dinleyicisi açılmaz (`clear()`).
- `payment_submit_screen.dart` içindeki `uploadPaymentReceipt` çağrısı dosya adını `${user.id}_${dues.id}_${timestamp}` biçiminde üretip `uploadedBy: user.id` geçirir; kamera seçeneği `_supportsCamera` ile korunur.
- **Not:** Belge yükleme şimdilik kullanım dışı olduğundan `storage.rules` üzerinde değişiklik yapılmamıştır.
