import 'package:scamlens/features/smishing/domain/entities/sms_analysis_result.dart';
import 'package:scamlens/shared/brand_impersonation/domain/services/registrable_domain_extractor.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_processing_result.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';
import 'package:scamlens/shared/url_risk/domain/entities/risk_evidence.dart';

import '../entities/scan_history_entry.dart';
import '../repositories/scan_history_repository.dart';

class RecordScanHistoryUseCase {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final ScanHistoryRepository repository;
  final RegistrableDomainExtractor domainExtractor;

  RecordScanHistoryUseCase({
    required this.repository,
    RegistrableDomainExtractor? domainExtractor,
  }) : domainExtractor = domainExtractor ?? RegistrableDomainExtractor();

  Future<void> call({
    required ScanSource source,
    required UrlProcessingResult processingResult,
    required RiskEvaluationResult riskEvaluation,
    required int processingTimeMs,
  }) async {
    if (!processingResult.isUrl) return;

    final effectiveUrl =
        riskEvaluation.evaluatedUrl ??
        processingResult.expansion?.verifiedDestination ??
        processingResult.normalizedUrl;

    final extracted = domainExtractor.extract(effectiveUrl);
    final rules = _buildHeuristics(processingResult, riskEvaluation);
    final score = _computeScore(riskEvaluation, rules);

    final draft = ScanRecordDraft(
      source: source,
      contentRaw: processingResult.contentRaw,
      normalizedUrl: effectiveUrl,
      extractedDomain: extracted?.rootDomain,
      semaphore: riskEvaluation.level,
      riskScore: score,
      userMessage: riskEvaluation.summary,
      processingTimeMs: processingTimeMs < 0 ? 0 : processingTimeMs,
      heuristics: rules,
    );

    await repository.recordScan(draft);
  }

  Future<void> recordSms({
    required SmsAnalysisResult analysis,
    required int processingTimeMs,
  }) async {
    final seen = <String>{};
    final writes = <Future<void>>[];
    for (var i = 0; i < analysis.urls.length; i++) {
      final result = analysis.urls[i];
      if (!result.isUrl || !seen.add(result.normalizedUrl)) continue;
      writes.add(
        call(
          source: ScanSource.sms,
          processingResult: result,
          riskEvaluation: analysis.riskEvaluations[i],
          processingTimeMs: processingTimeMs,
        ),
      );
    }
    await Future.wait(writes);
  }

  List<HeuristicRuleRecord> _buildHeuristics(
    UrlProcessingResult processing,
    RiskEvaluationResult risk,
  ) {
    final records = <HeuristicRuleRecord>[];
    final brandDetail = processing.brandImpersonation?.heuristicDetail;
    final rawBrandId = brandDetail?.impersonatedBrandId;
    final validBrandUuid =
        (rawBrandId != null && _uuidPattern.hasMatch(rawBrandId))
        ? rawBrandId
        : null;

    for (var i = 0; i < risk.evidences.length; i++) {
      final ev = risk.evidences[i];
      final isBrandRule =
          ev.id == RiskEvidenceId.brandImpersonation ||
          ev.id == RiskEvidenceId.officialDomain;

      final weight = switch (ev.id) {
        RiskEvidenceId.confirmedIoc => 100,
        RiskEvidenceId.brandImpersonation =>
          brandDetail?.assignedRiskWeight ??
              (ev.severity == EvidenceSeverity.high ? 90 : 60),
        RiskEvidenceId.deceptiveBrandSubdomain => 85,
        RiskEvidenceId.officialDomain => 0,
        _ => switch (ev.severity) {
          EvidenceSeverity.high => 80,
          EvidenceSeverity.caution => 35,
          EvidenceSeverity.information => 0,
        },
      };

      final resultCode = switch (ev.severity) {
        EvidenceSeverity.high => 'HIGH_RISK',
        EvidenceSeverity.caution => 'CAUTION',
        EvidenceSeverity.information => 'VERIFIED',
      };

      records.add(
        HeuristicRuleRecord(
          id: 'rule-$i',
          ruleName: _toSnakeUpper(ev.id.name),
          impersonatedBrandId: isBrandRule ? validBrandUuid : null,
          result: resultCode,
          assignedRiskWeight: weight,
          technicalEvidence: ev.justification,
        ),
      );
    }

    return records;
  }

  int _computeScore(
    RiskEvaluationResult risk,
    List<HeuristicRuleRecord> rules,
  ) {
    return switch (risk.level) {
      RiskLevel.green => 5,
      RiskLevel.red => risk.hasConfirmedIoc ? 100 : 90,
      RiskLevel.yellow => () {
        if (rules.isEmpty) return 40;
        final maxWeight = rules
            .map((r) => r.assignedRiskWeight)
            .reduce((a, b) => a > b ? a : b);
        return maxWeight.clamp(30, 69);
      }(),
    };
  }

  String _toSnakeUpper(String camel) {
    return camel
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]}_${m[2]}',
        )
        .toUpperCase();
  }
}
