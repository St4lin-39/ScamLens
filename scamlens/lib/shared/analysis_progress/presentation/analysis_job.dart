import '../domain/analysis_progress.dart';

bool isVisibleAnalysisStage(AnalysisProgress event) =>
    event.status != AnalysisStageStatus.skipped &&
    event.status != AnalysisStageStatus.unavailable;

/// Preserves presentation order even when an observer attaches mid-analysis.
class ObservedAnalysisProgress extends AnalysisProgressSnapshot {
  final List<AnalysisProgress> visibleStages;

  ObservedAnalysisProgress(
    super.stages,
    Iterable<AnalysisProgress> visibleStages,
  ) : visibleStages = List.unmodifiable(visibleStages);
}

/// One pending computation, with replay when a newer request reattaches to it.
/// No Flutter/BLoC dependency; the owner decides whether a listener is current.
class AnalysisJob<T> {
  late final Future<T> future;
  AnalysisProgressSnapshot snapshot = const AnalysisProgressSnapshot.empty();
  final _visibleStages = <(AnalysisStage, int?), AnalysisProgress>{};
  void Function(AnalysisProgressSnapshot)? _listener;
  bool _disposed = false;

  AnalysisJob(Future<T> Function(AnalysisProgressCallback) action) {
    future = Future<T>.sync(() => action(report));
  }

  void report(AnalysisProgress event) {
    if (_disposed) return;
    if (isVisibleAnalysisStage(event)) {
      _visibleStages.putIfAbsent((event.stage, event.linkIndex), () => event);
    }
    snapshot = ObservedAnalysisProgress(
      snapshot.add(event).stages,
      _visibleStages.values,
    );
    _listener?.call(snapshot);
  }

  void observe(void Function(AnalysisProgressSnapshot) listener) {
    if (_disposed) return;
    _listener = listener;
    if (snapshot.stages.isNotEmpty) listener(snapshot);
  }

  void detach(void Function(AnalysisProgressSnapshot) listener) {
    if (identical(_listener, listener)) _listener = null;
  }

  void dispose() {
    _disposed = true;
    _listener = null;
    _visibleStages.clear();
  }
}
