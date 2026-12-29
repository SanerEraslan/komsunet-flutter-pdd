# KomsuNet Tüm Paneller Uçtan Uca Test Listesi (Commit: a9c51b5)

## 1. Ortak / Tüm Roller
- [ ] Kayıt, giriş, oturum sürekliliği ve çıkış akışlarını test et
- [ ] Rol bazlı yönlendirme ve yetkisiz ekran erişim engelini doğrula
- [ ] Duyuru listesi, sabitlenmiş/acil rozetleri ve `_showAnnouncementSheet` açılışını kontrol et
- [ ] Profil ekranında kullanıcı, blok/daire eşleşmesi ve bildirim/çıkış kontrollerini test et

## 2. Sakin Paneli
- [ ] Ana özette daire aidat/borç durumu ve son duyuruların görünümünü kontrol et
- [ ] Aidat ve ek gider (`extra_charges`) kalemlerini ve ödeme/dekont akışını doğrula
- [ ] Yeni arıza/talep oluşturma, fotoğraf ekleme ve durum takibini test et
- [ ] Topluluk modülleri (anket/etkinlik/ziyaretçi) ve profildeki araç plakalarını kontrol et

## 3. Yönetici (Admin) Paneli
- [ ] Genel metrikleri (onay bekleyen kullanıcı, açık arıza, finans, blok/daire) doğrula
- [ ] Kullanıcı onaylama/aktif-pasif yapma, blok/daire tanımlama ve sakin atamasını test et
- [ ] Yeni duyuru oluşturma, sabitleme (`isPinned`) ve acil kategori işaretlemesini kontrol et
- [ ] Arızaları personel veya güvenliğe atama ve öncelik (`high` vb.) belirleme akışını test et
- [ ] `ExtraChargesScreen` ek gider yönetimi ve tahsilat senkronunu doğrula

## 4. Elektrik / Teknik Personel Paneli
- [ ] 2 sütunlu `_buildGrid` içinde **Bana Atanan Arızalar** ve **Yüksek Öncelikli İşler** sayaçlarını kontrol et
- [ ] Özet kartlarından `MaintenanceListScreen` geçişini test et
- [ ] `_buildHighlightedAnnouncement` kartının görünümünü ve detay açılışını doğrula
- [ ] `MaintenanceStaffUpdateScreen` ile durum güncellemede aktif sayaçların düşmesini test et

## 5. Güvenlik Görevlisi Paneli
- [ ] Elektrikçi paneliyle hizalı `_buildGrid` sayaçlarını ve `MaintenanceListScreen` geçişini kontrol et
- [ ] Tam plaka ve kısmi plaka (`norm.contains(_lastPlateQuery)`) sorgulamasını test et
- [ ] Plaka temizle (`clear`) butonu ve boş girişte arama durumunun sıfırlanmasını doğrula
- [ ] Eşleşen blok/daire no ve aktif onaylı sakin telefon bilgilerinin listelenmesini kontrol et
- [ ] Ortak `_buildAssignedTasksSection` kartında görev listesi ve detay/güncelleme akışını test et
- [ ] Alttaki `_buildHighlightedAnnouncement` kartının hiza ve içerik uyumunu doğrula
