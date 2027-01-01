# Prompt: Veri Katmani (19 Koleksiyon, 20 Model)

## Rol
Flutter ve Cloud Firestore veri modelleme/repository mimari.

## 19 Koleksiyon
sites, blocks, apartments, users, admin_invites, audit_logs, platform_announcements, dues_definitions, expenses, extra_charges, payments, maintenance_requests, maintenance_logs, announcements, polls, poll_votes, facilities, reservations, notifications.

## Kurallar
- 20 model dosyasi (role_model.dart dahil), fromMap/toMap, null-safe varsayilanlar.
- extra_charges iliskisel butunlugu (siteId, apartmentId/userId, tutar, vade, durum).
- Eksik/bozuk dokumanda guvenli fallback; stream sizintisi yok.
