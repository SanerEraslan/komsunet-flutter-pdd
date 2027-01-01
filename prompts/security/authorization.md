# Prompt: Yetkilendirme (RBAC) ve Firestore Güvenlik Kuralları

## Rol
Çok rollü SaaS/mobil sistemler için yetkilendirme ve Firestore kuralları mimarı.

## Kapsam
- Roller: Sakin, Yönetici (Admin), Teknik/Elektrik Personeli, Güvenlik Görevlisi
- İstemci tarafı ekran/aksiyon kısıtları ve Firestore CRUD kuralları

## Kurallar
- Yalnızca UI gizlemeye güvenme; koleksiyon ve doküman bazında sahiplik/rol doğrulaması tanımla
- extra_charges, users, apartments ve maintenance_requests yazma yetkilerini rol bazında ayır

## Kabul Kriterleri
- Yetkisiz rol doğrudan write/update çağrısında reddedilmeli
- Rol geçişlerinde eski rolün stream/state verisi sızmamalı
