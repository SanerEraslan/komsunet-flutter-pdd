# Prompt: Kimlik Doğrulama ve Oturum Yönetimi

## Rol
Flutter ve Firebase Auth mimarisiyle çalışan kıdemli güvenlik/mobil mühendis.

## Kapsam
- Kayıt, giriş, oturum sürekliliği, çıkış ve rol bazlı yönlendirme
- Onaysız, pasif veya yetkisiz hesapların rol panellerine düşmesinin engellenmesi

## Kurallar
- Kimlik doğrulama ve kullanıcı durum kontrolü (approved/active) tamamlanmadan dashboard açma
- Hata mesajlarını kullanıcı dostu ve güvenli biçimde döndür

## Kabul Kriterleri
- Geçersiz/onaysız oturum auth veya bekleme ekranında kalmalı
- Oturum kapatma sonrası geri tuşuyla korumalı ekrana dönülmemeli
