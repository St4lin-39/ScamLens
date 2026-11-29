import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';

import '../../domain/entities/scan_history_entry.dart';

class HeuristicRuleRecordModel extends HeuristicRuleRecord {
  const HeuristicRuleRecordModel({
    required super.id,
    required super.ruleName,
    super.impersonatedBrandId,
    required super.result,
    required super.assignedRiskWeight,
    super.technicalEvidence,
  });

  factory HeuristicRuleRecordModel.fromJson(Map<String, dynamic> json) {
    return HeuristicRuleRecordModel(
      id: (json['id'] as String?) ?? '',
      ruleName: (json['rule_name'] as String?) ?? 'LOCAL_HEURISTIC',
      impersonatedBrandId: json['impersonated_brand_id'] as String?,
      result: (json['result'] as String?) ?? 'OBSERVED',
      assignedRiskWeight: (json['assigned_risk_weight'] as num?)?.toInt() ?? 0,
      technicalEvidence: json['technical_evidence'] as String?,
    );
  }

  static Map<String, dynamic> toRpcJson(HeuristicRuleRecord rule) => {
    'rule_name': rule.ruleName,
    'impersonated_brand_id': rule.impersonatedBrandId,
    'result': rule.result,
    'assigned_risk_weight': rule.assignedRiskWeight,
    'technical_evidence': rule.technicalEvidence,
  };
}

class ScanHistoryEntryModel extends ScanHistoryEntry {
  ScanHistoryEntryModel({
    required super.id,
    required super.source,
    required super.contentRaw,
    required super.normalizedUrl,
    super.extractedDomain,
    required super.createdIn,
    required super.semaphore,
    required super.riskScore,
    required super.userMessage,
    required super.processingTimeMs,
    super.heuristics,
  });

  factory ScanHistoryEntryModel.fromJson(Map<String, dynamic> json) {
    final rawRiskTest = json['risk_test'];
    Map<String, dynamic>? riskMap;
    if (rawRiskTest is Map<String, dynamic>) {
      riskMap = rawRiskTest;
    } else if (rawRiskTest is List && rawRiskTest.isNotEmpty) {
      riskMap = rawRiskTest.first as Map<String, dynamic>;
    }

    final rawDetails = riskMap?['heuristic_detail'];
    final heuristics = rawDetails is List
        ? rawDetails
              .whereType<Map<String, dynamic>>()
              .map(HeuristicRuleRecordModel.fromJson)
              .toList(growable: false)
        : const <HeuristicRuleRecord>[];

    final semaphoreRaw = (riskMap?['semaphore'] as String?) ?? 'YELLOW';
    final semaphore = _semaphoreFromCode(semaphoreRaw);

    return ScanHistoryEntryModel(
      id: json['id'] as String,
      source: _sourceFromCode((json['source'] as String?) ?? 'QR'),
      contentRaw: (json['content_raw'] as String?) ?? '',
      normalizedUrl: (json['normalized_url'] as String?) ?? '',
      extractedDomain: json['extracted_domain'] as String?,
      createdIn: json['created_in'] != null
          ? DateTime.parse(json['created_in'] as String)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      semaphore: semaphore,
      riskScore: (riskMap?['risk_score'] as num?)?.toInt() ?? 0,
      userMessage:
          (riskMap?['user_message'] as String?) ??
          _fallbackSummary(semaphore),
      processingTimeMs:
          (riskMap?['processing_time_ms'] as num?)?.toInt() ?? 0,
      heuristics: heuristics,
    );
  }

  static ScanSource _sourceFromCode(String raw) =>
      switch (raw.trim().toUpperCase()) {
        'QR' => ScanSource.qr,
        'SMS' => ScanSource.sms,
        _ => ScanSource.qr,
      };

  static String sourceToCode(ScanSource source) => switch (source) {
    ScanSource.qr => 'QR',
    ScanSource.sms => 'SMS',
  };

  static RiskLevel _semaphoreFromCode(String raw) =>
      switch (raw.trim().toUpperCase()) {
        'GREEN' => RiskLevel.green,
        'RED' => RiskLevel.red,
        _ => RiskLevel.yellow,
      };

  static String semaphoreToCode(RiskLevel level) => switch (level) {
    RiskLevel.green => 'GREEN',
    RiskLevel.yellow => 'YELLOW',
    RiskLevel.red => 'RED',
  };

  static String _fallbackSummary(RiskLevel level) => switch (level) {
    RiskLevel.green => 'Recognized official domain with no local risk signals.',
    RiskLevel.yellow => 'Caution: risk signals or insufficient information.',
    RiskLevel.red => 'High risk or confirmed threat detected.',
  };
}
