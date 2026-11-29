import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scamlens/components/analysis_progress_view.dart';
import 'package:scamlens/features/threat_report/ui/widgets/report_threat_button.dart';
import 'package:scamlens/shared/analysis_progress/domain/analysis_progress.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_expansion_result.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:scamlens/components/risk_traffic_light.dart';
import 'package:scamlens/features/scanner/ui/bloc/scanner_bloc.dart';
import 'package:scamlens/features/scanner/ui/screens/scanner_screen.dart';
import 'package:scamlens/features/smishing/domain/services/sms_url_extractor.dart';
import 'package:scamlens/features/smishing/domain/usecases/analyze_sms_usecase.dart';
import 'package:scamlens/features/smishing/ui/bloc/smishing_bloc.dart';
import 'package:scamlens/features/smishing/ui/screens/smishing_screen.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/theme/app_theme.dart';

import 'risk_fixture.dart';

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

class _FailingExtractor extends SmsUrlExtractor {
  @override
  List<String> extract(String text) => throw StateError('Extraction failed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  void size(WidgetTester tester, Size dimensions) {
    tester.view.physicalSize = dimensions;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'progress component counts real observations and omits inapplicable checks',
    (tester) async {
      final progress = AnalysisProgressSnapshot([
        const AnalysisProgress(
          AnalysisStage.normalizeUrl,
          AnalysisStageStatus.completed,
        ),
        const AnalysisProgress(
          AnalysisStage.expandShortener,
          AnalysisStageStatus.skipped,
          reason: AnalysisProgressReason.notApplicable,
        ),
        const AnalysisProgress(
          AnalysisStage.brandCheck,
          AnalysisStageStatus.skipped,
          reason: AnalysisProgressReason.notConfigured,
        ),
        const AnalysisProgress(
          AnalysisStage.iocCheck,
          AnalysisStageStatus.unavailable,
          reason: AnalysisProgressReason.catalogUnavailable,
        ),
        const AnalysisProgress(
          AnalysisStage.evaluateRisk,
          AnalysisStageStatus.active,
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalysisProgressView(
              title: 'Analyzing QR code',
              progress: progress,
            ),
          ),
        ),
      );
      expect(find.text('Evaluating risk'), findsOneWidget);
      expect(find.text('Step 2 of 2'), findsOneWidget);
      expect(find.text('Checking redirects'), findsNothing);
      expect(find.text('Checking threat indicators'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.5,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'QR shows pending expansion, then warns when the destination is unverified',
    (tester) async {
      size(tester, const Size(900, 1800));
      final original = MobileScannerPlatform.instance;
      MobileScannerPlatform.instance = _Camera();
      addTearDown(() => MobileScannerPlatform.instance = original);
      final fixture = RiskFixture();
      final pending = Completer<UrlExpansionResult>();
      fixture.expander.pending = pending.future;
      final bloc = ScannerBloc(
        processUrlUseCase: fixture.processor,
        evaluateUrlRiskUseCase: fixture.evaluator,
      );
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: BlocProvider.value(value: bloc, child: const ScannerScreen()),
        ),
      );
      bloc.add(QRCodeScannedEvent(rawValue: 'https://bit.ly/a'));
      await tester.pump();
      expect(find.text('Analyzing QR code'), findsOneWidget);
      expect(find.text('Checking QR content'), findsOneWidget);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.text('Checking QR content'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Checking redirects'), findsOneWidget);
      expect(find.text('Step 2 of 2'), findsOneWidget);
      expect(find.byType(RiskTrafficLight), findsNothing);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Checking redirects'), findsOneWidget);
      expect(find.byType(RiskTrafficLight), findsNothing);
      pending.complete(
        UrlExpansionResult(status: UrlExpansionStatus.unsupportedPlatform),
      );
      await tester.pump();
      expect(bloc.state, isA<ScannerSuccessState>());
      expect(find.text('Checking for impersonation'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Evaluating risk'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Preparing result'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester
            .widget<RiskTrafficLight>(find.byType(RiskTrafficLight))
            .evaluation
            .level,
        RiskLevel.yellow,
      );
      final progress = (bloc.state as ScannerSuccessState).progress;
      expect(
        progress.stages
            .firstWhere((e) => e.stage == AnalysisStage.expandShortener)
            .status,
        AnalysisStageStatus.unavailable,
      );
      expect(find.byType(AnalysisProgressView), findsNothing);
      expect(find.text('Analysis stages'), findsNothing);
      expect(find.text('Processing details'), findsNothing);
      expect(
        find.text('The final destination could not be verified.'),
        findsOneWidget,
      );
      expect(find.byType(ReportThreatButton), findsOneWidget);
      expect(fixture.expander.calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SMS progress counts unique links and preserves independent final traffic lights',
    (tester) async {
      size(tester, const Size(1000, 2400));
      final fixture = RiskFixture();
      final pending = Completer<UrlExpansionResult>();
      fixture.expander.pending = pending.future;
      final bloc = SmishingBloc(analyzeSmsUseCase: fixture.sms);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: BlocProvider.value(value: bloc, child: const SmishingScreen()),
        ),
      );
      await tester.enterText(
        find.byType(TextField),
        'https://bancolombia.com https://bit.ly/a https://bancolombia.com',
      );
      await tester.tap(find.text('Analyze links'));
      await tester.pump();
      expect(find.text('Analyzing message'), findsOneWidget);
      expect(find.text('Detecting links'), findsOneWidget);
      pending.complete(UrlExpansionResult(status: UrlExpansionStatus.timeout));
      await tester.pump();
      expect(bloc.state, isA<SmishingSuccess>());
      final stages = [
        ('Detecting links', null),
        ('Processing URL', 1),
        ('Checking for impersonation', 1),
        ('Evaluating risk', 1),
        ('Processing URL', 2),
        ('Checking redirects', 2),
        ('Checking for impersonation', 2),
        ('Evaluating risk', 2),
        ('Preparing result', null),
      ];
      for (final (index, (label, link)) in stages.indexed) {
        expect(find.text(label), findsOneWidget);
        expect(
          find.text('Step ${index + 1} of ${stages.length}'),
          findsOneWidget,
        );
        if (link != null) {
          expect(find.text('Unique link $link of 2'), findsOneWidget);
        }
        expect(find.byType(RiskTrafficLight), findsNothing);
        await tester.pump(const Duration(milliseconds: 499));
        expect(find.text(label), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(
        tester
            .widgetList<RiskTrafficLight>(find.byType(RiskTrafficLight))
            .map((w) => w.evaluation.level),
        [RiskLevel.green, RiskLevel.yellow, RiskLevel.green],
      );
      expect(fixture.processor.calls, 2);
      expect(fixture.expander.calls, 1);
      expect(fixture.evaluator.inputs.length, 2);
      expect(find.byType(AnalysisProgressView), findsNothing);
      expect(find.text('Analysis stages'), findsNothing);
      expect(find.text('Processing details'), findsNothing);
      expect(find.byType(ReportThreatButton), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
  for (final qr in [true, false]) {
    for (final finishBeforeLeaving in [true, false]) {
      testWidgets('${qr ? 'QR' : 'SMS'} can leave during '
          '${finishBeforeLeaving ? 'completion' : 'analysis'}', (tester) async {
        size(tester, const Size(390, 700));
        final platform = MobileScannerPlatform.instance;
        MobileScannerPlatform.instance = _Camera();
        addTearDown(() => MobileScannerPlatform.instance = platform);
        final fixture = RiskFixture();
        final pending = Completer<UrlExpansionResult>();
        fixture.expander.pending = pending.future;
        final scanner = ScannerBloc(processUrlUseCase: fixture.processor);
        final smishing = SmishingBloc(analyzeSmsUseCase: fixture.sms);
        addTearDown(scanner.close);
        addTearDown(smishing.close);
        final expansion = UrlExpansionResult(
          status: UrlExpansionStatus.timeout,
        );
        addTearDown(() {
          if (!pending.isCompleted) pending.complete(expansion);
        });
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            theme: buildTheme(),
            home: const Scaffold(body: Text('Home')),
          ),
        );
        unawaited(
          navigator.currentState!.push<void>(
            MaterialPageRoute(
              builder: (_) => qr
                  ? BlocProvider.value(
                      value: scanner,
                      child: const ScannerScreen(),
                    )
                  : BlocProvider.value(
                      value: smishing,
                      child: const SmishingScreen(),
                    ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (qr) {
          scanner.add(QRCodeScannedEvent(rawValue: 'https://bit.ly/a'));
        } else {
          smishing.add(AnalyzeSmsEvent(text: 'https://bit.ly/a'));
        }
        await tester.pump();
        await tester.pump();
        expect(find.byType(AnalysisProgressView), findsOneWidget);
        if (finishBeforeLeaving) {
          pending.complete(expansion);
          await tester.pump();
          expect(find.byType(AnalysisProgressView), findsOneWidget);
          expect(find.byType(RiskTrafficLight), findsNothing);
        }
        navigator.currentState!.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        expect(find.byType(AnalysisProgressView), findsNothing);
        expect(find.text('Home'), findsOneWidget);
        if (!finishBeforeLeaving) pending.complete(expansion);
        await tester.pump(const Duration(seconds: 2));
        expect(find.byType(RiskTrafficLight), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('resetting SMS during completion starts a fresh visual window', (
    tester,
  ) async {
    size(tester, const Size(390, 900));
    final fixture = RiskFixture();
    final bloc = SmishingBloc(analyzeSmsUseCase: fixture.sms);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: BlocProvider.value(value: bloc, child: const SmishingScreen()),
      ),
    );
    bloc.add(AnalyzeSmsEvent(text: 'https://bancolombia.com'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(bloc.state, isA<SmishingSuccess>());
    expect(find.byType(AnalysisProgressView), findsOneWidget);
    await tester.tap(find.text('Analyze another SMS'));
    await tester.pump();
    expect(find.byType(AnalysisProgressView), findsNothing);
    expect(find.text('Detected links: 1'), findsNothing);

    bloc.add(AnalyzeSmsEvent(text: 'A message without links'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(find.text('Detecting links'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Step 2 of 2'), findsOneWidget);
    expect(find.text('Preparing result'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AnalysisProgressView), findsNothing);
    expect(find.text('No links were found in this SMS.'), findsOneWidget);
    expect(find.text('Detected links: 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR errors bypass the minimum loading duration', (tester) async {
    final platform = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = _Camera();
    addTearDown(() => MobileScannerPlatform.instance = platform);
    final fixture = RiskFixture();
    final bloc = ScannerBloc(processUrlUseCase: fixture.processor);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(value: bloc, child: const ScannerScreen()),
      ),
    );
    bloc.add(QRCodeScannedEvent(rawValue: ' '));
    await tester.pump();
    expect(find.text('Empty or unreadable QR code'), findsOneWidget);
    expect(find.byType(AnalysisProgressView), findsNothing);
    expect(find.text('RETRY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR reset drops queued stages and ignores the old result', (
    tester,
  ) async {
    size(tester, const Size(900, 1800));
    final platform = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = _Camera();
    addTearDown(() => MobileScannerPlatform.instance = platform);
    final fixture = RiskFixture();
    final pending = Completer<UrlExpansionResult>();
    fixture.expander.pending = pending.future;
    final bloc = ScannerBloc(processUrlUseCase: fixture.processor);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(value: bloc, child: const ScannerScreen()),
      ),
    );

    bloc.add(QRCodeScannedEvent(rawValue: 'https://bit.ly/a'));
    await tester.pump();
    expect(find.text('Checking QR content'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    bloc.add(ResetScannerEvent());
    await tester.pump();
    expect(find.byType(AnalysisProgressView), findsNothing);

    bloc.add(QRCodeScannedEvent(rawValue: 'plain text'));
    await tester.pump();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    pending.complete(UrlExpansionResult(status: UrlExpansionStatus.timeout));
    await tester.pump(const Duration(milliseconds: 499));
    expect(find.text('Checking QR content'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Evaluating risk'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Preparing result'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('DETECTED TEXT'), findsOneWidget);
    expect(find.text('plain text'), findsOneWidget);
    expect(find.text('INTERCEPTED LINK'), findsNothing);
  });

  testWidgets('SMS extraction errors immediately discard progress', (
    tester,
  ) async {
    final fixture = RiskFixture();
    final bloc = SmishingBloc(
      analyzeSmsUseCase: AnalyzeSmsUseCase(
        extractor: _FailingExtractor(),
        processUrlUseCase: fixture.processor,
      ),
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(value: bloc, child: const SmishingScreen()),
      ),
    );
    bloc.add(AnalyzeSmsEvent(text: 'Some text'));
    await tester.pump();
    expect(
      find.text('Could not analyze the SMS. Please try again.'),
      findsOneWidget,
    );
    expect(find.byType(AnalysisProgressView), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AnalysisProgressView), findsNothing);
  });

  for (final (url, title, icon, color, reason, recommendation) in [
    (
      'https://bancolombia.com',
      'Low risk',
      Icons.verified_user_outlined,
      AppColors.safeGreen,
      'No significant risk signals were detected.',
      'Always be careful when sharing personal information.',
    ),
    (
      'https://independent-shop.net',
      'Proceed with caution',
      Icons.warning_amber_rounded,
      AppColors.warningYellow,
      "We couldn't fully verify this link.",
      'Make sure you trust the sender before opening it.',
    ),
    (
      'https://bancol0mbia.com',
      'High risk',
      Icons.gpp_bad_outlined,
      AppColors.error,
      'This link may be impersonating a trusted website.',
      'Do not open it or share personal information.',
    ),
  ]) {
    testWidgets(
      'shared traffic light presents a brief reason and action: $title',
      (tester) async {
        size(tester, const Size(360, 1200));
        final fixture = RiskFixture();
        final risk = fixture.evaluator(await fixture.processor(url));
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: RiskTrafficLight(evaluation: risk),
              ),
            ),
          ),
        );
        expect(find.text(title), findsOneWidget);
        expect(tester.widget<Icon>(find.byIcon(icon)).color, color);
        expect(find.text(reason), findsOneWidget);
        expect(find.text(recommendation), findsOneWidget);
        expect(find.text('Threat detected'), findsNothing);
        expect(find.text('Evaluation details'), findsNothing);
        expect(find.text('Complete local checks'), findsNothing);
        expect(find.textContaining('Observed link:'), findsNothing);
        expect(find.text(url), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('red blocks injected direct navigation and keeps the warning', (
    tester,
  ) async {
    final fixture = RiskFixture();
    final risk = fixture.evaluator(
      await fixture.processor('https://bancol0mbia.com'),
    );
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RiskTrafficLight(evaluation: risk, onOpenUrl: opened.add),
          ),
        ),
      ),
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Open link'));
    expect(opened, isEmpty);
    expect(find.text('Link blocked'), findsOneWidget);
    expect(find.textContaining('edit distance'), findsNothing);
    expect(opened, isEmpty);
  });

  testWidgets('green navigation uses the evaluated URL and advises caution', (
    tester,
  ) async {
    final fixture = RiskFixture();
    const url = 'https://bancolombia.com/?id=7';
    final risk = fixture.evaluator(await fixture.processor(url));
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiskTrafficLight(evaluation: risk, onOpenUrl: opened.add),
        ),
      ),
    );
    expect(
      find.text('Always be careful when sharing personal information.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open link'));
    expect(opened, [url]);
  });

  testWidgets('uncertain shortener shows no announced target and cannot open', (
    tester,
  ) async {
    final fixture = RiskFixture();
    final risk = fixture.evaluator(await fixture.processor('https://bit.ly/a'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RiskTrafficLight(
              evaluation: risk,
              onOpenUrl: (_) => fail('Must not open'),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text('The final destination could not be verified.'),
      findsOneWidget,
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    expect(find.text('Evaluation details'), findsNothing);
    expect(find.textContaining('unconfirmed.example'), findsNothing);
  });

  for (final (url, level) in [
    ('https://bancolombia.com', RiskLevel.green),
    ('https://independent-shop.net', RiskLevel.yellow),
    ('https://bancol0mbia.com', RiskLevel.red),
    ('https://bit.ly/a', RiskLevel.yellow),
  ]) {
    testWidgets('real QR screen displays $level for $url without navigation', (
      tester,
    ) async {
      size(tester, const Size(900, 1800));
      final original = MobileScannerPlatform.instance;
      MobileScannerPlatform.instance = _Camera();
      addTearDown(() => MobileScannerPlatform.instance = original);
      final fixture = RiskFixture();
      final bloc = ScannerBloc(
        processUrlUseCase: fixture.processor,
        evaluateUrlRiskUseCase: fixture.evaluator,
      );
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: BlocProvider.value(value: bloc, child: const ScannerScreen()),
        ),
      );
      bloc.add(QRCodeScannedEvent(rawValue: url));
      await tester.pumpAndSettle();
      final light = tester.widget<RiskTrafficLight>(
        find.byType(RiskTrafficLight),
      );
      expect(light.evaluation.level, level);
      expect(light.onOpenUrl, isNull);
      expect(find.text('Open link'), findsNothing);
      if (level == RiskLevel.red) {
        expect(find.text('Link blocked'), findsOneWidget);
      }
      expect(find.text('Evaluation details'), findsNothing);
      expect(find.text(url), findsOneWidget);
      expect(find.text('Detected link'), findsOneWidget);
      expect(fixture.processor.calls, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'real SMS screen keeps distinct traffic lights for multiple URLs',
    (tester) async {
      size(tester, const Size(1000, 3000));
      final fixture = RiskFixture();
      final bloc = SmishingBloc(analyzeSmsUseCase: fixture.sms);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: BlocProvider.value(value: bloc, child: const SmishingScreen()),
        ),
      );
      await tester.enterText(
        find.byType(TextField),
        'https://bancolombia.com '
        'https://independent-shop.net https://bancol0mbia.com https://bit.ly/a',
      );
      await tester.tap(find.text('Analyze links'));
      await tester.pumpAndSettle();
      final lights = tester
          .widgetList<RiskTrafficLight>(find.byType(RiskTrafficLight))
          .toList();
      expect(lights.map((l) => l.evaluation.level), [
        RiskLevel.green,
        RiskLevel.yellow,
        RiskLevel.red,
        RiskLevel.yellow,
      ]);
      expect(lights.last.evaluation.hasUncertainty, isTrue);
      expect(find.text('Open link'), findsNothing);
      expect(find.text('Link blocked'), findsOneWidget);
      expect(find.text('Evaluation details'), findsNothing);
      expect(find.text('Detected link'), findsNWidgets(4));
      for (final (index, light) in lights.indexed) {
        expect(find.text('Link ${index + 1}'), findsOneWidget);
        expect(
          find.text(light.evaluation.evaluatedUrl ?? 'https://bit.ly/a'),
          findsOneWidget,
        );
      }
      expect(fixture.processor.calls, 4);
      expect(fixture.evaluator.inputs.length, 4);
      expect(tester.takeException(), isNull);
    },
  );
}
