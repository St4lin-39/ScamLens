import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:scamlens/components/risk_traffic_light.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/usescases/get_profile_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/login_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/sign_out_usecase.dart';
import 'package:scamlens/features/home/ui/bloc/profile_bloc.dart';
import 'package:scamlens/features/home/ui/home_screen.dart';
import 'package:scamlens/features/login/ui/bloc/login_bloc.dart';
import 'package:scamlens/features/login/ui/screens/login_screen.dart';
import 'package:scamlens/features/scanner/ui/bloc/scanner_bloc.dart';
import 'package:scamlens/features/scanner/ui/screens/scanner_screen.dart';
import 'package:scamlens/features/smishing/ui/bloc/smishing_bloc.dart';
import 'package:scamlens/features/smishing/ui/screens/smishing_screen.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_evidence_repository.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_repository.dart';
import 'package:scamlens/features/threat_report/domain/usecases/get_my_reports_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/send_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';
import 'package:scamlens/features/threat_report/ui/bloc/threat_report_bloc.dart';
import 'package:scamlens/features/threat_report/ui/screens/my_threat_reports_screen.dart';
import 'package:scamlens/features/threat_report/ui/screens/threat_report_screen.dart';
import 'package:scamlens/features/threat_report/ui/widgets/report_threat_button.dart';
import 'package:scamlens/shared/analysis_progress/domain/analysis_progress.dart';
import 'package:scamlens/shared/ioc_verification/domain/entities/indicator_of_compromise.dart';
import 'package:scamlens/shared/ioc_verification/domain/entities/ioc_check_result.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_expansion_result.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_processing_result.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';
import 'package:scamlens/shared/url_processing/domain/usecases/process_url_usecase.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/theme/app_theme.dart';

import '../../../../us08/risk_fixture.dart';

void main() {
  late List<ThreatReportBloc> instances;
  late RiskFixture risk;
  late _Reports repository;

  setUp(() {
    instances = [];
    risk = RiskFixture();
    repository = _Reports();
  });

  ThreatReportBloc createBloc() {
    final bloc = ThreatReportBloc(
      sendThreatReportUseCase: SendThreatReportUseCase(
        submit: SubmitThreatReportUseCase(
          repository: repository,
        ),
        upload: const UploadThreatReportEvidenceUseCase(repository: _UnusedStorage()),
      ),
      getMyReportsUseCase: GetMyReportsUseCase(repository),
    );
    instances.add(bloc);
    return bloc;
  }

  Future<void> open(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(900, 1900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      RepositoryProvider<ThreatReportBlocFactory>.value(
        value: createBloc,
        child: BlocProvider(
          create: (_) => LoginBloc(loginUseCase: _Login()),
          child: MaterialApp(theme: buildTheme(), home: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  List<String> formValues(WidgetTester tester) => tester
      .widgetList<TextField>(
        find.descendant(
          of: find.byType(ThreatReportScreen),
          matching: find.byType(TextField),
        ),
      )
      .map((field) => field.controller!.text)
      .toList();

  Future<ScannerBloc> openScanner(
    WidgetTester tester,
    String content, {
    ProcessUrlUseCase? processor,
  }) async {
    final camera = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = _Camera();
    addTearDown(() => MobileScannerPlatform.instance = camera);
    final bloc = ScannerBloc(
      processUrlUseCase: processor ?? risk.processor,
      evaluateUrlRiskUseCase: risk.evaluator,
    );
    addTearDown(bloc.close);
    await open(
      tester,
      BlocProvider.value(value: bloc, child: const ScannerScreen()),
    );
    bloc.add(QRCodeScannedEvent(rawValue: content));
    await tester.pumpAndSettle();
    return bloc;
  }

  testWidgets(
    'Home opens the inbox and a blank form with independent route blocs',
    (tester) async {
      final profile = Profile(
        id: 'owner',
        name: 'Test',
        lastName: 'User',
        email: 'owner@example.com',
        active: true,
        createdIn: DateTime.utc(2026),
      );
      await open(
        tester,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<GetProfileUseCase>.value(value: _GetProfile()),
            RepositoryProvider<SignOutUseCase>.value(value: _SignOut()),
          ],
          child: HomeScreen(initialProfile: profile),
        ),
      );
      expect(instances, isEmpty);
      await tap(tester, find.text('Community Reports'));
      expect(find.byType(MyThreatReportsScreen), findsOneWidget);
      expect(repository.loads, 1);
      final inbox = instances.single;
      await tap(tester, find.text('New report'));
      expect(formValues(tester), ['', '']);
      final form = instances.last;
      expect(form, isNot(same(inbox)));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(form.isClosed, isTrue);
      expect(inbox.isClosed, isFalse);
      expect(repository.loads, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(inbox.isClosed, isTrue);
      final profileBloc = tester
          .element(find.text('Community Reports'))
          .read<ProfileBloc>();
      await tap(tester, find.text('Community Reports'));
      await tap(tester, find.text('New report'));
      profileBloc.add(SignOutRequestedEvent());
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Community Reports'), findsNothing);
      expect(instances.every((bloc) => bloc.isClosed), isTrue);
      expect(repository.submissions, 0);
    },
  );

  for (final expansion in [
    UrlExpansionResult(
      status: UrlExpansionStatus.timeout,
      announcedDestination: 'https://unverified.example/private',
    ),
    UrlExpansionResult(
      status: UrlExpansionStatus.resolved,
      verifiedDestination: 'https://verified.example/path',
      redirectCount: 1,
      lastHttpStatus: 200,
    ),
  ]) {
    testWidgets(
      'QR reports the original shortener with ${expansion.status.name}',
      (tester) async {
        const source = 'https://BIT.LY/Original';
        risk.expander.result = expansion;
        final bloc = await openScanner(tester, source);
        final result = bloc.state as ScannerSuccessState;

        final action = find.widgetWithText(OutlinedButton, 'Report Threat');
        await tester.ensureVisible(action);
        final report = tester.widget<OutlinedButton>(action).onPressed!;
        report();
        report();
        await tester.pumpAndSettle();
        expect(instances, hasLength(1));
        expect(formValues(tester), [source, '']);
        expect(
          tester.widgetList<TextField>(find.byType(TextField)).first.enabled,
          isTrue,
        );
        expect(repository.submissions, 0);
        expect(risk.expander.calls, 1);
        expect(risk.processor.calls, 1);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(instances.single.isClosed, isTrue);
        expect(bloc.state, same(result));
        expect(find.text('Report Threat'), findsOneWidget);
      },
    );
  }

  testWidgets('QR text has no report action or report bloc', (tester) async {
    await openScanner(tester, 'WIFI:S:Example;;');
    expect(find.text('DETECTED TEXT'), findsOneWidget);
    expect(find.text('Report Threat'), findsNothing);
    expect(instances, isEmpty);
  });

  testWidgets(
    'confirmed QR IOC remains blocked while its URL can be reported',
    (tester) async {
      const url = 'https://confirmed.example/phishing';
      final ioc = IndicatorOfCompromise(
        id: 'fixture',
        type: IocType.url,
        value: url,
        attackType: 'PHISHING',
        detectionSource: 'COMMUNITY',
        active: true,
        createdIn: DateTime.utc(2026),
      );
      final bloc = await openScanner(
        tester,
        url,
        processor: _ConfirmedProcessor(ioc, risk.expander),
      );
      final before = bloc.state as ScannerSuccessState;
      expect(before.riskEvaluation.level, RiskLevel.red);
      expect(find.text('Threat detected'), findsOneWidget);
      expect(find.text('This link matches a known threat.'), findsOneWidget);
      expect(find.text('Link blocked'), findsOneWidget);
      expect(find.text('Open link'), findsNothing);
      await tap(tester, find.text('Report Threat'));
      expect(formValues(tester), [url, '']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(bloc.state, same(before));
      expect(find.text('Threat detected'), findsOneWidget);
      expect(find.text('Link blocked'), findsOneWidget);
      expect(find.text('Open link'), findsNothing);
      expect(repository.submissions, 0);
    },
  );

  testWidgets(
    'SMS offers each distinct URL with the editable original message',
    (tester) async {
      const green = 'https://bancolombia.com';
      const yellow = 'https://bit.ly/Original';
      const sms = 'Check $green and $yellow. Repeated $green';
      final bloc = SmishingBloc(analyzeSmsUseCase: risk.sms);
      addTearDown(bloc.close);
      await open(
        tester,
        BlocProvider.value(value: bloc, child: const SmishingScreen()),
      );
      await tester.enterText(find.byType(TextField), sms);
      await tap(tester, find.text('Analyze links'));
      final before = bloc.state as SmishingSuccess;
      expect(
        tester
            .widgetList<RiskTrafficLight>(find.byType(RiskTrafficLight))
            .map((widget) => widget.evaluation.level),
        [RiskLevel.green, RiskLevel.yellow, RiskLevel.green],
      );
      final actions = find.byType(ReportThreatButton);
      expect(actions, findsNWidgets(2));
      for (final (index, url) in [green, yellow].indexed) {
        await tap(tester, actions.at(index));
        expect(formValues(tester), [url, sms]);
        await tester.enterText(find.byType(TextField).last, '');
        expect(formValues(tester), [url, '']);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(instances.last.isClosed, isTrue);
        expect(bloc.state, same(before));
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          sms,
        );
      }
      expect(risk.processor.calls, 2);
      expect(risk.expander.calls, 1);
      expect(repository.submissions, 0);
    },
  );

  testWidgets('SMS without URLs does not offer a report', (tester) async {
    final bloc = SmishingBloc(analyzeSmsUseCase: risk.sms);
    addTearDown(bloc.close);
    await open(
      tester,
      BlocProvider.value(value: bloc, child: const SmishingScreen()),
    );
    await tester.enterText(find.byType(TextField), 'No links here.');
    await tap(tester, find.text('Analyze links'));
    expect(find.text('No links were found in this SMS.'), findsOneWidget);
    expect(find.text('Report Threat'), findsNothing);
    expect(instances, isEmpty);
  });
}

class _GetProfile implements GetProfileUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Login implements LoginUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignOut implements SignOutUseCase {
  @override
  Future<void> call() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reports implements ThreatReportRepository {
  int loads = 0;
  int submissions = 0;

  @override
  Future<List<ThreatReport>> getMyReports() async {
    loads++;
    return [];
  }

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    submissions++;
    throw StateError('Navigation must not submit reports');
  }
}

class _UnusedStorage implements ThreatReportEvidenceRepository {
  const _UnusedStorage();

  @override
  Future<String> upload({required Uint8List bytes, required String mimeType}) =>
      throw StateError('Navigation must not upload evidence');
}

class _ConfirmedProcessor extends ProcessUrlUseCase {
  final IndicatorOfCompromise ioc;

  _ConfirmedProcessor(this.ioc, TestExpander expander)
    : super(normalizer: UrlNormalizer(), expander: expander);

  @override
  Future<UrlProcessingResult> call(
    String content, {
    AnalysisProgressCallback? onProgress,
  }) async => UrlProcessingResult(
    contentRaw: content,
    normalizedUrl: content,
    isUrl: true,
    wasShortened: false,
    iocCheck: IocCheckResult(
      status: IocCheckStatus.matched,
      sourceAvailability: IocSourceAvailability.available,
      matchedCandidate: content,
      matchedIoc: ioc,
    ),
  );
}

class _Camera extends MobileScannerPlatform {
  @override
  Stream<BarcodeCapture?> get barcodesStream => const Stream.empty();
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() => const SizedBox.expand();
  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async =>
      const MobileScannerViewAttributes(
        cameraDirection: CameraFacing.back,
        currentTorchMode: TorchState.off,
        size: Size(640, 480),
        numberOfCameras: 1,
      );
  @override
  Future<void> stop() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> updateScanWindow(Rect? window) async {}
}
