// P-12.1 – Validators sınıfı için birim (unit) testleri
import 'package:flutter_test/flutter_test.dart';
import 'package:komsunet/core/utils/validators.dart';

void main() {
  group('Validators.requiredText', () {
    test('boş veya sadece boşluk içeren değer hata döndürmeli', () {
      expect(Validators.requiredText('', 'Ad Soyad'), isNotNull);
      expect(Validators.requiredText('   ', 'Ad Soyad'), isNotNull);
      expect(Validators.requiredText(null, 'Ad Soyad'), isNotNull);
    });
    test('geçerli metin null döndürmeli', () {
      expect(Validators.requiredText('Ahmet Yılmaz', 'Ad Soyad'), isNull);
    });
  });

  group('Validators.email', () {
    test('geçersiz e-posta adresleri hata döndürmeli', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('hatali-mail'), isNotNull);
      expect(Validators.email('test@'), isNotNull);
    });
    test('geçerli e-posta adresi null döndürmeli', () {
      expect(Validators.email('sakin@komsunet.com'), isNull);
    });
  });

  group('Validators.password', () {
    test('6 karakterden kısa şifre hata döndürmeli', () {
      expect(Validators.password(''), isNotNull);
      expect(Validators.password('12345'), isNotNull);
    });
    test('6 ve üzeri karakter şifre null döndürmeli', () {
      expect(Validators.password('123456'), isNull);
    });
  });

  group('Validators.parseAmount ve Validators.amount', () {
    test('Türkçe virgüllü sayıları doğru ayrıştırmalı', () {
      expect(Validators.parseAmount('150,50'), 150.5);
      expect(Validators.parseAmount('1.250,75'), 1250.75);
    });
    test('geçersiz veya 0/negatif tutarlar hata döndürmeli', () {
      expect(Validators.amount('0'), isNotNull);
      expect(Validators.amount('-50,00'), isNotNull);
    });
    test('pozitif Türkçe virgüllü tutar geçerli olmalı', () {
      expect(Validators.amount('150,50'), isNull);
    });
  });

  group('Validators.licensePlate', () {
    test('geçerli Türk plakaları null döndürmeli', () {
      expect(Validators.licensePlate('34ABC123'), isNull);
      expect(Validators.licensePlate('06 A 1234'), isNull);
    });
    test('geçersiz plakalar hata döndürmeli', () {
      expect(Validators.licensePlate('99ABC123'), isNotNull);
    });
  });
}
