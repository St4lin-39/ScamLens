import '../../domain/entities/threat_report.dart';
import '../../domain/repositories/threat_report_repository.dart';
import '../datasources/supabase_threat_report_datasource.dart';

class ThreatReportRepositoryImpl implements ThreatReportRepository {
  final SupabaseThreatReportDatasource datasource;

  const ThreatReportRepositoryImpl(this.datasource);

  @override
  Future<ThreatReport> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) => datasource.submit(
    reportUrl: reportUrl,
    textMessage: textMessage,
    evidence: evidence,
  );

  @override
  Future<List<ThreatReport>> getMyReports() => datasource.getMyReports();
}
