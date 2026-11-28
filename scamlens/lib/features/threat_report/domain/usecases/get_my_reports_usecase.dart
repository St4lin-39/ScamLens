import '../entities/threat_report.dart';
import '../repositories/threat_report_repository.dart';

class GetMyReportsUseCase {
  final ThreatReportRepository repository;

  const GetMyReportsUseCase(this.repository);

  Future<List<ThreatReport>> call() => repository.getMyReports();
}
