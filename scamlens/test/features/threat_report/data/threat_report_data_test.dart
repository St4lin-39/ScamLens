import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scamlens/features/threat_report/data/datasources/supabase_threat_report_datasource.dart';
import 'package:scamlens/features/threat_report/data/models/threat_report_model.dart';
import 'package:scamlens/features/threat_report/data/repositories/threat_report_repository_impl.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/threat_report_exceptions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '1d471627-7c96-45f0-a55b-20f25974f442';
const _reportId = '865caff3-5f53-403c-abac-a9fa26ca0583';
const _otherReportId = '12c43452-294f-4cb7-92d4-bcce19efe075';
const _url = 'https://example.com/Case?Token=AbC';
const _accessToken = 'fake-session-token';
const _row = <String, dynamic>{
  'id': _reportId,
  'reporting_user_id': _userId,
  'report_url': _url,
  'text_message': null,
  'evidence': null,
  'state': 'PENDING',
  'created_in': '2026-11-28T10:30:00-05:00',
};

void main() {
  group('ThreatReportModel', () {
    test('maps the Supabase row to a domain entity with a UTC timestamp', () {
      final ThreatReport report = ThreatReportModel.fromJson({
        ..._row,
        'text_message': ' Report text ',
        'evidence': 'reports/attachment.png',
      });

      expect(report.id, _reportId);
      expect(report.reportingUserId, _userId);
      expect(report.reportUrl, _url);
      expect(report.textMessage, ' Report text ');
      expect(report.evidence, 'reports/attachment.png');
      expect(report.createdIn.isUtc, isTrue);
      expect(report.createdIn, DateTime.utc(2026, 11, 28, 15, 30));
    });

    for (final (code, state) in const [
      ('PENDING', ThreatReportState.pending),
      ('APPROVED', ThreatReportState.approved),
      ('REJECTED', ThreatReportState.rejected),
    ]) {
      test('maps $code and preserves nullable fields', () {
        final report = ThreatReportModel.fromJson({..._row, 'state': code});
        expect(
          ThreatReportModel.fromJson({
            ..._row,
            'state': ' ${code.toLowerCase()} ',
          }).state,
          state,
        );

        expect(report.state, state);
        expect(report.textMessage, isNull);
        expect(report.evidence, isNull);
      });
    }

    test('rejects an unknown state', () {
      expect(
        () => ThreatReportModel.fromJson({..._row, 'state': 'UNKNOWN'}),
        throwsFormatException,
      );
    });

    test('rejects absent and non-string states', () {
      final withoutState = {..._row}..remove('state');
      expect(
        () => ThreatReportModel.fromJson(withoutState),
        throwsA(isA<TypeError>()),
      );
      expect(
        () => ThreatReportModel.fromJson({..._row, 'state': 123}),
        throwsA(isA<TypeError>()),
      );
    });

    test('rejects an invalid timestamp', () {
      expect(
        () => ThreatReportModel.fromJson({..._row, 'created_in': 'invalid'}),
        throwsFormatException,
      );
    });
  });

  group('ThreatReportRepositoryImpl with SupabaseThreatReportDatasource', () {
    late List<http.Request> requests;
    late http.Response response;
    late SupabaseClient client;
    late ThreatReportRepositoryImpl repository;

    setUp(() {
      requests = [];
      final httpClient = MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      });
      client = SupabaseClient(
        'https://scamlens.example',
        'fake-project-key',
        httpClient: httpClient,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      repository = ThreatReportRepositoryImpl(
        SupabaseThreatReportDatasource(client: client),
      );
      addTearDown(httpClient.close);
      addTearDown(client.dispose);
    });

    Future<void> restoreSession() async {
      await client.auth.recoverSession(
        jsonEncode({
          'access_token': _accessToken,
          'token_type': 'bearer',
          'user': {'id': _userId, 'aud': 'authenticated'},
        }),
      );
    }

    test('inserts only allowed fields and returns the generated row', () async {
      await restoreSession();
      const message = 'Community report';
      const evidence = 'reports/attachment.png';
      response = _jsonResponse({
        ..._row,
        'text_message': message,
        'evidence': evidence,
      }, 201);

      final report = await repository.submit(
        reportUrl: _url,
        textMessage: message,
        evidence: evidence,
      );

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/rest/v1/threat_report');
      expect(request.url.queryParameters['select'], '*');
      expect(request.headers['content-profile'], 'public');
      expect(request.headers['authorization'], 'Bearer $_accessToken');
      expect(request.headers['prefer'], contains('return=representation'));
      expect(jsonDecode(request.body), {
        'report_url': _url,
        'text_message': message,
        'evidence': evidence,
      });
      expect(report.id, _reportId);
      expect(report.reportingUserId, _userId);
      expect(report.state, ThreatReportState.pending);
      expect(report.createdIn, DateTime.utc(2026, 11, 28, 15, 30));
      expect(report.textMessage, message);
      expect(report.evidence, evidence);
    });

    test('omits optional fields when they are null', () async {
      await restoreSession();
      response = _jsonResponse(_row, 201);

      final report = await repository.submit(reportUrl: _url);

      expect(jsonDecode(requests.single.body), {'report_url': _url});
      expect(report.textMessage, isNull);
      expect(report.evidence, isNull);
    });

    test(
      'reads with the session and requests stable descending order',
      () async {
        await restoreSession();
        response = _jsonResponse([
          _row,
          {..._row, 'id': _otherReportId, 'state': 'APPROVED'},
        ], 200);

        final reports = await repository.getMyReports();

        final request = requests.single;
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/threat_report');
        expect(request.headers['accept-profile'], 'public');
        expect(request.headers['authorization'], 'Bearer $_accessToken');
        expect(request.url.queryParameters, {
          'select': '*',
          'order': 'created_in.desc.nullslast,id.desc.nullslast',
        });
        expect(reports.map((report) => report.id), [_reportId, _otherReportId]);
        expect(reports.map((report) => report.reportingUserId), [
          _userId,
          _userId,
        ]);
        expect(reports.last.state, ThreatReportState.approved);
      },
    );

    test('returns an empty list when RLS exposes no rows', () async {
      await restoreSession();
      response = _jsonResponse([], 200);

      expect(await repository.getMyReports(), isEmpty);
      expect(requests, hasLength(1));
    });

    test('requires an authenticated session for both operations', () async {
      final noSession = isA<ThreatReportSessionRequiredException>().having(
        (error) => error.toString(),
        'message',
        'Exception: No authenticated user',
      );

      await expectLater(repository.submit(reportUrl: _url), throwsA(noSession));
      await expectLater(repository.getMyReports(), throwsA(noSession));
      expect(requests, isEmpty);
    });

    test('translates permission errors according to the operation', () async {
      await restoreSession();
      response = _jsonResponse({
        'code': '42501',
        'message': 'Permission denied',
      }, 403);
      await expectLater(
        repository.submit(reportUrl: _url),
        throwsA(isA<ThreatReportSubmissionRejected>()),
      );
      await expectLater(
        repository.getMyReports(),
        throwsA(isA<ThreatReportRequestFailed>()),
      );
      expect(requests, hasLength(2));
    });

    for (final (code, status, confirmed) in [
      ('23514', 400, true),
      ('504', 504, false),
    ]) {
      test('classifies insert error $code conservatively', () async {
        await restoreSession();
        response = _jsonResponse({
          'code': code,
          'message': 'Insert failed',
        }, status);

        await expectLater(
          repository.submit(reportUrl: _url),
          throwsA(
            confirmed
                ? isA<ThreatReportSubmissionRejected>()
                : isA<ThreatReportRequestFailed>(),
          ),
        );
        expect(requests, hasLength(1));
      });
    }

    test(
      'propagates parsing errors instead of returning an empty list',
      () async {
        await restoreSession();
        response = _jsonResponse([
          {..._row, 'state': 'UNKNOWN'},
        ], 200);

        await expectLater(repository.getMyReports(), throwsFormatException);
      },
    );
  });
}

http.Response _jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
