import '../repositories/scan_history_repository.dart';

class ClearScanHistoryUseCase {
  final ScanHistoryRepository repository;

  const ClearScanHistoryUseCase(this.repository);

  Future<void> call() => repository.clearHistory();
}
