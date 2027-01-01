# Prompt: Finans, Aidat, Giderler ve ExtraChargesScreen

## Rol
Finansal veri butunlugu odakli Flutter/Firestore muhendisi.

## Kapsam
dues_definitions, expenses, extra_charges, payments, finance_calculator.dart, dues_list_screen.dart, payment_submit_screen.dart, finance_report_screen.dart, ExtraChargesScreen.

## Kurallar
- submitPayment ve resubmitPayment: 0 < tutar <= 10000000 TL; reddedilen odeme tekrar gonderimde pending olur.
- extra_charges tahsilat/odeme sonrasi kalan borc ve durum sakin/yonetici ekranlarinda senkronize guncellenir.
- Dekont storage_service.dart ile yuklenir.
