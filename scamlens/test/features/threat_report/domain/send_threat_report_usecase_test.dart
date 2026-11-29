import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_evidence_repository.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_repository.dart';
import 'package:scamlens/features/threat_report/domain/threat_report_exceptions.dart';
import 'package:scamlens/features/threat_report/domain/usecases/send_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';

const _url = 'HTTPS://Example.com:443/Case/?Token=AbC&utm_source=sms#top';
final _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff]);

void main() {
  late _Repositories repositories;
  late SendThreatReportUseCase send;

  setUp(() {
    repositories = _Repositories();
    send = SendThreatReportUseCase(
      submit: SubmitThreatReportUseCase(repository: repositories),
      upload: UploadThreatReportEvidenceUseCase(repository: repositories),
    );
  });

  Future<ThreatReport?> sendWithEvidence() => send(
    reportUrl: _url,
    evidenceBytes: _jpeg,
    evidenceMimeType: 'image/jpeg',
  );

  test('submits the canonical URL and message without uploading', () async {
    final report = await send(reportUrl: _url, textMessage: 'Message');
    expect(report!.reportUrl, 'https://example.com/Case?Token=AbC');
    expect(report.textMessage, 'Message');
    expect(report.evidence, isNull);
    expect(repositories.operations, ['submit']);
  });

  test('uploads once before submitting with the evidence reference', () async {
    final report = await sendWithEvidence();
    expect(report!.evidence, 'owner/image.jpg');
    expect(repositories.operations, ['upload', 'submit']);
  });

  test('validates the report before attempting to upload evidence', () async {
    await expectLater(
      send(
        reportUrl: 'invalid',
        evidenceBytes: _jpeg,
        evidenceMimeType: 'image/jpeg',
      ),
      throwsA(ThreatReportPreparationFailure.invalidReport),
    );
    expect(repositories.operations, isEmpty);
  });

  test('rejects invalid evidence without uploading or submitting', () async {
    await expectLater(
      send(
        reportUrl: _url,
        evidenceBytes: _jpeg,
        evidenceMimeType: 'image/png',
      ),
      throwsA(ThreatReportPreparationFailure.invalidEvidence),
    );
    expect(repositories.operations, isEmpty);
  });

  test('an upload failure prevents submission', () async {
    repositories.uploadError = StateError('upload failed');
    await expectLater(
      sendWithEvidence(),
      throwsA(ThreatReportPreparationFailure.uploadFailed),
    );
    expect(repositories.operations, ['upload']);
  });

  test('propagates a session failure from upload', () async {
    const error = ThreatReportSessionRequiredException();
    repositories.uploadError = error;
    await expectLater(sendWithEvidence(), throwsA(same(error)));
    expect(repositories.operations, ['upload']);
  });

  for (final (name, error) in [
    ('confirmed rejection', const ThreatReportSubmissionRejected()),
    ('uncertain outcome', const ThreatReportRequestFailed()),
  ]) {
    test('propagates $name after the upload', () async {
      repositories.submitError = error;
      await expectLater(sendWithEvidence(), throwsA(same(error)));
      expect(repositories.operations, ['upload', 'submit']);
    });
  }

  test('honors cancellation after upload and before submission', () async {
    final report = await send(
      reportUrl: _url,
      evidenceBytes: _jpeg,
      evidenceMimeType: 'image/jpeg',
      isCancelled: () => repositories.operations.contains('upload'),
    );
    expect(report, isNull);
    expect(repositories.operations, ['upload']);
  });
}

class _Repositories
    implements ThreatReportRepository, ThreatReportEvidenceRepository {
  final operations = <String>[];
  Object? uploadError;
  Object? submitError;

  @override
  Future<String> upload({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    operations.add('upload');
    if (uploadError case final error?) throw error;
    return 'owner/image.jpg';
  }

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    operations.add('submit');
    if (submitError case final error?) throw error;
    return ThreatReport(
      id: 'report',
      reportingUserId: 'owner',
      reportUrl: reportUrl,
      textMessage: textMessage,
      evidence: evidence,
      state: ThreatReportState.pending,
      createdIn: DateTime.utc(2026),
    );
  }

  @override
  Future<List<ThreatReport>> getMyReports() async => [];
}
