# Modül P-9: Finans, Aidat ve Ödeme Akışı

## Ekranlar

- `lib/screens/finance/dues_list_screen.dart` (`P-9.1`) — Aidat listesi, filtreli özet, tahsilat ilerlemesi, bağımsız dönemli aidat tanımlama ve bildirim.
- `lib/screens/finance/payment_submit_screen.dart` (`P-9.2`) — Ödeme bildirimi, reddedilen ödemeyi yeniden gönderme ve yönetici onay/red ekranı. Yenileme metodu yalnızca `!authRepo.isAdmin` olmayan (yönetici) durumda `financeRepository.loadAll(user.siteId)` çağırır.
- `lib/screens/finance/finance_report_screen.dart` (`P-9.3`) — Gelir/Gider/Net bakiye, kategori dağılımı, tarih seçicili gider ekleme ve filtreli rapor.

## Güvenlik ve Veri Akışı

- `dashboard_screen.dart` ve `home_shell.dart` sakinlerde `apartmentId` filtresi uygular; `staff` ve `guard` rollerinde finans dinleyicisi açılmaz (`clear()`).
- `payment_submit_screen.dart` içindeki `uploadPaymentReceipt` çağrısı dosya adını `${user.id}_${dues.id}_${timestamp}` biçiminde üretip `uploadedBy: user.id` geçirir; kamera seçeneği `_supportsCamera` ile korunur.
- **Not:** Belge yükleme şimdilik kullanım dışı olduğundan `storage.rules` üzerinde değişiklik yapılmamıştır.
