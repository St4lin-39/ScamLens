import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scamlens/components/error_message.dart';
import 'package:scamlens/features/threat_report/domain/entities/threat_report.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_evidence_repository.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_repository.dart';
import 'package:scamlens/features/threat_report/domain/threat_report_exceptions.dart';
import 'package:scamlens/features/threat_report/domain/usecases/get_my_reports_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/send_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';
import 'package:scamlens/features/threat_report/ui/bloc/threat_report_bloc.dart';
import 'package:scamlens/features/threat_report/ui/screens/my_threat_reports_screen.dart';
import 'package:scamlens/features/threat_report/ui/screens/threat_report_screen.dart';
import 'package:scamlens/theme/app_theme.dart';

const _url = 'https://example.com/';
const _message = 'Message context';
const _evidencePath = 'owner/file.jpg';
final _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0]);

void main() {
  late _Reports reports;
  late _Storage storage;
  late List<ThreatReportBloc> blocs;

  setUp(() {
    reports = _Reports();
    storage = _Storage();
    blocs = [];
  });

  ThreatReportBloc createBloc() {
    final bloc = ThreatReportBloc(
      sendThreatReportUseCase: SendThreatReportUseCase(
        submit: SubmitThreatReportUseCase(repository: reports),
        upload: UploadThreatReportEvidenceUseCase(
          repository: storage,
        ),
      ),
      getMyReportsUseCase: GetMyReportsUseCase(reports),
    );
    blocs.add(bloc);
    return bloc;
  }

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(650, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: screen));
  }

  Future<void> form(
    WidgetTester tester, {
    String? url,
    String? message,
    Future<XFile?> Function()? pick,
  }) => open(
    tester,
    ThreatReportScreen(
      createBloc: createBloc,
      initialUrl: url,
      initialMessage: message,
      pickEvidence: pick,
    ),
  );

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  TextField field(WidgetTester tester, int index) =>
      tester.widget<TextField>(find.byType(TextField).at(index));

  testWidgets('starts with empty editable fields', (tester) async {
    await form(tester);
    expect(field(tester, 0).controller!.text, isEmpty);
    expect(field(tester, 1).controller!.text, isEmpty);
    expect(field(tester, 0).enabled, isTrue);
    expect(find.text('Attach image (optional)'), findsOneWidget);
  });

  testWidgets(
    'prefills the URL and message and submits edits without evidence',
    (tester) async {
      await form(tester, url: _url, message: _message);
      expect(field(tester, 0).controller!.text, _url);
      expect(field(tester, 1).controller!.text, _message);
      await tester.enterText(
        find.byType(TextField).first,
        'https://other.example/',
      );
      await tap(tester, 'SEND REPORT');

      expect(reports.submissions, [('https://other.example/', _message, null)]);
      expect(storage.uploads, isEmpty);
      expect(find.text('Your report is pending review.'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsNothing);
    },
  );

  testWidgets(
    'attaches an image and derives MIME from its bytes at selection',
    (tester) async {
      await form(
        tester,
        url: _url,
        pick: () async =>
            XFile.fromData(_jpeg, name: 'photo.png', mimeType: 'image/png'),
      );
      await tap(tester, 'Attach image (optional)');
      expect(find.text('Image attached'), findsOneWidget);
      expect(storage.uploads, isEmpty);

      await tap(tester, 'SEND REPORT');
      expect(storage.uploads.single.$1, _jpeg);
      expect(storage.uploads.single.$2, 'image/jpeg');
      expect(reports.submissions, [(_url, null, _evidencePath)]);
    },
  );

  testWidgets(
    'keeps a selection when replacement is canceled and allows removal',
    (tester) async {
      XFile? selection;
      await form(tester, url: _url, pick: () async => selection);
      await tap(tester, 'Attach image (optional)');
      expect(find.byType(ErrorMessage), findsNothing);
      expect(find.text('Image attached'), findsNothing);

      selection = XFile.fromData(_jpeg);
      await tap(tester, 'Attach image (optional)');
      selection = null;
      await tap(tester, 'Replace image');
      expect(find.byType(ErrorMessage), findsNothing);
      expect(find.text('Image attached'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove image'));
      await tester.pumpAndSettle();
      expect(find.text('Image attached'), findsNothing);
      await tap(tester, 'SEND REPORT');
      expect(storage.uploads, isEmpty);
      expect(reports.submissions, [(_url, null, null)]);
    },
  );

  testWidgets('replaces the selected bytes with a new PNG', (tester) async {
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ]);
    XFile? selection = XFile.fromData(_jpeg);
    await form(tester, url: _url, pick: () async => selection);
    await tap(tester, 'Attach image (optional)');
    selection = XFile.fromData(png);
    await tap(tester, 'Replace image');
    await tap(tester, 'SEND REPORT');

    expect(storage.uploads.single.$1, png);
    expect(storage.uploads.single.$2, 'image/png');
  });

  testWidgets('checks file length before reading an oversized image', (
    tester,
  ) async {
    final file = _OversizedFile();
    await form(tester, pick: () async => file);
    await tap(tester, 'Attach image (optional)');

    expect(file.reads, 0);
    expect(
      find.text('Choose an image that is 5 MB or smaller.'),
      findsOneWidget,
    );
    expect(find.text('Image attached'), findsNothing);
  });

  testWidgets('reports unsupported formats and file-reading failures', (
    tester,
  ) async {
    XFile selection = XFile.fromData(Uint8List.fromList([0, 1, 2]));
    await form(tester, pick: () async => selection);
    await tap(tester, 'Attach image (optional)');
    expect(find.text('Choose a JPEG or PNG image.'), findsOneWidget);

    selection = _UnreadableFile();
    await tap(tester, 'Attach image (optional)');
    expect(
      find.text('Could not select or read the image. Try again.'),
      findsOneWidget,
    );
    expect(find.text('Image attached'), findsNothing);
  });

  testWidgets('locks the form and shows progress during submission', (
    tester,
  ) async {
    final pending = reports.pendingSubmit = Completer<ThreatReport>();
    await form(tester, url: _url);
    await tester.tap(find.text('SEND REPORT'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('SEND REPORT'), findsNothing);
    expect(field(tester, 0).enabled, isFalse);
    expect(field(tester, 1).enabled, isFalse);
    expect(reports.submissions, hasLength(1));

    pending.complete(_report());
    await tester.pumpAndSettle();
    expect(find.text('Your report is pending review.'), findsOneWidget);
  });

  testWidgets('shows the domain validation error and keeps the input', (
    tester,
  ) async {
    await form(
      tester,
      url: 'invalid URL',
      message: _message,
      pick: () async => XFile.fromData(_jpeg),
    );
    await tap(tester, 'Attach image (optional)');
    await tap(tester, 'SEND REPORT');
    expect(find.textContaining('Enter a valid web URL'), findsOneWidget);
    expect(field(tester, 0).controller!.text, 'invalid URL');
    expect(field(tester, 1).controller!.text, _message);
    expect(find.text('Image attached'), findsOneWidget);
    expect(storage.uploads, isEmpty);
    expect(reports.submissions, isEmpty);
  });

  testWidgets('shows the upload failure without sending or clearing the form', (
    tester,
  ) async {
    storage.error = StateError('Private storage response');
    await form(
      tester,
      url: _url,
      message: _message,
      pick: () async => XFile.fromData(_jpeg),
    );
    await tap(tester, 'Attach image (optional)');
    await tap(tester, 'SEND REPORT');
    expect(
      find.text('Could not upload the image. Your report was not sent.'),
      findsOneWidget,
    );
    expect(find.textContaining('Private storage response'), findsNothing);
    expect(field(tester, 0).controller!.text, _url);
    expect(field(tester, 1).controller!.text, _message);
    expect(find.text('Image attached'), findsOneWidget);
    expect(reports.submissions, isEmpty);
  });

  testWidgets(
    'requires the user to load and acknowledge reports after an uncertain result',
    (tester) async {
      reports.submitError = TimeoutException('Private insert response');
      reports.loadError = StateError('Could not reach server');
      await form(
        tester,
        url: _url,
        message: _message,
        pick: () async => XFile.fromData(_jpeg),
      );
      await tap(tester, 'Attach image (optional)');
      await tap(tester, 'SEND REPORT');
      expect(
        find.textContaining('Your report may have been saved'),
        findsOneWidget,
      );
      expect(find.textContaining('Private insert response'), findsNothing);
      final disabled = find.widgetWithText(FilledButton, 'SEND REPORT');
      expect(tester.widget<FilledButton>(disabled).onPressed, isNull);

      await tap(tester, 'Review my reports');
      expect(find.text('Community inbox'), findsOneWidget);
      expect(find.text('I REVIEWED MY REPORTS'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(disabled).onPressed, isNull);
      expect(blocs[1].isClosed, isTrue);

      reports.loadError = null;
      await tap(tester, 'Review my reports');
      await tap(tester, 'I REVIEWED MY REPORTS');
      expect(
        find.widgetWithText(ElevatedButton, 'SEND REPORT'),
        findsOneWidget,
      );
      expect(find.textContaining('may create a duplicate'), findsOneWidget);
      expect(field(tester, 0).controller!.text, _url);
      expect(field(tester, 1).controller!.text, _message);
      expect(find.text('Image attached'), findsOneWidget);
      expect(reports.submissions, hasLength(1));
      expect(storage.uploads, hasLength(1));
      expect(blocs[2].isClosed, isTrue);
    },
  );

  testWidgets(
    'shows inbox loading, then the empty state and supports refresh',
    (tester) async {
      final pending = reports.pendingLoad = Completer<List<ThreatReport>>();
      await open(tester, MyThreatReportsScreen(createBloc: createBloc));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Refresh reports',
              ),
            )
            .onPressed,
        isNull,
      );

      pending.complete([]);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('haven’t submitted any reports'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Refresh reports'));
      await tester.pumpAndSettle();
      expect(reports.loads, 2);
    },
  );

  testWidgets('renders all report states in Data order with local dates', (
    tester,
  ) async {
    reports.result = [
      _report(
        url: 'https://rejected.example/',
        state: ThreatReportState.rejected,
      ),
      _report(
        url: 'https://pending.example/',
        message: _message,
        evidence: _evidencePath,
      ),
      _report(
        url: 'https://approved.example/',
        state: ThreatReportState.approved,
      ),
    ];
    await open(tester, MyThreatReportsScreen(createBloc: createBloc));
    await tester.pumpAndSettle();
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Pending review'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text(_message), findsOneWidget);
    expect(find.text('Image attached'), findsOneWidget);
    expect(find.text(_evidencePath), findsNothing);
    final labels = [
      find.text('https://rejected.example/'),
      find.text('https://pending.example/'),
      find.text('https://approved.example/'),
    ];
    final positions = labels
        .map((label) => tester.getTopLeft(label).dy)
        .toList();
    expect(positions, orderedEquals([...positions]..sort()));
    await tester.tap(labels[0]);
    await tester.pumpAndSettle();
    expect(find.text('Community inbox'), findsOneWidget);
    final context = tester.element(labels[0]);
    final l10n = MaterialLocalizations.of(context);
    final local = reports.result.first.createdIn.toLocal();
    final date = l10n.formatShortDate(local);
    final time = l10n.formatTimeOfDay(TimeOfDay.fromDateTime(local));
    expect(find.text('$date · $time'), findsNWidgets(3));
  });

  testWidgets('shows an inbox error and can retry the query', (tester) async {
    reports.loadError = const ThreatReportSessionRequiredException();
    await open(tester, MyThreatReportsScreen(createBloc: createBloc));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to view your reports.'), findsOneWidget);
    reports.loadError = null;
    await tap(tester, 'RETRY');
    expect(reports.loads, 2);
    expect(
      find.textContaining('haven’t submitted any reports'),
      findsOneWidget,
    );
  });

  testWidgets('refreshes the inbox on return from a successful submission', (
    tester,
  ) async {
    await open(tester, MyThreatReportsScreen(createBloc: createBloc));
    await tester.pumpAndSettle();
    await tap(tester, 'New report');
    await tester.enterText(find.byType(TextField).first, _url);
    await tap(tester, 'SEND REPORT');
    expect(find.text('Your report is pending review.'), findsOneWidget);
    expect(reports.loads, 1);
    expect(blocs, hasLength(2));
    expect(blocs[0], isNot(same(blocs[1])));

    await tap(tester, 'DONE');
    expect(find.text('Community inbox'), findsOneWidget);
    expect(find.text(_url), findsOneWidget);
    expect(reports.loads, 2);
    expect(blocs[0].isClosed, isFalse);
    expect(blocs[1].isClosed, isTrue);
  });
}

ThreatReport _report({
  String url = _url,
  ThreatReportState state = ThreatReportState.pending,
  String? message,
  String? evidence,
}) => ThreatReport(
  id: url,
  reportingUserId: 'owner',
  reportUrl: url,
  textMessage: message,
  evidence: evidence,
  state: state,
  createdIn: DateTime.utc(2026, 11, 28, 22, 30),
);

class _Reports implements ThreatReportRepository {
  final submissions = <(String, String?, String?)>[];
  int loads = 0;
  Object? submitError;
  Object? loadError;
  Completer<ThreatReport>? pendingSubmit;
  Completer<List<ThreatReport>>? pendingLoad;
  List<ThreatReport> result = [];

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    submissions.add((reportUrl, textMessage, evidence));
    if (submitError case final error?) throw error;
    if (pendingSubmit case final pending?) return pending.future;
    final report = _report(
      url: reportUrl,
      message: textMessage,
      evidence: evidence,
    );
    result = [report, ...result];
    return report;
  }

  @override
  Future<List<ThreatReport>> getMyReports() async {
    loads++;
    if (loadError case final error?) throw error;
    if (pendingLoad case final pending?) return pending.future;
    return result;
  }
}

class _Storage implements ThreatReportEvidenceRepository {
  final uploads = <(Uint8List, String)>[];
  Object? error;

  @override
  Future<String> upload({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    uploads.add((bytes, mimeType));
    if (error case final failure?) throw failure;
    return _evidencePath;
  }
}

class _OversizedFile extends XFile {
  _OversizedFile() : super('unused');

  int reads = 0;

  @override
  Future<int> length() async => 5242881;

  @override
  Future<Uint8List> readAsBytes() async {
    reads++;
    throw StateError('Oversized image was read');
  }
}

class _UnreadableFile extends XFile {
  _UnreadableFile() : super('unused');

  @override
  Future<int> length() async => 8;

  @override
  Future<Uint8List> readAsBytes() async => throw StateError('Cannot read file');
}
