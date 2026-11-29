import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_evidence_repository.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_repository.dart';
import 'package:scamlens/features/threat_report/domain/threat_report_exceptions.dart';
import 'package:scamlens/features/threat_report/domain/usecases/get_my_reports_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/send_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';
import 'package:scamlens/features/threat_report/ui/bloc/threat_report_bloc.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';

const _url = 'HTTPS://Example.com:443/Case/?Token=AbC&utm_source=sms#top';
const _canonicalUrl = 'https://example.com/Case?Token=AbC';
const _path =
    '1d471627-7c96-45f0-a55b-20f25974f442/865caff3-5f53-403c-abac-a9fa26ca0583.jpg';
final _report = ThreatReport(
  id: 'report',
  reportingUserId: 'owner',
  reportUrl: _canonicalUrl,
  state: ThreatReportState.pending,
  createdIn: DateTime.utc(2026, 11, 28),
);

void main() {
  late List<String> calls;
  late _ReportRepository reports;
  late _EvidenceRepository storage;
  late ThreatReportBloc bloc;

  setUp(() {
    calls = [];
    reports = _ReportRepository(calls);
    storage = _EvidenceRepository(calls);
    bloc = ThreatReportBloc(
      sendThreatReportUseCase: SendThreatReportUseCase(
        submit: SubmitThreatReportUseCase(
          repository: reports,
          normalizer: _RecordingNormalizer(calls),
        ),
        upload: UploadThreatReportEvidenceUseCase(
          repository: storage,
        ),
      ),
      getMyReportsUseCase: GetMyReportsUseCase(reports),
    );
    addTearDown(bloc.close);
  });

  SubmitThreatReportEvent withEvidence({String? textMessage}) =>
      SubmitThreatReportEvent(
        reportUrl: _url,
        textMessage: textMessage,
        evidenceBytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0]),
        evidenceMimeType: 'image/jpeg',
      );

  Future<void> expectStates(
    ThreatReportEvent event,
    List<Matcher> matchers,
  ) async {
    final emitted = expectLater(bloc.stream, emitsInOrder(matchers));
    bloc.add(event);
    await emitted;
  }

  Matcher submissionFailure(ThreatReportFailure reason) =>
      isA<ThreatReportSubmitErrorState>().having(
        (state) => state.reason,
        'reason',
        reason,
      );

  Matcher loadFailure(ThreatReportFailure reason) =>
      isA<ThreatReportLoadErrorState>().having(
        (state) => state.reason,
        'reason',
        reason,
      );

  test('starts in the initial state', () {
    expect(bloc.state, isA<ThreatReportInitialState>());
    expect(calls, isEmpty);
  });

  test('submits without contacting Storage when evidence is absent', () async {
    await expectStates(SubmitThreatReportEvent(reportUrl: _url), [
      isA<ThreatReportSubmittingState>(),
      isA<ThreatReportSubmittedState>().having(
        (state) => state.report,
        'report',
        same(_report),
      ),
    ]);
    expect(calls, ['normalize', 'submit']);
    expect(reports.submissions.single, (_canonicalUrl, null, null));
  });

  test(
    'prepares once, uploads the evidence, then submits its relative path',
    () async {
      final event = withEvidence(textMessage: ' Report text ');
      await expectStates(event, [
        isA<ThreatReportSubmittingState>(),
        isA<ThreatReportSubmittedState>().having(
          (state) => state.report,
          'report',
          same(_report),
        ),
      ]);
      expect(calls, ['normalize', 'upload', 'submit']);
      expect(storage.uploads.single, (event.evidenceBytes, 'image/jpeg'));
      expect(reports.submissions.single, (
        _canonicalUrl,
        ' Report text ',
        _path,
      ));
    },
  );

  test('rejects an invalid URL before Storage or report requests', () async {
    await expectStates(
      SubmitThreatReportEvent(
        reportUrl: 'invalid URL',
        evidenceBytes: withEvidence().evidenceBytes,
        evidenceMimeType: 'image/jpeg',
      ),
      [
        isA<ThreatReportSubmittingState>(),
        submissionFailure(ThreatReportFailure.invalidReport),
      ],
    );
    expect(calls, isEmpty);
  });

  test(
    'rejects an oversized UTF-8 message before Storage or report requests',
    () async {
      await expectStates(withEvidence(textMessage: 'é' * 8001), [
        isA<ThreatReportSubmittingState>(),
        submissionFailure(ThreatReportFailure.invalidReport),
      ]);
      expect(calls, ['normalize']);
    },
  );

  for (final (mimeType, description) in [
    (null, 'missing MIME'),
    ('image/png', 'mismatched signature'),
  ]) {
    test('rejects evidence with $description before any requests', () async {
      await expectStates(
        SubmitThreatReportEvent(
          reportUrl: _url,
          evidenceBytes: withEvidence().evidenceBytes,
          evidenceMimeType: mimeType,
        ),
        [
          isA<ThreatReportSubmittingState>(),
          submissionFailure(ThreatReportFailure.invalidEvidence),
        ],
      );
      expect(calls, ['normalize']);
    });
  }

  for (final (error, reason) in [
    (StateError('Storage response details'), ThreatReportFailure.uploadFailed),
    (
      const ThreatReportSessionRequiredException(),
      ThreatReportFailure.sessionRequired,
    ),
  ]) {
    test('reports ${reason.name} during upload without submitting', () async {
      storage.error = error;
      await expectStates(withEvidence(), [
        isA<ThreatReportSubmittingState>(),
        submissionFailure(reason),
      ]);
      expect(calls, ['normalize', 'upload']);
    });
  }

  for (final (error, reason) in [
    (_Rejected(), ThreatReportFailure.submissionRejected),
    (
      TimeoutException('Response lost'),
      ThreatReportFailure.submissionOutcomeUnknown,
    ),
    (
      FormatException('Invalid returned row'),
      ThreatReportFailure.submissionOutcomeUnknown,
    ),
    (
      const ThreatReportSessionRequiredException(),
      ThreatReportFailure.sessionRequired,
    ),
  ]) {
    test(
      'reports ${error.runtimeType} as ${reason.name} without a retry',
      () async {
        reports.submitError = error;
        await expectStates(withEvidence(), [
          isA<ThreatReportSubmittingState>(),
          submissionFailure(reason),
        ]);
        await Future<void>.delayed(Duration.zero);
        expect(calls, ['normalize', 'upload', 'submit']);
        expect(reports.submissions.single, (_canonicalUrl, null, _path));
      },
    );
  }

  for (final result in [
    <ThreatReport>[],
    [_report],
  ]) {
    test('loads ${result.length} reports and can reset', () async {
      reports.result = result;
      await expectStates(LoadMyThreatReportsEvent(), [
        isA<ThreatReportLoadingState>(),
        isA<ThreatReportLoadedState>().having(
          (state) => state.reports,
          'reports',
          result,
        ),
      ]);
      await expectStates(ResetThreatReportEvent(), [
        isA<ThreatReportInitialState>(),
      ]);
      expect(calls, ['load']);
    });
  }

  for (final (error, reason) in [
    (StateError('Query response details'), ThreatReportFailure.loadFailed),
    (
      const ThreatReportSessionRequiredException(),
      ThreatReportFailure.sessionRequired,
    ),
  ]) {
    test('reports ${reason.name} during a query', () async {
      reports.loadError = error;
      await expectStates(LoadMyThreatReportsEvent(), [
        isA<ThreatReportLoadingState>(),
        loadFailure(reason),
      ]);
      expect(calls, ['load']);
    });
  }

  test('coalesces rapid submission events without evidence', () async {
    final event = SubmitThreatReportEvent(reportUrl: _url);
    final finished = bloc.stream.firstWhere(
      (state) => state is ThreatReportSubmittedState,
    );
    bloc.add(event);
    bloc.add(event);
    bloc.add(event);

    await finished;
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['normalize', 'submit']);
  });

  test('ignores submit, load and reset during upload and insertion', () async {
    final upload = storage.pending = Completer<String>();
    final insertion = reports.pendingSubmit = Completer<ThreatReport>();
    final states = <ThreatReportBlocState>[];
    final subscription = bloc.stream.listen(states.add);
    addTearDown(subscription.cancel);
    final event = withEvidence();
    final finished = bloc.stream.firstWhere(
      (state) => state is ThreatReportSubmittedState,
    );
    bloc.add(event);
    bloc.add(event);
    bloc.add(LoadMyThreatReportsEvent());
    bloc.add(ResetThreatReportEvent());
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['normalize', 'upload']);
    expect(bloc.state, isA<ThreatReportSubmittingState>());

    upload.complete(_path);
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['normalize', 'upload', 'submit']);
    bloc.add(event);
    bloc.add(LoadMyThreatReportsEvent());
    bloc.add(ResetThreatReportEvent());
    await Future<void>.delayed(Duration.zero);
    insertion.complete(_report);

    await finished;
    expect(calls, ['normalize', 'upload', 'submit']);
    expect(states, [
      isA<ThreatReportSubmittingState>(),
      isA<ThreatReportSubmittedState>(),
    ]);
  });

  test('keeps a pending query from racing with other events', () async {
    final query = reports.pendingLoad = Completer<List<ThreatReport>>();
    final finished = bloc.stream.firstWhere(
      (state) => state is ThreatReportLoadedState,
    );
    bloc.add(LoadMyThreatReportsEvent());
    bloc.add(LoadMyThreatReportsEvent());
    bloc.add(withEvidence());
    bloc.add(ResetThreatReportEvent());
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state, isA<ThreatReportLoadingState>());
    expect(calls, ['load']);
    query.complete([_report]);
    await finished;
    expect(calls, ['load']);
  });
}

class _Rejected implements ThreatReportSubmissionRejected {}

class _RecordingNormalizer extends UrlNormalizer {
  final List<String> calls;
  _RecordingNormalizer(this.calls);

  @override
  String normalizeUrl(String rawUrl) {
    calls.add('normalize');
    return super.normalizeUrl(rawUrl);
  }
}

class _ReportRepository implements ThreatReportRepository {
  final List<String> calls;
  final submissions = <(String, String?, String?)>[];
  List<ThreatReport> result = [];
  Object? submitError;
  Object? loadError;
  Completer<ThreatReport>? pendingSubmit;
  Completer<List<ThreatReport>>? pendingLoad;

  _ReportRepository(this.calls);

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    calls.add('submit');
    submissions.add((reportUrl, textMessage, evidence));
    if (submitError case final error?) throw error;
    return pendingSubmit?.future ?? _report;
  }

  @override
  Future<List<ThreatReport>> getMyReports() async {
    calls.add('load');
    if (loadError case final error?) throw error;
    return pendingLoad?.future ?? result;
  }
}

class _EvidenceRepository implements ThreatReportEvidenceRepository {
  final List<String> calls;
  final uploads = <(Uint8List, String)>[];
  Object? error;
  Completer<String>? pending;

  _EvidenceRepository(this.calls);

  @override
  Future<String> upload({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    calls.add('upload');
    uploads.add((bytes, mimeType));
    if (error case final failure?) throw failure;
    return pending?.future ?? _path;
  }
}
