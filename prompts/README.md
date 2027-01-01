# KomsuNet PDD Ana Dizini

Flutter (Material 3, Null Safety) + Firebase Spark (komsunet-c6765) icin sifirdan uretime hazir PDD prompt seti.

## Kapsam
- 19 koleksiyon (extra_charges dahil), 20 model (role_model.dart dahil), 5 repository, storage_service.dart, finance_calculator.dart
- 24 ekran/kabuk modulu (ExtraChargesScreen, MaintenanceStaffUpdateScreen, 5 rol paneli, _buildGrid, _showAnnouncementSheet, _buildHighlightedAnnouncement)
- Spark plan: Cloud Functions zorunlu degil; runTransaction + firestore.rules (getAfter)

## Uretim Sirasi
1. security/authentication.md -> security/authorization.md
2. rules/validation_and_business_rules.md
3. modules/data_layer_19_collections.md
4. modules/admin_and_residents.md, modules/finance_and_extra_charges.md, modules/maintenance_and_staff.md, modules/community_and_notifications.md
5. screens/auth_profile_and_forms.md, screens/shell_and_role_dashboards.md, screens/guard_plate_lookup.md
6. rules/quality_gate_and_release.md
