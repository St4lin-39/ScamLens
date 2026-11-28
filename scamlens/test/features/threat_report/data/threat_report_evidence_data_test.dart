import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scamlens/features/threat_report/data/datasources/supabase_threat_report_evidence_datasource.dart';
import 'package:scamlens/features/threat_report/data/repositories/threat_report_evidence_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '1d471627-7c96-45f0-a55b-20f25974f442';
const _objectPrefix = '/storage/v1/object/threat-report-evidence/';

void main() {
  late SupabaseClient client;
  late ThreatReportEvidenceRepositoryImpl repository;
  late List<http.Request> requests;
  late bool rejectUpload;
  final bytes = Uint8List.fromList([0, 1, 255, 2]);

  setUp(() {
    requests = [];
    rejectUpload = false;
    final httpClient = MockClient((request) async {
      requests.add(request);
      return http.Response(
        rejectUpload
            ? jsonEncode({'statusCode': '403', 'message': 'Upload denied'})
            : jsonEncode({'Key': request.url.pathSegments.skip(3).join('/')}),
        rejectUpload ? 403 : 200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    client = SupabaseClient(
      'https://scamlens.example',
      'fake-project-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    repository = ThreatReportEvidenceRepositoryImpl(
      SupabaseThreatReportEvidenceDatasource(client: client),
    );
    addTearDown(httpClient.close);
    addTearDown(client.dispose);
  });

  Future<void> restoreSession({bool isAnonymous = false}) async {
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': 'fake-session-token',
        'token_type': 'bearer',
        'user': {
          'id': _userId.toUpperCase(),
          'aud': 'authenticated',
          'is_anonymous': isAnonymous,
        },
      }),
    );
  }

  for (final (mimeType, extension) in [
    ('image/jpeg', 'jpg'),
    ('image/png', 'png'),
  ]) {
    test(
      'uploads $mimeType to the owner path and returns the relative path',
      () async {
        await restoreSession();

        final path = await repository.upload(bytes: bytes, mimeType: mimeType);

        expect(
          path,
          matches(
            RegExp(
              '^$_userId/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
              '[89ab][0-9a-f]{3}-[0-9a-f]{12}[.]$extension'
              r'$',
            ),
          ),
        );
        final request = requests.single;
        expect(request.method, 'POST');
        expect(request.url.path, '$_objectPrefix$path');
        expect(request.headers['x-upsert'], 'false');
        final body = latin1.decode(request.bodyBytes);
        expect(body.toLowerCase(), contains('content-type: $mimeType\r\n'));
        expect(body, contains(latin1.decode(bytes)));
      },
    );
  }

  test('generates a new file UUID on each upload', () async {
    await restoreSession();

    final first = await repository.upload(bytes: bytes, mimeType: 'image/png');
    final second = await repository.upload(bytes: bytes, mimeType: 'image/png');

    expect(first, isNot(second));
    expect(requests, hasLength(2));
  });

  for (final anonymous in [false, true]) {
    test(
      'rejects ${anonymous ? 'anonymous users' : 'missing sessions'} before uploading',
      () async {
        if (anonymous) await restoreSession(isAnonymous: true);

        await expectLater(
          repository.upload(bytes: bytes, mimeType: 'image/jpeg'),
          throwsA(
            isA<Exception>().having(
              (error) => error.toString(),
              'message',
              'Exception: No authenticated user',
            ),
          ),
        );
        expect(requests, isEmpty);
      },
    );
  }

  test('propagates the Storage error through the repository', () async {
    await restoreSession();
    rejectUpload = true;

    await expectLater(
      repository.upload(bytes: bytes, mimeType: 'image/jpeg'),
      throwsA(
        isA<StorageException>().having(
          (error) => error.message,
          'message',
          'Upload denied',
        ),
      ),
    );
    expect(requests, hasLength(1));
  });
}
