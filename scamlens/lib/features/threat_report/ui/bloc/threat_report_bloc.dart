import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/threat_report.dart';
import '../../domain/threat_report_exceptions.dart';
import '../../domain/usecases/get_my_reports_usecase.dart';
import '../../domain/usecases/send_threat_report_usecase.dart';

typedef ThreatReportBlocFactory = ThreatReportBloc Function();

abstract class ThreatReportEvent {}

class SubmitThreatReportEvent extends ThreatReportEvent {
  final String reportUrl;
  final String? textMessage;
  final Uint8List? evidenceBytes;
  final String? evidenceMimeType;

  SubmitThreatReportEvent({
    required this.reportUrl,
    this.textMessage,
    this.evidenceBytes,
    this.evidenceMimeType,
  });
}

class LoadMyThreatReportsEvent extends ThreatReportEvent {}

class ResetThreatReportEvent extends ThreatReportEvent {}

abstract class ThreatReportBlocState {}

class ThreatReportInitialState extends ThreatReportBlocState {}

class ThreatReportSubmittingState extends ThreatReportBlocState {}

class ThreatReportSubmittedState extends ThreatReportBlocState {
  final ThreatReport report;

  ThreatReportSubmittedState({required this.report});
}

class ThreatReportSubmitErrorState extends ThreatReportBlocState {
  final ThreatReportFailure reason;

  ThreatReportSubmitErrorState({required this.reason});
}

class ThreatReportLoadingState extends ThreatReportBlocState {}

class ThreatReportLoadedState extends ThreatReportBlocState {
  final List<ThreatReport> reports;

  ThreatReportLoadedState({required List<ThreatReport> reports})
    : reports = List.unmodifiable(reports);
}

class ThreatReportLoadErrorState extends ThreatReportBlocState {
  final ThreatReportFailure reason;

  ThreatReportLoadErrorState({required this.reason});
}

enum ThreatReportFailure {
  invalidReport,
  invalidEvidence,
  uploadFailed,
  submissionRejected,
  submissionOutcomeUnknown,
  loadFailed,
  sessionRequired,
}

class ThreatReportBloc extends Bloc<ThreatReportEvent, ThreatReportBlocState> {
  final SendThreatReportUseCase sendThreatReportUseCase;
  final GetMyReportsUseCase getMyReportsUseCase;
  bool _operationPending = false;

  ThreatReportBloc({
    required this.sendThreatReportUseCase,
    required this.getMyReportsUseCase,
  }) : super(ThreatReportInitialState()) {
    on<SubmitThreatReportEvent>(_onSubmit);
    on<LoadMyThreatReportsEvent>(_onLoad);
    on<ResetThreatReportEvent>((event, emit) {
      if (!_isBusy) emit(ThreatReportInitialState());
    });
  }

  bool get _isBusy =>
      state is ThreatReportSubmittingState || state is ThreatReportLoadingState;

  @override
  void add(ThreatReportEvent event) {
    if (!isClosed) {
      // Reserve the operation before the event stream delivers it. A fast
      // operation can finish before a second queued event reaches its handler.
      if (_operationPending || _isBusy) return;
      _operationPending =
          event is SubmitThreatReportEvent || event is LoadMyThreatReportsEvent;
    }
    super.add(event);
  }

  Future<void> _onSubmit(
    SubmitThreatReportEvent event,
    Emitter<ThreatReportBlocState> emit,
  ) async {
    _operationPending = false;
    if (_isBusy) return;
    emit(ThreatReportSubmittingState());

    try {
      final result = await sendThreatReportUseCase(
        reportUrl: event.reportUrl,
        textMessage: event.textMessage,
        evidenceBytes: event.evidenceBytes,
        evidenceMimeType: event.evidenceMimeType,
        isCancelled: () => emit.isDone,
      );
      if (result != null && !emit.isDone) {
        emit(ThreatReportSubmittedState(report: result));
      }
    } catch (error) {
      if (emit.isDone) return;
      final reason = switch (error) {
        ThreatReportSessionRequiredException() =>
          ThreatReportFailure.sessionRequired,
        ThreatReportPreparationFailure.invalidReport =>
          ThreatReportFailure.invalidReport,
        ThreatReportPreparationFailure.invalidEvidence =>
          ThreatReportFailure.invalidEvidence,
        ThreatReportPreparationFailure.uploadFailed =>
          ThreatReportFailure.uploadFailed,
        ThreatReportSubmissionRejected() =>
          ThreatReportFailure.submissionRejected,
        _ => ThreatReportFailure.submissionOutcomeUnknown,
      };
      emit(ThreatReportSubmitErrorState(reason: reason));
    }
  }

  Future<void> _onLoad(
    LoadMyThreatReportsEvent event,
    Emitter<ThreatReportBlocState> emit,
  ) async {
    _operationPending = false;
    if (_isBusy) return;
    emit(ThreatReportLoadingState());
    try {
      final reports = await getMyReportsUseCase();
      if (!emit.isDone) emit(ThreatReportLoadedState(reports: reports));
    } on ThreatReportSessionRequiredException {
      if (!emit.isDone) {
        emit(
          ThreatReportLoadErrorState(
            reason: ThreatReportFailure.sessionRequired,
          ),
        );
      }
    } catch (_) {
      if (!emit.isDone) {
        emit(
          ThreatReportLoadErrorState(reason: ThreatReportFailure.loadFailed),
        );
      }
    }
  }
}
