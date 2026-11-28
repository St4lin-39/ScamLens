import '../entities/scan_history_entry.dart';
import '../repositories/scan_history_repository.dart';

class GetScanHistoryUseCase {
  final ScanHistoryRepository repository;

  const GetScanHistoryUseCase(this.repository);

  Future<List<ScanHistoryEntry>> call() async {
    final entries = await repository.getHistory();
    final sorted = List<ScanHistoryEntry>.of(entries)
      ..sort((a, b) => b.createdIn.compareTo(a.createdIn));
    return List<ScanHistoryEntry>.unmodifiable(sorted);
  }
}
