import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_repository.dart';
import 'package:scamlens/features/threat_report/domain/usecases/get_my_reports_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/shared/ioc_verification/domain/entities/ioc_check_result.dart';
import 'package:scamlens/shared/ioc_verification/domain/services/ioc_candidate_extractor.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';

void main() {
  late _FakeThreatReportRepository repository;
  late SubmitThreatReportUseCase submit;

  setUp(() {
    repository = _FakeThreatReportRepository();
    submit = SubmitThreatReportUseCase(repository: repository);
  });

  group('SubmitThreatReportUseCase', () {
    test('prepares once and submits the first US-10 candidate', () async {
      const url = 'HTTPS://Example.com:443/Case/?Token=AbC&utm_source=sms#top';
      const message = ' Report text ';
      final normalizer = _CountingNormalizer();
      final submit = SubmitThreatReportUseCase(
        repository: repository,
        normalizer: normalizer,
      );
      final candidates = IocCandidateExtractor().extract(
        normalizedUrl: UrlNormalizer().normalizeUrl(url),
      );

      final prepared = submit.prepare(reportUrl: url, textMessage: message);
      expect(repository.submitCalls, 0);
      expect(prepared.reportUrl, candidates.urls.first);
      expect(prepared.textMessage, message);

      final report = await submit.submitPrepared(
        prepared,
        evidence: 'image.png',
      );
      expect(normalizer.calls, 1);
      expect(repository.submitCalls, 1);
      expect(report.reportUrl, 'https://example.com/Case?Token=AbC');
      expect(report.textMessage, message);
      expect(report.evidence, 'image.png');
    });

    test('validates evidence on the prepared submission path', () async {
      final prepared = submit.prepare(reportUrl: 'https://example.com/');

      await expectLater(
        submit.submitPrepared(prepared, evidence: ' '),
        throwsArgumentError,
      );
      expect(repository.submitCalls, 0);
    });

    const urls = {
      'https://example.com/': 'https://example.com/',
      '  WWW.Example.COM  ': 'https://www.example.com/',
      'HTTPS://Example.com:443/Case/Path/?Token=AbC&utm_source=sms#top':
          'https://example.com/Case/Path?Token=AbC',
      'http://example.com:8080/Case': 'http://example.com:8080/Case',
      'http://198.51.100.42:8080/Login': 'http://198.51.100.42:8080/Login',
      'http://[2001:db8::1]:8080/Login': 'http://[2001:db8::1]:8080/Login',
      'https://example.com/A%2FB?q=Ab%2BC%20D':
          'https://example.com/A%2FB?q=Ab%2BC+D',
      'https://bit.ly/AbC': 'https://bit.ly/AbC',
    };

    for (final entry in urls.entries) {
      test('submits the first US-10 candidate for ${entry.key}', () async {
        final report = await submit(reportUrl: entry.key);
        final candidates = IocCandidateExtractor().extract(
          normalizedUrl: UrlNormalizer().normalizeUrl(entry.key),
        );

        expect(repository.submitCalls, 1);
        expect(report.reportUrl, entry.value);
        expect(report.reportUrl, candidates.urls.first);
        expect(report.textMessage, isNull);
        expect(report.evidence, isNull);
      });
    }

    for (final url in [
      '',
      '  ',
      'invalid URL',
      'https://',
      'https://example.com:65536/',
      'https://999.51.100.42/',
      'https://alice@example.com/',
      'ftp://example.com/',
    ]) {
      test('rejects "$url" without submitting', () async {
        await expectLater(submit(reportUrl: url), throwsArgumentError);
        expect(repository.submitCalls, 0);
      });
    }

    test('rejects a URL when no URL candidate is generated', () async {
      final submit = SubmitThreatReportUseCase(
        repository: repository,
        candidateExtractor: _NoUrlCandidateExtractor(),
      );
      await expectLater(
        submit(reportUrl: 'https://example.com/'),
        throwsArgumentError,
      );
      expect(repository.submitCalls, 0);
    });

    test('accepts the SQL byte limits for all persisted fields', () async {
      const prefix = 'https://example.com/';
      final url = prefix + 'a' * (2048 - prefix.length);
      final message = 'é' * 8000;
      final evidence = 'é' * 512;
      final report = await submit(
        reportUrl: '$url#removed',
        textMessage: message,
        evidence: evidence,
      );

      expect(repository.submitCalls, 1);
      expect(report.reportUrl, url);
      expect(report.textMessage, message);
      expect(report.evidence, evidence);
    });

    test('rejects a URL over 2048 bytes after percent encoding', () async {
      final url = 'https://example.com/${'é' * 339}';
      await expectLater(submit(reportUrl: url), throwsArgumentError);
      expect(repository.submitCalls, 0);
    });

    test('rejects a message over 16000 UTF-8 bytes', () async {
      await expectLater(
        submit(
          reportUrl: 'https://example.com/',
          textMessage: '${'é' * 8000}a',
        ),
        throwsArgumentError,
      );
      expect(repository.submitCalls, 0);
    });

    test('rejects an evidence reference over 1024 UTF-8 bytes', () async {
      await expectLater(
        submit(reportUrl: 'https://example.com/', evidence: '${'é' * 512}a'),
        throwsArgumentError,
      );
      expect(repository.submitCalls, 0);
    });

    test('rejects a blank evidence reference', () async {
      await expectLater(
        submit(reportUrl: 'https://example.com/', evidence: ' \t\n'),
        throwsArgumentError,
      );
      expect(repository.submitCalls, 0);
    });

    test('propagates the repository error', () async {
      final error = StateError('Submission failed');
      repository.error = error;
      await expectLater(
        submit(reportUrl: 'https://example.com/'),
        throwsA(same(error)),
      );
      expect(repository.submitCalls, 1);
    });
  });

  group('GetMyReportsUseCase', () {
    test('returns the reports supplied by the repository', () async {
      final report = ThreatReport(
        id: 'report-id',
        reportingUserId: 'current-user-id',
        reportUrl: 'https://example.com/',
        state: ThreatReportState.approved,
        createdIn: DateTime.utc(2026, 11, 28),
      );
      repository.reports = [report];

      expect(await GetMyReportsUseCase(repository)(), [same(report)]);
      expect(repository.getCalls, 1);
    });

    test('returns an empty list when there are no reports', () async {
      expect(await GetMyReportsUseCase(repository)(), isEmpty);
      expect(repository.getCalls, 1);
    });

    test('propagates the repository error', () async {
      final error = StateError('Query failed');
      repository.error = error;
      await expectLater(
        GetMyReportsUseCase(repository)(),
        throwsA(same(error)),
      );
      expect(repository.getCalls, 1);
    });
  });

  test('ThreatReportState maps the SQL state codes', () {
    expect(ThreatReportState.values.map((state) => state.dbCode), [
      'PENDING',
      'APPROVED',
      'REJECTED',
    ]);
    for (final state in ThreatReportState.values) {
      expect(ThreatReportState.fromCode(state.dbCode), state);
    }
    expect(() => ThreatReportState.fromCode('UNKNOWN'), throwsFormatException);
  });
}

class _CountingNormalizer extends UrlNormalizer {
  int calls = 0;

  @override
  String normalizeUrl(String rawUrl) {
    calls++;
    return super.normalizeUrl(rawUrl);
  }
}

class _NoUrlCandidateExtractor extends IocCandidateExtractor {
  @override
  IocCandidateSet extract({
    required String normalizedUrl,
    String? verifiedDestination,
    Iterable<String> protectedDomains = const [],
  }) => IocCandidateSet(domains: ['example.com']);
}

class _FakeThreatReportRepository implements ThreatReportRepository {
  int submitCalls = 0;
  int getCalls = 0;
  List<ThreatReport> reports = const [];
  StateError? error;

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    submitCalls++;
    if (error case final error?) throw error;
    return ThreatReport(
      id: 'report-id',
      reportingUserId: 'current-user-id',
      reportUrl: reportUrl,
      textMessage: textMessage,
      evidence: evidence,
      state: ThreatReportState.pending,
      createdIn: DateTime.utc(2026, 11, 28),
    );
  }

  @override
  Future<List<ThreatReport>> getMyReports() async {
    getCalls++;
    if (error case final error?) throw error;
    return reports;
  }
}
