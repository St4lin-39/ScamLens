import 'dart:typed_data';

import '../repositories/threat_report_evidence_repository.dart';

class UploadThreatReportEvidenceUseCase {
  static const maxSizeBytes = 5 * 1024 * 1024;
  static const _signatures = {
    'image/jpeg': [0xff, 0xd8, 0xff],
    'image/png': [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
  };
  final ThreatReportEvidenceRepository repository;

  const UploadThreatReportEvidenceUseCase({required this.repository});

  static String? detectMimeType(Uint8List bytes) {
    for (final entry in _signatures.entries) {
      if (_matchesSignature(bytes, entry.value)) return entry.key;
    }
    return null;
  }

  Future<String> call({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (bytes.isEmpty || bytes.length > maxSizeBytes) {
      throw ArgumentError('Image must contain 1 to 5242880 bytes', 'bytes');
    }

    final signature = _signatures[mimeType];
    if (signature == null) {
      throw ArgumentError('Only JPEG and PNG are supported', 'mimeType');
    }
    if (!_matchesSignature(bytes, signature)) {
      throw ArgumentError(
        'Image signature does not match its MIME type',
        'bytes',
      );
    }
    return repository.upload(bytes: bytes, mimeType: mimeType);
  }

  static bool _matchesSignature(Uint8List bytes, List<int> signature) {
    if (bytes.length < signature.length) return false;
    for (var index = 0; index < signature.length; index++) {
      if (bytes[index] != signature[index]) return false;
    }
    return true;
  }
}
