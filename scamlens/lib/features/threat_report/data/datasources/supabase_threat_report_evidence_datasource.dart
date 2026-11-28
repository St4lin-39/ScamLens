import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/threat_report_exceptions.dart';

class SupabaseThreatReportEvidenceDatasource {
  static const _bucket = 'threat-report-evidence';
  final SupabaseClient client;

  const SupabaseThreatReportEvidenceDatasource({required this.client});

  Future<String> upload({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final user = client.auth.currentSession?.user;
    if (user == null || user.isAnonymous) {
      throw const ThreatReportSessionRequiredException();
    }

    final extension = switch (mimeType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      _ => throw ArgumentError('Only JPEG and PNG are supported', 'mimeType'),
    };
    final path = '${user.id.toLowerCase()}/${_newFileId()}.$extension';
    await client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    return path;
  }

  String _newFileId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    // Set the UUID v4 version and RFC variant bits.
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
