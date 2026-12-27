// P-4.2 – Firebase Storage byte tabanlı dosya yükleme servisi (lazy, yol/uzantı ve imza doğrulamalı)
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

class StorageService {
  static const int maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB

  static const Set<String> _allowedReceiptExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'pdf',
  };

  static const Set<String> _allowedImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  };

  static const Set<String> _heicBrands = {
    'heic',
    'heix',
    'hevc',
    'hevx',
    'heim',
    'heis',
    'hevm',
    'hevs',
    'mif1',
    'msf1',
  };

  final FirebaseStorage? _storageOverride;

  StorageService({FirebaseStorage? storage}) : _storageOverride = storage;

  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  String _baseName(String fileName) {
    final trimmed = fileName.trim();
    final lastSlash = trimmed.lastIndexOf('/');
    final lastBackslash = trimmed.lastIndexOf(r'\');
    final separatorIndex =
        lastSlash > lastBackslash ? lastSlash : lastBackslash;
    if (separatorIndex == -1) return trimmed;
    if (separatorIndex == trimmed.length - 1) return '';
    return trimmed.substring(separatorIndex + 1).trim();
  }

  String? _extractExtension(String fileName) {
    final base = _baseName(fileName);
    final dotIndex = base.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == base.length - 1) {
      return null;
    }
    final ext = base.substring(dotIndex + 1).toLowerCase().trim();
    return ext.isEmpty ? null : ext;
  }

  String? _detectExtensionFromBytes(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    if (bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D) {
      return 'pdf';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    if (bytes.length >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      final brand = String.fromCharCodes(bytes, 8, 12).toLowerCase();
      if (_heicBrands.contains(brand)) {
        return 'heic';
      }
    }
    return null;
  }

  String _resolveExtension({
    required String fileName,
    required Uint8List bytes,
    required Set<String> allowedExtensions,
    required String unsupportedMessage,
  }) {
    final declaredExt = _extractExtension(fileName);
    final detectedExt = _detectExtensionFromBytes(bytes);

    if (declaredExt != null) {
      if (!allowedExtensions.contains(declaredExt)) {
        throw Exception(unsupportedMessage);
      }
      if (detectedExt != null) {
        final normalizedDeclared = declaredExt == 'jpeg' ? 'jpg' : declaredExt;
        if (normalizedDeclared != detectedExt) {
          if (!allowedExtensions.contains(detectedExt)) {
            throw Exception(unsupportedMessage);
          }
          return detectedExt;
        }
      }
      return declaredExt;
    }

    if (detectedExt != null && allowedExtensions.contains(detectedExt)) {
      return detectedExt;
    }

    throw Exception(unsupportedMessage);
  }

  String _contentTypeForExtension(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'pdf':
        return 'application/pdf';
      case 'jpg':
      case 'jpeg':
      default:
        return 'image/jpeg';
    }
  }

  void _validateBytes(Uint8List bytes, {required int maxBytes}) {
    if (bytes.isEmpty) {
      throw Exception('Seçilen dosya boş görünüyor.');
    }
    if (bytes.length > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).toStringAsFixed(0);
      throw Exception('Dosya boyutu en fazla $maxMb MB olabilir.');
    }
  }

  String _sanitizeSegment(String value, {required String fieldLabel}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw Exception('Geçersiz $fieldLabel bilgisi.');
    }
    final cleaned = trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (cleaned.replaceAll('_', '').isEmpty) {
      throw Exception('Geçersiz $fieldLabel bilgisi.');
    }
    return cleaned;
  }

  String _truncateSafe(String value, int maxLen) {
    if (maxLen <= 0 || value.isEmpty) return '';
    if (value.length <= maxLen) return value;
    var cut = maxLen;
    final lastUnit = value.codeUnitAt(cut - 1);
    if (lastUnit >= 0xD800 && lastUnit <= 0xDBFF) {
      cut -= 1;
    }
    return value.substring(0, cut);
  }

  SettableMetadata _buildMetadata(
    String contentType,
    String fileName, {
    String? uploadedBy,
  }) {
    final safeName =
        _baseName(fileName).replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    final metadata = <String, String>{};
    if (safeName.isNotEmpty) {
      metadata['originalFileName'] = _truncateSafe(safeName, 120);
    }
    final cleanOwner = uploadedBy?.trim() ?? '';
    if (cleanOwner.isNotEmpty) {
      metadata['uploadedBy'] = _sanitizeSegment(
        cleanOwner,
        fieldLabel: 'kullanıcı',
      );
    }
    return SettableMetadata(
      contentType: contentType,
      customMetadata: metadata.isNotEmpty ? metadata : null,
    );
  }

  Future<String> uploadPaymentReceipt({
    required String siteId,
    required String paymentId,
    required Uint8List bytes,
    required String fileName,
    String? uploadedBy,
  }) async {
    _validateBytes(bytes, maxBytes: maxFileSizeBytes);
    final ext = _resolveExtension(
      fileName: fileName,
      bytes: bytes,
      allowedExtensions: _allowedReceiptExtensions,
      unsupportedMessage:
          'Desteklenmeyen dosya türü. Lütfen JPG, PNG, WEBP, HEIC veya PDF seçiniz.',
    );

    final safeSiteId = _sanitizeSegment(siteId, fieldLabel: 'site');
    final safePaymentId = _sanitizeSegment(paymentId, fieldLabel: 'ödeme');
    final ref = _storage.ref('sites/$safeSiteId/receipts/$safePaymentId.$ext');
    final task = await ref.putData(
      bytes,
      _buildMetadata(
        _contentTypeForExtension(ext),
        fileName,
        uploadedBy: uploadedBy,
      ),
    );
    return task.ref.getDownloadURL();
  }

  Future<String> uploadMaintenanceImage({
    required String siteId,
    required String requestId,
    required Uint8List bytes,
    required String fileName,
    int? index,
    String? uploadedBy,
  }) async {
    _validateBytes(bytes, maxBytes: maxFileSizeBytes);
    if (index != null && index < 0) {
      throw Exception('Geçersiz görsel sırası.');
    }
    final ext = _resolveExtension(
      fileName: fileName,
      bytes: bytes,
      allowedExtensions: _allowedImageExtensions,
      unsupportedMessage:
          'Desteklenmeyen görsel türü. Lütfen JPG, PNG, WEBP veya HEIC seçiniz.',
    );

    final safeSiteId = _sanitizeSegment(siteId, fieldLabel: 'site');
    final safeRequestId =
        _sanitizeSegment(requestId, fieldLabel: 'arıza talebi');
    final suffix = index != null ? '_$index' : '';
    final ref = _storage
        .ref('sites/$safeSiteId/maintenance/$safeRequestId$suffix.$ext');
    final task = await ref.putData(
      bytes,
      _buildMetadata(
        _contentTypeForExtension(ext),
        fileName,
        uploadedBy: uploadedBy,
      ),
    );
    return task.ref.getDownloadURL();
  }

  /// Firestore yazımı başarısız olursa yeni yüklenen dosyayı sessizce temizler.
  Future<void> deleteByUrlSafe(String? url) async {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) return;
    try {
      await _storage.refFromURL(trimmed).delete();
    } on Object {
      // Asıl hata mesajını maskelememek için temizleme hatası yutulur.
    }
  }
}