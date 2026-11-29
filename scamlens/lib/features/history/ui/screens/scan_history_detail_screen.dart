import 'package:flutter/material.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/theme/app_theme.dart';

import '../../domain/entities/scan_history_entry.dart';

class ScanHistoryDetailScreen extends StatelessWidget {
  final ScanHistoryEntry entry;

  const ScanHistoryDetailScreen({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final (color, icon, label) = _semaphoreVisuals(entry.semaphore);
    final formattedDate = _formatDateTime(entry.createdIn);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Scan Details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color, width: 1.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: color, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: color,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Score: ${entry.riskScore}/100',
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    entry.userMessage,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Processing time: ${entry.processingTimeMs} ms',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metaRow('Origin', entry.source.name.toUpperCase()),
                  const Divider(height: 18, color: AppColors.border),
                  _metaRow('Evaluated at', formattedDate),
                  const Divider(height: 18, color: AppColors.border),
                  _metaRow('Evaluated URL', entry.normalizedUrl, mono: true),
                  if (entry.extractedDomain != null &&
                      entry.extractedDomain!.isNotEmpty) ...[
                    const Divider(height: 18, color: AppColors.border),
                    _metaRow(
                      'Extracted root domain',
                      entry.extractedDomain!,
                      mono: true,
                    ),
                  ],
                  if (entry.contentRaw != entry.normalizedUrl) ...[
                    const Divider(height: 18, color: AppColors.border),
                    _metaRow('Raw input', entry.contentRaw, mono: true),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Evaluated Rules (${entry.heuristics.length})',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            if (entry.heuristics.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text(
                  'No detailed rule observations were recorded for this scan.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              )
            else
              for (final rule in entry.heuristics)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rule.ruleName,
                              style: const TextStyle(
                                color: AppColors.accentCyan,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          Text(
                            '${rule.result} • Weight ${rule.assignedRiskWeight}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      if (rule.technicalEvidence != null &&
                          rule.technicalEvidence!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          rule.technicalEvidence!,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value, {bool mono = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
        ),
        const SizedBox(height: 4),
        SelectableText(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontFamily: mono ? 'monospace' : null,
          ),
        ),
      ],
    );
  }

  static (Color, IconData, String) _semaphoreVisuals(RiskLevel level) =>
      switch (level) {
        RiskLevel.green => (
          AppColors.safeGreen,
          Icons.verified_user_outlined,
          'GREEN · Safe / Official Domain',
        ),
        RiskLevel.yellow => (
          AppColors.warningYellow,
          Icons.warning_amber_rounded,
          'YELLOW · Caution',
        ),
        RiskLevel.red => (
          AppColors.error,
          Icons.gpp_bad_outlined,
          'RED · Dangerous',
        ),
      };

  static String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
