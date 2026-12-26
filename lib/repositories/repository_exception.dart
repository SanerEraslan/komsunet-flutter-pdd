// P-5.0 – Repository katmanı özel hata sınıfı
class RepositoryException implements Exception {
  final String message;
  const RepositoryException(this.message);

  @override
  String toString() => message;
}
