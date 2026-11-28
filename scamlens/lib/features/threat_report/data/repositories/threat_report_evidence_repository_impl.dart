import 'dart:typed_data';

import '../../domain/repositories/threat_report_evidence_repository.dart';
import '../datasources/supabase_threat_report_evidence_datasource.dart';

class ThreatReportEvidenceRepositoryImpl
    implements ThreatReportEvidenceRepository {
  final SupabaseThreatReportEvidenceDatasource datasource;

  const ThreatReportEvidenceRepositoryImpl(this.datasource);

  @override
  Future<String> upload({required Uint8List bytes, required String mimeType}) =>
      datasource.upload(bytes: bytes, mimeType: mimeType);
}
