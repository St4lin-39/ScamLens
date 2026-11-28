import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/components/error_message.dart';
import 'package:scamlens/components/primary_button.dart';
import 'package:scamlens/theme/app_theme.dart';

import '../../domain/entities/threat_report.dart';
import '../bloc/threat_report_bloc.dart';
import 'threat_report_screen.dart';

class MyThreatReportsScreen extends StatelessWidget {
  final ThreatReportBlocFactory createBloc;
  final bool reviewBeforeRetry;

  const MyThreatReportsScreen({
    super.key,
    required this.createBloc,
    this.reviewBeforeRetry = false,
  });

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => createBloc()..add(LoadMyThreatReportsEvent()),
    child: BlocBuilder<ThreatReportBloc, ThreatReportBlocState>(
      builder: (context, state) {
        final loading =
            state is ThreatReportInitialState ||
            state is ThreatReportLoadingState;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Community inbox'),
            actions: [
              IconButton(
                tooltip: 'Refresh reports',
                onPressed: loading ? null : () => _load(context),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!reviewBeforeRetry) ...[
                    FilledButton.icon(
                      onPressed: loading ? null : () => _newReport(context),
                      icon: const Icon(Icons.add),
                      label: const Text('New report'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Expanded(child: _buildReports(context, state)),
                  if (reviewBeforeRetry &&
                      state is ThreatReportLoadedState) ...[
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'I reviewed my reports',
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  void _load(BuildContext context) =>
      context.read<ThreatReportBloc>().add(LoadMyThreatReportsEvent());

  Future<void> _newReport(BuildContext context) async {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    var submitted = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ThreatReportScreen(
          createBloc: createBloc,
          onSubmitted: () => submitted = true,
        ),
      ),
    );
    if (context.mounted && submitted) _load(context);
  }

  Widget _buildReports(BuildContext context, ThreatReportBlocState state) {
    if (state is ThreatReportLoadErrorState) {
      return ListView(
        children: [
          ErrorMessage(
            message: state.reason == ThreatReportFailure.sessionRequired
                ? 'Sign in to view your reports.'
                : 'Could not load your reports. Try again.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Retry', onPressed: () => _load(context)),
        ],
      );
    }
    if (state is ThreatReportLoadedState) {
      if (state.reports.isEmpty) {
        return const Center(
          child: Text('You haven’t submitted any reports yet.'),
        );
      }
      return ListView.separated(
        itemCount: state.reports.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) =>
            _ThreatReportCard(report: state.reports[index]),
      );
    }
    return const Center(
      child: CircularProgressIndicator(
        color: AppColors.accentCyan,
        semanticsLabel: 'Loading reports',
      ),
    );
  }
}

class _ThreatReportCard extends StatelessWidget {
  final ThreatReport report;

  const _ThreatReportCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (report.state) {
      ThreatReportState.pending => (
        'Pending review',
        Icons.schedule,
        AppColors.warningYellow,
      ),
      ThreatReportState.approved => (
        'Approved',
        Icons.check_circle_outline,
        AppColors.safeGreen,
      ),
      ThreatReportState.rejected => (
        'Rejected',
        Icons.cancel_outlined,
        AppColors.error,
      ),
    };
    final l10n = MaterialLocalizations.of(context);
    final localDate = report.createdIn.toLocal();
    final date = l10n.formatShortDate(localDate);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(localDate),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final message = report.textMessage;

    return Card(
      color: AppColors.surface,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report.reportUrl,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '$date · $time',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(icon, color: color, size: 18),
                Text(label, style: TextStyle(color: color)),
              ],
            ),
            if (message != null && message.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            if (report.evidence != null) ...[
              const SizedBox(height: 8),
              const Text(
                'Image attached',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
