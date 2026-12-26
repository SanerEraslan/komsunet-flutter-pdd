// P-3.1 – Form alanları için UI'dan bağımsız doğrulama (validation) kuralları
class Validators {
  Validators._();

  static final RegExp _emailRegex = RegExp(
    r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,}$',
  );

  static final RegExp _phoneRegex = RegExp(
    r'^(?:\+90|0)?5\d{9}$',
  );

  static final RegExp _plateRegex = RegExp(
    r'^(0[1-9]|[1-7][0-9]|8[01])\s?[A-Z]{1,3}\s?\d{2,4}$',
  );

  static String? requiredText(String? value, String fieldName) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName boş bırakılamaz.';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'E-posta adresi boş bırakılamaz.';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Geçerli bir e-posta adresi giriniz.';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'Şifre boş bırakılamaz.';
    }
    if (value.length < 6) {
      return 'Şifre en az 6 karakter olmalıdır.';
    }
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Telefon numarası boş bırakılamaz.';
    }
    final cleaned = value.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (!_phoneRegex.hasMatch(cleaned)) {
      return 'Geçerli bir cep telefonu numarası giriniz (05xx...).';
    }
    return null;
  }

  static double? parseAmount(String? value) {
    if (value == null) return null;
    final trimmed = value.trim().replaceAll('₺', '').replaceAll(' ', '');
    if (trimmed.isEmpty) return null;

    String normalized = trimmed;
    if (normalized.contains(',') && normalized.contains('.')) {
      normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
    } else if (normalized.contains(',')) {
      normalized = normalized.replaceAll(',', '.');
    }

    return double.tryParse(normalized);
  }

  static String? amount(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Tutar boş bırakılamaz.';
    }
    final parsed = parseAmount(value);
    if (parsed == null) {
      return 'Geçerli bir sayısal tutar giriniz.';
    }
    if (parsed <= 0) {
      return 'Tutar 0\'dan büyük olmalıdır.';
    }
    return null;
  }

  static String? licensePlate(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Plaka boş bırakılamaz.';
    }
    final normalized = value.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    if (!_plateRegex.hasMatch(normalized)) {
      return 'Geçerli bir plaka giriniz (örn. 34 ABC 123).';
    }
    return null;
  }
}
