// P-3.3 – Tarih, tarih+saat ve Türk Lirası para birimi formatlayıcıları
class DateFormatter {
  DateFormatter._();

  static String _twoDigits(int n) => n.toString().padLeft(2, '0');

  static String formatDate(DateTime date) {
    return '${_twoDigits(date.day)}.${_twoDigits(date.month)}.${date.year}';
  }

  static String formatDateTime(DateTime date) {
    return '${formatDate(date)} ${_twoDigits(date.hour)}:${_twoDigits(date.minute)}';
  }

  static String formatCurrency(double amount) {
    final isNegative = amount < 0;
    final parts = amount.abs().toStringAsFixed(2).split('.');
    final integerPart = parts[0];
    final decimalPart = parts[1];

    final buffer = StringBuffer();
    for (int i = 0; i < integerPart.length; i++) {
      final positionFromRight = integerPart.length - i;
      if (i > 0 && positionFromRight % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(integerPart[i]);
    }

    return '${isNegative ? '-' : ''}${buffer.toString()},$decimalPart ₺';
  }
}
