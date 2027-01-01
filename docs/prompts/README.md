# KomsuNet Prompt Driven Development (PDP) İzlenebilirliği

| Faz / Modül | Doküman | Kapsam | Doğrulama |
| :--- | :--- | :--- | :--- |
| Master | `docs/prompts/komsunet-master-prompt.md` | Genel mimari, roller ve kurallar | `flutter analyze` |
| P01–P05 | `docs/modules/p01-p05-core-data-layer.md` | Modeller, scope, repository | `flutter test` |
| P06–P08 | `docs/modules/p06-p08-auth-shell-admin.md` | Auth, kabuk, admin/personel/güvenlik panelleri | `flutter test` |
| P09 | `docs/modules/p09-finance.md` | Aidat, ek gider (`extra_charges`) | `flutter test` |
| P10 | `docs/modules/p10-maintenance.md` | Arıza ve görev atama/güncelleme | `flutter test` |
| P11 | `docs/modules/p11-community-notifications.md` | Duyuru, topluluk, bildirim | `docs/test-checklist.md` |

## `flutter_pdp` (01–11) Karşılık Matrisi

| # | Referans PDP Başlığı | KomsuNet Karşılığı |
| :--- | :--- | :--- |
| 01 | Mimari ve kurulum | `docs/prompts/komsunet-master-prompt.md`, kabuk & rol yönlendirme |
| 02 | Veri modelleri | `docs/firestore-schema.md`, `p01-p05-core-data-layer.md` (19 koleksiyon) |
| 03 | Doğrulama kuralları | Form/repository doğrulamaları & `p01-p05-core-data-layer.md` |
| 04 | Not hesaplama motoru | Saf iş kuralları / finans & durum hesaplamaları (`p09-finance.md`) |
| 05 | Veri deposu ve durum | Rol bazlı repository'ler & `p01-p05-core-data-layer.md` |
| 06 | Öğrenci yönetimi | Sakin/kullanıcı yönetimi ve admin akışları (`p06-p08-auth-shell-admin.md`) |
| 07 | Ders yönetimi | Blok/daire/ekipman/tanım yönetimi (`p06-p08-auth-shell-admin.md`) |
| 08 | Ders kaydı (çift yönlü) | Sakin-daire & arıza-personel atama akışları (`p10-maintenance.md`) |
| 09 | Not ve devamsızlık girişi | `MaintenanceStaffUpdateScreen`, `ExtraChargesScreen` (`p09`, `p10`) |
| 10 | Panel ve istatistikler | 5 rol paneli (`_buildGrid`, kısmi plaka, `_buildHighlightedAnnouncement`) |
| 11 | Test ve kalite | `32/32` `flutter test`, temiz `flutter analyze`, `docs/test-checklist.md` |
