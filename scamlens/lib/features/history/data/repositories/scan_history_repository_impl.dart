import '../../domain/entities/scan_history_entry.dart';
import '../../domain/repositories/scan_history_repository.dart';
import '../datasources/supabase_scan_history_datasource.dart';

class ScanHistoryRepositoryImpl implements ScanHistoryRepository {
  final SupabaseScanHistoryDatasource datasource;
  final DateTime Function() clock;

  /// Local LIFO buffer (index 0 = most recent scan).
  final List<ScanHistoryEntry> _localEntries = [];
  int _localCounter = 0;

  ScanHistoryRepositoryImpl({
    required this.datasource,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  @override
  Future<void> recordScan(ScanRecordDraft draft) async {
    String? remoteId;
    try {
      remoteId = await datasource.recordScan(draft);
    } catch (_) {
      // Keep local LIFO record even if remote write fails offline
    }

    final entry = ScanHistoryEntry(
      id: remoteId ?? 'local-${++_localCounter}',
      source: draft.source,
      contentRaw: draft.contentRaw,
      normalizedUrl: draft.normalizedUrl,
      extractedDomain: draft.extractedDomain,
      createdIn: clock().toUtc(),
      semaphore: draft.semaphore,
      riskScore: draft.riskScore,
      userMessage: draft.userMessage,
      processingTimeMs: draft.processingTimeMs,
      heuristics: draft.heuristics,
    );

    // LIFO push at top of stack (index 0)
    _localEntries.insert(0, entry);
  }

  @override
  Future<List<ScanHistoryEntry>> getHistory() async {
    try {
      if (datasource.hasActiveSession) {
        final remote = await datasource.fetchHistory();
        _localEntries
          ..clear()
          ..addAll(remote);
      }
    } catch (_) {
      // Fall back to local LIFO entries when offline
    }

    final sorted = List<ScanHistoryEntry>.of(_localEntries)
      ..sort((a, b) => b.createdIn.compareTo(a.createdIn));
    return List<ScanHistoryEntry>.unmodifiable(sorted);
  }

  @override
  Future<void> clearHistory() async {
    _localEntries.clear();
    await datasource.clearUserHistory();
  }
}
