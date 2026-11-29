import 'package:flutter/material.dart';

import '../shared/ioc_verification/domain/entities/ioc_check_result.dart';
import '../shared/url_processing/domain/entities/url_expansion_result.dart';
import '../shared/url_risk/domain/entities/risk_evaluation_result.dart';
import '../shared/url_risk/domain/entities/risk_evidence.dart';
import '../theme/app_theme.dart';
import 'url_expansion_warning.dart';

class RiskTrafficLight extends StatelessWidget {
  static const _avoidLink = 'Do not open it or share personal information.';

  final RiskEvaluationResult evaluation;
  final IocCheckResult? iocCheck;
  final UrlExpansionResult? expansion;
  final bool wasShortened;

  /// Optional host-provided navigation. QR and SMS supply no callback.
  final ValueChanged<String>? onOpenUrl;

  const RiskTrafficLight({
    super.key,
    required this.evaluation,
    this.iocCheck,
    this.expansion,
    this.wasShortened = false,
    this.onOpenUrl,
  });

  String _message({required bool confirmedThreat}) {
    if (confirmedThreat) return 'This link matches a known threat.';
    if (evaluation.level == RiskLevel.green) {
      return 'No significant risk signals were detected.';
    }

    final possibleImpersonation = evaluation.evidences.any(
      (item) => const {
        RiskEvidenceId.brandImpersonation,
        RiskEvidenceId.deceptiveBrandSubdomain,
        RiskEvidenceId.brandLabelInSubdomain,
      }.contains(item.id),
    );
    if (possibleImpersonation) {
      return 'This link may be impersonating a trusted website.';
    }
    if (evaluation.level == RiskLevel.red) {
      return 'This link shows signs of being unsafe.';
    }
    if (evaluation.evidences.any(
          (item) => item.id == RiskEvidenceId.unresolvedShortener,
        ) ||
        (wasShortened && expansion?.verifiedDestination == null)) {
      return 'The final destination could not be verified.';
    }
    if (evaluation.completeness == RiskAnalysisCompleteness.partial) {
      return 'Some security checks could not be completed.';
    }
    return "We couldn't fully verify this link.";
  }

  @override
  Widget build(BuildContext context) {
    final confirmedThreat =
        evaluation.hasConfirmedIoc || (iocCheck?.isConfirmedThreat ?? false);
    final (color, icon, title, recommendation) = switch (evaluation.level) {
      RiskLevel.green => (
        AppColors.safeGreen,
        Icons.verified_user_outlined,
        'Low risk',
        'Always be careful when sharing personal information.',
      ),
      RiskLevel.yellow => (
        AppColors.warningYellow,
        Icons.warning_amber_rounded,
        'Proceed with caution',
        'Make sure you trust the sender before opening it.',
      ),
      RiskLevel.red => (
        AppColors.error,
        Icons.gpp_bad_outlined,
        'High risk',
        _avoidLink,
      ),
    };
    final blocked = evaluation.level == RiskLevel.red || confirmedThreat;
    final canOpen =
        !blocked &&
        evaluation.evaluatedUrl != null &&
        evaluation.completeness != RiskAnalysisCompleteness.notApplicable;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  confirmedThreat ? 'Threat detected' : title,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_message(confirmedThreat: confirmedThreat)),
          const SizedBox(height: 4),
          Text(
            blocked ? _avoidLink : recommendation,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          if (blocked) ...[
            const SizedBox(height: 8),
            Text('Link blocked', style: TextStyle(color: color)),
          ],
          UrlExpansionWarning(expansion: expansion),
          if (onOpenUrl != null)
            OutlinedButton.icon(
              onPressed: canOpen
                  ? () => onOpenUrl!(evaluation.evaluatedUrl!)
                  : null,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open link'),
            ),
        ],
      ),
    );
  }
}
