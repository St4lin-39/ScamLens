import '../../domain/entities/threat_report.dart';

class ThreatReportModel extends ThreatReport {
  const ThreatReportModel({
    required super.id,
    required super.reportingUserId,
    required super.reportUrl,
    super.textMessage,
    super.evidence,
    required super.state,
    required super.createdIn,
  });

  factory ThreatReportModel.fromJson(Map<String, dynamic> json) {
    return ThreatReportModel(
      id: json['id'] as String,
      reportingUserId: json['reporting_user_id'] as String,
      reportUrl: json['report_url'] as String,
      textMessage: json['text_message'] as String?,
      evidence: json['evidence'] as String?,
      state: _stateFromCode(json['state'] as String),
      createdIn: DateTime.parse(json['created_in'] as String).toUtc(),
    );
  }

  static ThreatReportState _stateFromCode(String raw) =>
      switch (raw.trim().toUpperCase()) {
        'PENDING' => ThreatReportState.pending,
        'APPROVED' => ThreatReportState.approved,
        'REJECTED' => ThreatReportState.rejected,
        _ => throw FormatException('Unsupported threat report state: $raw'),
      };
}
