import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../shared/analysis_progress/domain/analysis_progress.dart';
import '../shared/analysis_progress/presentation/analysis_job.dart';
import '../theme/app_theme.dart';

const analysisStageMinimumDuration = Duration(milliseconds: 500);

/// Presents each observed stage in arrival order while the bloc keeps working.
class AnalysisProgressBuilder<B extends StateStreamable<S>, S>
    extends StatefulWidget {
  final String title;
  final AnalysisProgressSnapshot? Function(S) runningProgress;
  final AnalysisProgressSnapshot? Function(S) successProgress;
  final Widget Function(BuildContext, S, Widget?) builder;

  const AnalysisProgressBuilder({
    super.key,
    required this.title,
    required this.runningProgress,
    required this.successProgress,
    required this.builder,
  });

  @override
  State<AnalysisProgressBuilder<B, S>> createState() =>
      _AnalysisProgressBuilderState<B, S>();
}

class _AnalysisProgressBuilderState<B extends StateStreamable<S>, S>
    extends State<AnalysisProgressBuilder<B, S>> {
  final _stages = <AnalysisProgress>[];
  final _seen = <(AnalysisStage, int?)>{};
  int _current = -1;
  int _revision = 0;
  Timer? _minimum;
  bool _holdingStage = false;
  bool _succeeded = false;

  @override
  void initState() {
    super.initState();
    _observe(context.read<B>().state);
  }

  void _clear() {
    _revision++;
    _minimum?.cancel();
    _minimum = null;
    _holdingStage = false;
    _succeeded = false;
    _current = -1;
    _stages.clear();
    _seen.clear();
  }

  void _observe(S state) {
    final running = widget.runningProgress(state);
    final success = widget.successProgress(state);
    if (running?.stages.isEmpty == true ||
        (running == null && success == null)) {
      _clear();
    }
    _succeeded = success != null;
    final progress = running ?? success;
    if (progress == null) return;
    final stages = progress is ObservedAnalysisProgress
        ? progress.visibleStages
        : progress.stages.where(isVisibleAnalysisStage);
    for (final event in stages) {
      if (_seen.add((event.stage, event.linkIndex))) {
        _stages.add(event);
      }
    }
    _advance();
  }

  void _advance() {
    if (_holdingStage || _current + 1 >= _stages.length) return;
    _current++;
    _holdingStage = true;
    final revision = _revision;
    // Start the minimum after the frame that first renders this stage.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      _minimum = Timer(analysisStageMinimumDuration, () {
        setState(() {
          _minimum = null;
          _holdingStage = false;
          _advance();
        });
      });
    });
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<B, S>(
      listener: (_, state) => _observe(state),
      builder: (context, state) {
        final showProgress =
            widget.runningProgress(state) != null ||
            (_succeeded && _holdingStage);
        return widget.builder(
          context,
          state,
          showProgress
              ? AnalysisProgressView(
                  title: widget.title,
                  progress: AnalysisProgressSnapshot(_stages),
                  currentStepIndex: _current,
                )
              : null,
        );
      },
    );
  }
}

class AnalysisProgressView extends StatelessWidget {
  final String title;
  final AnalysisProgressSnapshot progress;
  final int? currentStepIndex;

  const AnalysisProgressView({
    super.key,
    required this.title,
    required this.progress,
    this.currentStepIndex,
  });

  static String _label(AnalysisStage stage, {required bool sms}) =>
      switch (stage) {
        AnalysisStage.extractLinks => 'Detecting links',
        AnalysisStage.normalizeUrl =>
          sms ? 'Processing URL' : 'Checking QR content',
        AnalysisStage.expandShortener => 'Checking redirects',
        AnalysisStage.brandCheck => 'Checking for impersonation',
        AnalysisStage.iocCheck => 'Checking threat indicators',
        AnalysisStage.evaluateRisk => 'Evaluating risk',
        AnalysisStage.prepareResult => 'Preparing result',
      };

  @override
  Widget build(BuildContext context) {
    final steps = [
      for (final event in progress.stages)
        if (isVisibleAnalysisStage(event)) event,
    ];
    final sms = steps.any((event) => event.stage == AnalysisStage.extractLinks);
    final current = currentStepIndex ?? steps.length - 1;
    final stage = current < 0 ? null : steps[current];
    final fraction = current < 0 ? null : current / steps.length;
    final theme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 48,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.accentCyan,
                    backgroundColor: AppColors.border,
                    strokeCap: StrokeCap.round,
                  ),
                  Icon(
                    Icons.shield_outlined,
                    color: AppColors.primary,
                    size: 22,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(title, style: theme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  if (current >= 0)
                    Text(
                      'Step ${current + 1} of ${steps.length}',
                      style: const TextStyle(color: AppColors.accentCyan),
                    ),
                  Text(
                    stage == null
                        ? 'Starting analysis'
                        : _label(stage.stage, sms: sms),
                    textAlign: TextAlign.center,
                  ),
                  if (stage?.linkIndex case final link?)
                    Text(
                      'Unique link $link of ${stage!.linkTotal}',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (fraction != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: fraction,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
                color: AppColors.primary,
                backgroundColor: AppColors.border,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Please wait while we check for potential threats.',
              textAlign: TextAlign.center,
              style: theme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
