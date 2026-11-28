import 'package:scamlens/shared/url_risk/domain/entities/risk_evaluation_result.dart';

enum ScanSource {
  qr,
  sms;

  static ScanSource fromCode(String raw) => switch (raw.trim().toUpperCase()) {
    'QR' => ScanSource.qr,
    'SMS' => ScanSource.sms,
    _ => ScanSource.qr,
  };

  String get dbCode => switch (this) {
    ScanSource.qr => 'QR',
    ScanSource.sms => 'SMS',
  };
}

enum HistoryRiskFilter {
  all,
  onlyDangerous,
  caution,
  onlySafe;

  bool matches(RiskLevel level) => switch (this) {
    HistoryRiskFilter.all => true,
    HistoryRiskFilter.onlyDangerous => level == RiskLevel.red,
    HistoryRiskFilter.caution => level == RiskLevel.yellow,
    HistoryRiskFilter.onlySafe => level == RiskLevel.green,
  };
}

class HeuristicRuleRecord {
  final String id;
  final String ruleName;
  final String? impersonatedBrandId;
  final String result;
  final int assignedRiskWeight;
  final String? technicalEvidence;

  const HeuristicRuleRecord({
    required this.id,
    required this.ruleName,
    this.impersonatedBrandId,
    required this.result,
    required this.assignedRiskWeight,
    this.technicalEvidence,
  });
}

class ScanHistoryEntry {
  final String id;
  final ScanSource source;
  final String contentRaw;
  final String normalizedUrl;
  final String? extractedDomain;
  final DateTime createdIn;
  final RiskLevel semaphore;
  final int riskScore;
  final String userMessage;
  final int processingTimeMs;
  final List<HeuristicRuleRecord> heuristics;

  ScanHistoryEntry({
    required this.id,
    required this.source,
    required this.contentRaw,
    required this.normalizedUrl,
    this.extractedDomain,
    required this.createdIn,
    required this.semaphore,
    required this.riskScore,
    required this.userMessage,
    required this.processingTimeMs,
    Iterable<HeuristicRuleRecord> heuristics = const [],
  }) : heuristics = List.unmodifiable(heuristics);

  static RiskLevel semaphoreFromCode(String raw) =>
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
}

class ScanRecordDraft {
  final ScanSource source;
  final String contentRaw;
  final String normalizedUrl;
  final String? extractedDomain;
  final RiskLevel semaphore;
  final int riskScore;
  final String userMessage;
  final int processingTimeMs;
  final List<HeuristicRuleRecord> heuristics;

  ScanRecordDraft({
    required this.source,
    required this.contentRaw,
    required this.normalizedUrl,
    this.extractedDomain,
    required this.semaphore,
    required this.riskScore,
    required this.userMessage,
    required this.processingTimeMs,
    Iterable<HeuristicRuleRecord> heuristics = const [],
  }) : heuristics = List.unmodifiable(heuristics);
}
