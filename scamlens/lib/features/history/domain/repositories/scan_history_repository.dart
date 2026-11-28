import '../entities/scan_history_entry.dart';

abstract class ScanHistoryRepository {
  Future<void> recordScan(ScanRecordDraft draft);

  /// Returns scan history ordered chronologically with newest first (LIFO).
  Future<List<ScanHistoryEntry>> getHistory();

  /// Clears local cached entries and deletes persisted scan records for the current user.
  Future<void> clearHistory();
}
