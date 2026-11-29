import 'dart:typed_data';

import '../entities/threat_report.dart';
import '../threat_report_exceptions.dart';
import 'submit_threat_report_usecase.dart';
import 'upload_threat_report_evidence_usecase.dart';

enum ThreatReportPreparationFailure implements Exception {
  invalidReport,
  invalidEvidence,
  uploadFailed,
}

class SendThreatReportUseCase {
  final SubmitThreatReportUseCase submit;
  final UploadThreatReportEvidenceUseCase upload;

  const SendThreatReportUseCase({required this.submit, required this.upload});

  /// Returns null when cancellation is requested after uploading and before
  /// submitting the report.
  Future<ThreatReport?> call({
    required String reportUrl,
    String? textMessage,
    Uint8List? evidenceBytes,
    String? evidenceMimeType,
    bool Function()? isCancelled,
  }) async {
    final PreparedThreatReport report;
    try {
      report = submit.prepare(reportUrl: reportUrl, textMessage: textMessage);
    } on ThreatReportSessionRequiredException {
      rethrow;
    } catch (_) {
      throw ThreatReportPreparationFailure.invalidReport;
    }

    String? evidence;
    if (evidenceBytes != null) {
      try {
        evidence = await upload(
          bytes: evidenceBytes,
          mimeType: evidenceMimeType ?? '',
        );
      } on ThreatReportSessionRequiredException {
        rethrow;
      } on ArgumentError {
        throw ThreatReportPreparationFailure.invalidEvidence;
      } catch (_) {
        throw ThreatReportPreparationFailure.uploadFailed;
      }
      if (isCancelled?.call() ?? false) return null;
    }

    return submit.submitPrepared(report, evidence: evidence);
  }
}
