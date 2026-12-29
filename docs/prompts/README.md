# KomsuNet Prompt Driven Development (PDP) İzlenebilirliği

| Faz / Modül | Doküman | Kapsam | Doğrulama |
| :--- | :--- | :--- | :--- |
| Master | `docs/prompts/komsunet-master-prompt.md` | Genel mimari, roller ve kurallar | `flutter analyze` |
| P01–P05 | `docs/modules/p01-p05-core-data-layer.md` | Modeller, scope, repository | `flutter test` |
| P06–P08 | `docs/modules/p06-p08-auth-shell-admin.md` | Auth, kabuk, admin/personel/güvenlik panelleri | `flutter test` |
| P09 | `docs/modules/p09-finance.md` | Aidat, ek gider (`extra_charges`) | `flutter test` |
| P10 | `docs/modules/p10-maintenance.md` | Arıza ve görev atama/güncelleme | `flutter test` |
| P11 | `docs/modules/p11-community-notifications.md` | Duyuru, topluluk, bildirim | `docs/test-checklist.md` |
