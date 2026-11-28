enum ThreatReportState {
  pending,
  approved,
  rejected;

  static ThreatReportState fromCode(String raw) =>
      switch (raw.trim().toUpperCase()) {
        'PENDING' => pending,
        'APPROVED' => approved,
        'REJECTED' => rejected,
        _ => throw FormatException('Unsupported threat report state: $raw'),
      };

  String get dbCode => name.toUpperCase();
}

class ThreatReport {
  final String id;
  final String reportingUserId;
  final String reportUrl;
  final String? textMessage;
  final String? evidence;
  final ThreatReportState state;
  final DateTime createdIn;

  const ThreatReport({
    required this.id,
    required this.reportingUserId,
    required this.reportUrl,
    this.textMessage,
    this.evidence,
    required this.state,
    required this.createdIn,
  });
}
