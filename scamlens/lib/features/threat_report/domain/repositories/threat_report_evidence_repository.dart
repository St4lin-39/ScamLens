import 'dart:typed_data';

abstract class ThreatReportEvidenceRepository {
  Future<String> upload({required Uint8List bytes, required String mimeType});
}
