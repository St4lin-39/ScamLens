import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/usescases/get_profile_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/sign_out_usecase.dart';
import 'package:scamlens/features/history/data/datasources/supabase_scan_history_datasource.dart';
import 'package:scamlens/features/history/data/models/scan_history_entry_model.dart';
import 'package:scamlens/features/history/data/repositories/scan_history_repository_impl.dart';
import 'package:scamlens/features/history/domain/entities/scan_history_entry.dart';
import 'package:scamlens/features/history/domain/usecases/clear_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/get_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/record_scan_history_usecase.dart';
import 'package:scamlens/features/history/ui/screens/history_screen.dart';
import 'package:scamlens/features/home/ui/home_screen.dart';
import 'package:scamlens/features/scanner/ui/bloc/scanner_bloc.dart';
import 'package:scamlens/features/smishing/domain/services/sms_url_extractor.dart';
import 'package:scamlens/features/smishing/domain/usecases/analyze_sms_usecase.dart';
import 'package:scamlens/features/smishing/ui/bloc/smishing_bloc.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_expansion_result.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_expander.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';
import 'package:scamlens/shared/url_processing/domain/usecases/process_url_usecase.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/theme/app_theme.dart';

class _FakeHistoryDatasource implements SupabaseScanHistoryDatasource {
  bool activeSession = false;
  int clearCalls = 0;
  final List<ScanRecordDraft> recorded = [];
  List<ScanHistoryEntryModel> remoteRows = [];

  @override
  Never get client => throw UnimplementedError();

  @override
  bool get hasActiveSession => activeSession;

  @override
  Future<String?> recordScan(ScanRecordDraft draft) async {
    recorded.add(draft);
    return 'remote-${recorded.length}';
  }

  @override
  Future<List<ScanHistoryEntryModel>> fetchHistory({int limit = 100}) async =>
      remoteRows;

  @override
  Future<void> clearUserHistory() async {
    clearCalls++;
    remoteRows = [];
  }
}

class _StubExpander implements UrlExpander {
  @override
  Future<UrlExpansionResult> expandUrl(String url) async => UrlExpansionResult(
    status: UrlExpansionStatus.notAttempted,
  );
}

class _FakeProfileUseCase implements GetProfileUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSignOut implements SignOutUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ScanHistoryEntryModel & LIFO Repository', () {
    test('parses nested PostgREST scanning + risk_test + heuristic_detail JSON', () {
      final entry = ScanHistoryEntryModel.fromJson({
        'id': 'scan-1',
        'source': 'QR',
        'content_raw': 'https://bancol0mbia.com/login',
        'normalized_url': 'https://bancol0mbia.com/login',
        'extracted_domain': 'bancol0mbia.com',
        'created_in': '2026-11-29T15:30:00Z',
        'risk_test': {
          'semaphore': 'RED',
          'risk_score': 90,
          'user_message': 'Possible impersonation detected.',
          'processing_time_ms': 42,
          'heuristic_detail': [
            {
              'id': 'hd-1',
              'rule_name': 'BRAND_IMPERSONATION',
              'result': 'HIGH_RISK',
              'assigned_risk_weight': 90,
              'technical_evidence': 'Edit distance 1 compared to bancolombia.com.',
            },
          ],
        },
      });

      expect(entry.source, ScanSource.qr);
      expect(entry.semaphore, RiskLevel.red);
      expect(entry.riskScore, 90);
      expect(entry.processingTimeMs, 42);
      expect(entry.heuristics, hasLength(1));
      expect(entry.heuristics.single.ruleName, 'BRAND_IMPERSONATION');
    });

    test('ScannerBloc and SmishingBloc record scans in LIFO order (newest first)', () async {
      var now = DateTime.utc(2026, 11, 29, 10, 0, 0);
      final ds = _FakeHistoryDatasource();
      final repo = ScanHistoryRepositoryImpl(
        datasource: ds,
        clock: () => now,
      );
      final recordUseCase = RecordScanHistoryUseCase(repository: repo);
      final getHistory = GetScanHistoryUseCase(repo);

      final processUrl = ProcessUrlUseCase(
        normalizer: UrlNormalizer(),
        expander: _StubExpander(),
      );

      // 1. Scan QR at 10:00
      final scannerBloc = ScannerBloc(
        processUrlUseCase: processUrl,
        recordScanHistoryUseCase: recordUseCase,
      );
      addTearDown(scannerBloc.close);

      final qrDone = scannerBloc.stream.firstWhere(
        (s) => s is ScannerSuccessState,
      );
      scannerBloc.add(QRCodeScannedEvent(rawValue: 'https://first-qr.example'));
      await qrDone;
      await Future<void>.delayed(Duration.zero);

      // 2. Analyze SMS at 10:05
      now = now.add(const Duration(minutes: 5));
      final smishingBloc = SmishingBloc(
        analyzeSmsUseCase: AnalyzeSmsUseCase(
          extractor: SmsUrlExtractor(),
          processUrlUseCase: processUrl,
        ),
        recordScanHistoryUseCase: recordUseCase,
      );
      addTearDown(smishingBloc.close);

      final smsDone = smishingBloc.stream.firstWhere(
        (s) => s is SmishingSuccess,
      );
      smishingBloc.add(
        AnalyzeSmsEvent(text: 'Urgent link: http://second-sms.example/login'),
      );
      await smsDone;
      await Future<void>.delayed(Duration.zero);

      final history = await getHistory();
      expect(history, hasLength(2));
      // LIFO: newest (SMS at 10:05) is index 0, older (QR at 10:00) is index 1
      expect(history[0].source, ScanSource.sms);
      expect(history[0].normalizedUrl, 'http://second-sms.example/login');
      expect(history[1].source, ScanSource.qr);
      expect(history[1].normalizedUrl, 'https://first-qr.example');
    });
  });

  testWidgets(
    'HomeScreen History tab displays LIFO list, filters by risk, opens rule breakdown, and clears history',
    (tester) async {
      var tick = DateTime.utc(2026, 11, 29, 12, 0, 0);
      final ds = _FakeHistoryDatasource();
      final repo = ScanHistoryRepositoryImpl(
        datasource: ds,
        clock: () {
          tick = tick.add(const Duration(minutes: 1));
          return tick;
        },
      );

      await repo.recordScan(
        ScanRecordDraft(
          source: ScanSource.qr,
          contentRaw: 'https://safe-official.example',
          normalizedUrl: 'https://safe-official.example',
          extractedDomain: 'safe-official.example',
          semaphore: RiskLevel.green,
          riskScore: 5,
          userMessage: 'Recognized official domain.',
          processingTimeMs: 18,
          heuristics: const [
            HeuristicRuleRecord(
              id: 'r1',
              ruleName: 'OFFICIAL_DOMAIN',
              result: 'VERIFIED',
              assignedRiskWeight: 0,
              technicalEvidence: 'Domain belongs to verified catalog.',
            ),
          ],
        ),
      );
      await repo.recordScan(
        ScanRecordDraft(
          source: ScanSource.sms,
          contentRaw: 'https://evil-phish.xyz/login',
          normalizedUrl: 'https://evil-phish.xyz/login',
          extractedDomain: 'evil-phish.xyz',
          semaphore: RiskLevel.red,
          riskScore: 100,
          userMessage: 'Confirmed threat: matched IOC.',
          processingTimeMs: 35,
          heuristics: const [
            HeuristicRuleRecord(
              id: 'r2',
              ruleName: 'CONFIRMED_IOC',
              result: 'HIGH_RISK',
              assignedRiskWeight: 100,
              technicalEvidence: 'Matched OPENPHISH domain indicator.',
            ),
          ],
        ),
      );

      final getHistory = GetScanHistoryUseCase(repo);
      final clearHistory = ClearScanHistoryUseCase(repo);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<GetScanHistoryUseCase>.value(value: getHistory),
            RepositoryProvider<ClearScanHistoryUseCase>.value(
              value: clearHistory,
            ),
            RepositoryProvider<GetProfileUseCase>.value(
              value: _FakeProfileUseCase(),
            ),
            RepositoryProvider<SignOutUseCase>.value(value: _FakeSignOut()),
          ],
          child: MaterialApp(
            theme: buildTheme(),
            home: HomeScreen(
              initialProfile: Profile(
                id: 'u1',
                name: 'Luis',
                lastName: 'Soto',
                email: 'luis@example.com',
                active: true,
                createdIn: DateTime(2026),
              ),
            ),
          ),
        ),
      );

      // Navigate via BottomNavigationBar 'History' item
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(find.text('https://evil-phish.xyz/login'), findsOneWidget);
      expect(find.text('https://safe-official.example'), findsOneWidget);
      expect(find.text('RED'), findsOneWidget);
      expect(find.text('GREEN'), findsOneWidget);

      // Filter: Only Dangerous
      await tester.tap(find.text('Only Dangerous'));
      await tester.pumpAndSettle();
      expect(find.text('https://evil-phish.xyz/login'), findsOneWidget);
      expect(find.text('https://safe-official.example'), findsNothing);

      // Filter: Only Safe
      await tester.tap(find.text('Only Safe'));
      await tester.pumpAndSettle();
      expect(find.text('https://safe-official.example'), findsOneWidget);
      expect(find.text('https://evil-phish.xyz/login'), findsNothing);

      // Filter: All and open detail breakdown
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('https://evil-phish.xyz/login'));
      await tester.pumpAndSettle();

      expect(find.text('Scan Details'), findsOneWidget);
      expect(find.text('CONFIRMED_IOC'), findsOneWidget);
      expect(
        find.text('Matched OPENPHISH domain indicator.'),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Clear history via confirmation dialog
      await tester.tap(find.byTooltip('Clear history'));
      await tester.pumpAndSettle();
      expect(find.text('Clear scan history?'), findsOneWidget);
      await tester.tap(find.text('Clear history'));
      await tester.pumpAndSettle();

      expect(find.text('No scans recorded yet.'), findsOneWidget);
      expect(ds.clearCalls, 1);
    },
  );
}
