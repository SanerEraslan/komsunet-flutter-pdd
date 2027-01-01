# Prompt: Veri Katmani (19 Koleksiyon ve 20 Model)

## Rol
Flutter ve Cloud Firestore veri modelleme/repository mimari.

## Kapsam
- 19 Firestore koleksiyonu (extra_charges dahil) ve 20 Dart model sinifi
- Repository/state katmaninda fromMap/toMap, iliskisel anahtarlar ve stream senkronu

## Kurallar
- Eksik veya null alanlarda varsayilan deger ve tip guvenligi sagla
- Koleksiyon isimlerini ve referans ID alanlarini tek bir sabit/sozlesme noktasinda topla

## Kabul Kriterleri
- Model serilestirme/deserilestirme birim testleri hatasiz gecmeli
- Daire, kullanici ve extra_charges baglantilarinda yetim kayit olusmamali
