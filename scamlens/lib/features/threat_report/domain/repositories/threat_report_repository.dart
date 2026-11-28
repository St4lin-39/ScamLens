import '../entities/threat_report.dart';

abstract class ThreatReportRepository {
  /// Submits a report for the authenticated user and returns the stored report.
  /// [evidence] is an optional uploaded attachment reference.
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  });

  /// Returns the reports belonging to the authenticated user.
  Future<List<ThreatReport>> getMyReports();
}
