# Modül P-10: Arıza ve Bakım Yönetimi

## Ekranlar

- `lib/screens/maintenance/maintenance_list_screen.dart` (`P-10.1`) — Sayaçlı filtreler, öncelik/daire özeti, sıralama ve hata korumalı arıza listesi.
- `lib/screens/maintenance/maintenance_form_screen.dart` (`P-10.2`) — Çoklu fotoğraf seçicili, önizlemeli ve yönetici daire seçimli yeni arıza talebi formu. Kamera desteği `_supportsCamera` ile korunur; görsel yükleme anahtarı `${user.id}_${timestamp}` + `index: i + 1` olarak üretilir.
- `lib/screens/maintenance/maintenance_detail_screen.dart` (`P-10.3`) — Canlı senkronize arıza detayı, rol bazlı durum kuralları, personel atama/durum güncelleme diyalogları, işlem geçmişi (`maintenance_logs`) ve yönetici için arıza/daire bilgisi önceden doldurulmuş *Ödeme İste (Arıza / Ek Bedel)* kısayolu (`85f0b0d`).

## Güvenlik Notu

- `dashboard_screen.dart` ve `home_shell.dart` üzerinde `maintenanceRepository.loadRequests` sakinlerde `apartmentId`, teknik personelde `assignedTo` filtresiyle çalıştırılır.
- Belge/görsel yükleme kuralları (`storage.rules`) kullanıcı kararı gereği şimdilik değiştirilmemiştir.
