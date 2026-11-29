import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/history/domain/entities/scan_history_entry.dart';
import 'package:scamlens/features/history/domain/repositories/scan_history_repository.dart';
import 'package:scamlens/features/history/domain/usecases/record_scan_history_usecase.dart';
import 'package:scamlens/features/smishing/domain/entities/sms_analysis_result.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_processing_result.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';

void main() {
  late _RecordingRepository repository;
  late RecordScanHistoryUseCase record;

  setUp(() {
    repository = _RecordingRepository();
    record = RecordScanHistoryUseCase(repository: repository);
  });

  test('records a QR URL and skips QR text', () async {
    const url = 'https://example.com';
    for (final result in [_result('plain text', isUrl: false), _result(url)]) {
      await record(
        source: ScanSource.qr,
        processingResult: result,
        riskEvaluation: RiskEvaluationResult.notEvaluated(result.contentRaw),
        processingTimeMs: 17,
      );
    }

    final draft = repository.drafts.single;
    expect(draft.source, ScanSource.qr);
    expect(draft.normalizedUrl, url);
    expect(draft.processingTimeMs, 17);
  });

  test('records nothing for SMS without eligible links', () async {
    for (final results in [
      <UrlProcessingResult>[],
      [_result('plain text', isUrl: false)],
    ]) {
      await record.recordSms(
        analysis: SmsAnalysisResult(originalText: 'plain text', urls: results),
        processingTimeMs: 0,
      );
    }

    expect(repository.drafts, isEmpty);
  });

  test(
    'uses the first eligible occurrence per normalized URL in each SMS',
    () async {
      const first = 'https://example.com/first';
      const second = 'https://example.com/second';
      const destination = 'https://example.org/destination';
      final analysis = SmsAnalysisResult(
        originalText: 'message with repeated links',
        urls: [
          _result(first, isUrl: false),
          _result(first, raw: 'first occurrence'),
          _result(first, raw: 'duplicate occurrence'),
          _result(second),
        ],
        riskEvaluations: [
          RiskEvaluationResult.notEvaluated(first),
          _risk(RiskLevel.green, destination),
          _risk(RiskLevel.red, first),
          _risk(RiskLevel.red, destination),
        ],
      );

      await record.recordSms(analysis: analysis, processingTimeMs: 29);
      expect(repository.drafts.map((draft) => draft.contentRaw), [
        'first occurrence',
        second,
      ]);
      expect(
        repository.drafts.map((draft) => draft.normalizedUrl),
        everyElement(destination),
      );
      expect(
        repository.drafts.map((draft) => draft.source),
        everyElement(ScanSource.sms),
      );
      expect(repository.drafts.map((draft) => draft.semaphore), [
        RiskLevel.green,
        RiskLevel.red,
      ]);
      expect(repository.drafts.map((draft) => draft.riskScore), [5, 90]);
      expect(
        repository.drafts.map((draft) => draft.processingTimeMs),
        everyElement(29),
      );

      await record.recordSms(analysis: analysis, processingTimeMs: 31);
      expect(repository.drafts, hasLength(4));
    },
  );

  test('starts all eligible writes even if one write fails', () async {
    final pending = Completer<void>();
    final error = StateError('write failed');
    repository.write = (draft) => draft.contentRaw.endsWith('/first')
        ? pending.future
        : Future<void>.error(error);
    final completion = record.recordSms(
      analysis: SmsAnalysisResult(
        originalText: 'two links',
        urls: [
          _result('https://example.com/first'),
          _result('https://example.com/second'),
        ],
      ),
      processingTimeMs: 10,
    );
    final failed = expectLater(completion, throwsA(same(error)));

    expect(repository.drafts, hasLength(2));
    pending.complete();
    await failed;
  });
}

UrlProcessingResult _result(String url, {String? raw, bool isUrl = true}) =>
    UrlProcessingResult(
      contentRaw: raw ?? url,
      normalizedUrl: url,
      isUrl: isUrl,
      wasShortened: false,
    );

RiskEvaluationResult _risk(RiskLevel level, String url) => RiskEvaluationResult(
  level: level,
  evidences: const [],
  completeness: RiskAnalysisCompleteness.complete,
  uncertaintyReasons: const [],
  evaluatedUrl: url,
);

class _RecordingRepository implements ScanHistoryRepository {
  final drafts = <ScanRecordDraft>[];
  Future<void> Function(ScanRecordDraft)? write;

  @override
  Future<void> recordScan(ScanRecordDraft draft) async {
    drafts.add(draft);
    await write?.call(draft);
  }

  @override
  Future<List<ScanHistoryEntry>> getHistory() async => [];

  @override
  Future<void> clearHistory() async => drafts.clear();
}
