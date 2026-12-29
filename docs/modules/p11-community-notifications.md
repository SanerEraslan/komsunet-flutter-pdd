# Modül P-11: Topluluk, Rezervasyon ve Bildirimler

## Ekranlar

- `lib/screens/community/announcements_screen.dart` (`P-11.1`) — Kategori filtreli, rozetli ve sabitlenmiş duyuruları öne çıkaran duyuru ekranı. `loadAll` çağrısı `userId`, `roleId`, `apartmentId` geçirir (`a4b57e4`).
- `lib/screens/community/create_announcement_poll_screen.dart` (`P-11.2`) — Yalnızca yönetici için sekmeli yeni duyuru ve anket oluşturma ekranı. Yeni anketlerde `optionCounts` başlatması `CommunityRepository.createPoll()` içinde yapılır.
- `lib/screens/community/poll_vote_screen.dart` (`P-11.3`) — Kalıcı oy kontrollü (`poll_votes`), gerçek sayımlı ve sekmeli anket ekranı. Yenileme `loadAll` çağrısı rol/daire bilgisiyle yapılır.
- `lib/screens/community/reservations_screen.dart` (`P-11.4`) — Çalışma saati, geçmiş saat, kapasite, onay/red/iptal ve günlük özet ekranı.
  - `_reload()` `loadAll` çağrısını `userId`/`roleId`/`apartmentId` ile yapar.
  - `_createReservation()` `createReservation(reservation, isAdmin: isAdmin)` çağırır.
  - **Rol bazlı doluluk metinleri (`b0c0ba5`):** Yöneticide *"Seçili Saat Doluluğu"* ve *"Günün Doluluk Özeti"*; sakinde yalnızca kendi dairesinin kayıtları geldiği için *"Dairenizin Seçili Saat Durumu"* ve *"Dairenizin Gündeki Kayıtları"* başlıkları ile *"Tesisin toplam doluluğu yönetici onayında kontrol edilir"* açıklaması gösterilir.
- `lib/screens/community/facilities_management_screen.dart` (`P-11.5`) — Çift tıklama korumalı ve aktif rezervasyon uyarılı ortak alan yönetimi. Yenileme `loadAll` çağrısı rol/daire bilgisiyle yapılır.
- `lib/screens/settings/notifications_settings_screen.dart` (`P-11.5` — etiket tekrarı) — Filtreli, sıralı, hata ve çift tıklama korumalı bildirim listesi ve ayarlar ekranı.

## Bilinen Sınırlar

- Sakinlerin talep oluşturma/iptal sırasında çağırdığı `notifyRoleSafe(targetRole: 'admin')` Spark plan kural sınırı nedeniyle istemcide sessizce yutulur.
