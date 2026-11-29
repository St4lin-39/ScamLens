import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/components/error_message.dart';
import 'package:scamlens/components/primary_button.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/theme/app_theme.dart';

import '../../domain/entities/scan_history_entry.dart';
import '../bloc/history_bloc.dart';
import 'scan_history_detail_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  Future<void> _confirmClearHistory(BuildContext context) async {
    final bloc = context.read<HistoryBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Clear scan history?'),
        content: const Text(
          'This action will remove your recorded scans from this device and your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      bloc.add(ClearScanHistoryEvent());
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HistoryBloc, HistoryState>(
      builder: (context, state) {
        final hasEntries =
            state is HistoryLoadedState && state.allEntries.isNotEmpty;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: const Text('Scan History'),
            actions: [
              IconButton(
                icon: const Icon(Icons.delete_sweep_outlined),
                tooltip: 'Clear history',
                onPressed: hasEntries && !state.isClearing
                    ? () => _confirmClearHistory(context)
                    : null,
              ),
            ],
          ),
          body: SafeArea(
            child: switch (state) {
              HistoryLoadingState() => const Center(
                child: CircularProgressIndicator(color: AppColors.accentCyan),
              ),
              HistoryErrorState(:final errorMessage) => Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ErrorMessage(message: errorMessage),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Retry',
                      onPressed: () {
                        context.read<HistoryBloc>().add(LoadScanHistoryEvent());
                      },
                    ),
                  ],
                ),
              ),
              HistoryLoadedState() => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FilterBar(
                    activeFilter: state.activeFilter,
                    onSelected: (filter) {
                      context.read<HistoryBloc>().add(
                        FilterScanHistoryEvent(filter),
                      );
                    },
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.accentCyan,
                      backgroundColor: AppColors.surface,
                      onRefresh: () async {
                        context.read<HistoryBloc>().add(LoadScanHistoryEvent());
                      },
                      child: state.filteredEntries.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(32),
                              children: [
                                const SizedBox(height: 48),
                                const Icon(
                                  Icons.history_toggle_off_rounded,
                                  size: 56,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  state.allEntries.isEmpty
                                      ? 'No scans recorded yet.'
                                      : 'No scans match the selected filter.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  state.allEntries.isEmpty
                                      ? 'Analyze a QR code or an SMS link to keep an audit trail of risk verdicts.'
                                      : 'Switch to "All" to view every recorded evaluation.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              itemCount: state.filteredEntries.length,
                              itemBuilder: (context, index) {
                                final entry = state.filteredEntries[index];
                                return _HistoryEntryCard(
                                  entry: entry,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ScanHistoryDetailScreen(
                                          entry: entry,
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                    ),
                  ),
                ],
              ),
            },
          ),
        );
      },
    );
  }
}

class _FilterBar extends StatelessWidget {
  final HistoryRiskFilter activeFilter;
  final ValueChanged<HistoryRiskFilter> onSelected;

  const _FilterBar({required this.activeFilter, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    const filters = <(HistoryRiskFilter, String)>[
      (HistoryRiskFilter.all, 'All'),
      (HistoryRiskFilter.onlyDangerous, 'Only Dangerous'),
      (HistoryRiskFilter.caution, 'Caution'),
      (HistoryRiskFilter.onlySafe, 'Only Safe'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          for (final (filter, label) in filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: activeFilter == filter,
                selectedColor: AppColors.accentCyan.withValues(alpha: 0.22),
                onSelected: (_) => onSelected(filter),
              ),
            ),
        ],
      ),
    );
  }
}

class _HistoryEntryCard extends StatelessWidget {
  final ScanHistoryEntry entry;
  final VoidCallback onTap;

  const _HistoryEntryCard({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (pillColor, pillLabel) = switch (entry.semaphore) {
      RiskLevel.green => (AppColors.safeGreen, 'GREEN'),
      RiskLevel.yellow => (AppColors.warningYellow, 'YELLOW'),
      RiskLevel.red => (AppColors.error, 'RED'),
    };
    final sourceIcon = entry.source == ScanSource.qr
        ? Icons.qr_code_2_rounded
        : Icons.sms_outlined;

    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(top: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentCyan.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          sourceIcon,
                          size: 14,
                          color: AppColors.accentCyan,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          entry.source.name.toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.accentCyan,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _formatDateTime(entry.createdIn),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: pillColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: pillColor),
                        const SizedBox(width: 5),
                        Text(
                          pillLabel,
                          style: TextStyle(
                            color: pillColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.normalizedUrl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
