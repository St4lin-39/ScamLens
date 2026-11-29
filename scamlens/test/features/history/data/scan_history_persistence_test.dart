import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scamlens/features/history/data/datasources/supabase_scan_history_datasource.dart';
import 'package:scamlens/features/history/data/models/scan_history_entry_model.dart';
import 'package:scamlens/features/history/domain/entities/scan_history_entry.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final (source, sourceCode, level, levelCode) in const [
    (ScanSource.qr, 'QR', RiskLevel.green, 'GREEN'),
    (ScanSource.sms, 'SMS', RiskLevel.yellow, 'YELLOW'),
    (ScanSource.sms, 'SMS', RiskLevel.red, 'RED'),
  ]) {
    test('reads existing $sourceCode / $levelCode history rows', () {
      for (final (rawSource, rawLevel) in [
        (sourceCode, levelCode),
        (' ${sourceCode.toLowerCase()} ', ' ${levelCode.toLowerCase()} '),
      ]) {
        final entry = ScanHistoryEntryModel.fromJson({
          'id': 'scan-id',
          'source': rawSource,
          'risk_test': {'semaphore': rawLevel},
        });
        expect(entry.source, source);
        expect(entry.semaphore, level);
      }
    });

    test(
      'sends existing RPC parameters for $sourceCode / $levelCode',
      () async {
        final httpClient = MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/rest/v1/rpc/record_scan_with_details');
          expect(jsonDecode(request.body), {
            'p_source': sourceCode,
            'p_content_raw': 'example.org',
            'p_normalized_url': 'https://example.org',
            'p_extracted_domain': 'example.org',
            'p_semaphore': levelCode,
            'p_risk_score': 50,
            'p_user_message': 'Risk summary',
            'p_processing_time_ms': 25,
            'p_heuristics': [
              {
                'rule_name': 'LOCAL_HEURISTIC',
                'impersonated_brand_id': null,
                'result': 'CAUTION',
                'assigned_risk_weight': 35,
                'technical_evidence': 'Observation',
              },
            ],
          });
          return http.Response(
            '"scan-id"',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final client = SupabaseClient(
          'https://scamlens.example',
          'fake-project-key',
          httpClient: httpClient,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
        addTearDown(httpClient.close);
        addTearDown(client.dispose);
        await client.auth.recoverSession(
          jsonEncode({
            'access_token': 'fake-session-token',
            'token_type': 'bearer',
            'user': {'id': 'owner', 'aud': 'authenticated'},
          }),
        );

        final datasource = SupabaseScanHistoryDatasource(client: client);
        final id = await datasource.recordScan(
          ScanRecordDraft(
            source: source,
            contentRaw: 'example.org',
            normalizedUrl: 'https://example.org',
            extractedDomain: 'example.org',
            semaphore: level,
            riskScore: 50,
            userMessage: 'Risk summary',
            processingTimeMs: 25,
            heuristics: const [
              HeuristicRuleRecord(
                id: 'local-rule',
                ruleName: 'LOCAL_HEURISTIC',
                result: 'CAUTION',
                assignedRiskWeight: 35,
                technicalEvidence: 'Observation',
              ),
            ],
          ),
        );
        expect(id, 'scan-id');
      },
    );
  }

  test('keeps QR and yellow defaults for absent or unknown codes', () {
    for (final fields in [
      <String, dynamic>{},
      {
        'source': 'unknown',
        'risk_test': {'semaphore': 'unknown'},
      },
    ]) {
      final entry = ScanHistoryEntryModel.fromJson({
        'id': 'scan-id',
        ...fields,
      });
      expect(entry.source, ScanSource.qr);
      expect(entry.semaphore, RiskLevel.yellow);
    }
  });

  test('still rejects codes with invalid JSON types', () {
    for (final fields in [
      {'source': 123},
      {
        'risk_test': {'semaphore': 123},
      },
    ]) {
      expect(
        () => ScanHistoryEntryModel.fromJson({'id': 'scan-id', ...fields}),
        throwsA(isA<TypeError>()),
      );
    }
  });
}
