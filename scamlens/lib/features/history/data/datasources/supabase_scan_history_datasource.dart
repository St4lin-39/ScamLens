import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/scan_history_entry.dart';
import '../models/scan_history_entry_model.dart';

class SupabaseScanHistoryDatasource {
  final SupabaseClient client;

  const SupabaseScanHistoryDatasource({required this.client});

  String? get _currentUserId => client.auth.currentUser?.id;

  bool get hasActiveSession => _currentUserId != null;

  Future<String?> recordScan(ScanRecordDraft draft) async {
    if (_currentUserId == null) return null;

    final id = await client.rpc(
      'record_scan_with_details',
      params: <String, dynamic>{
        'p_source': ScanHistoryEntryModel.sourceToCode(draft.source),
        'p_content_raw': draft.contentRaw,
        'p_normalized_url': draft.normalizedUrl,
        'p_extracted_domain': draft.extractedDomain,
        'p_semaphore': ScanHistoryEntryModel.semaphoreToCode(draft.semaphore),
        'p_risk_score': draft.riskScore,
        'p_user_message': draft.userMessage,
        'p_processing_time_ms': draft.processingTimeMs,
        'p_heuristics': draft.heuristics
            .map(HeuristicRuleRecordModel.toRpcJson)
            .toList(growable: false),
      },
    );

    return id?.toString();
  }

  Future<List<ScanHistoryEntryModel>> fetchHistory({int limit = 100}) async {
    final userId = _currentUserId;
    if (userId == null) return const [];

    final rows = await client
        .from('scanning')
        .select('*, risk_test(*, heuristic_detail(*))')
        .eq('user_id', userId)
        .order('created_in', ascending: false)
        .limit(limit);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(ScanHistoryEntryModel.fromJson)
        .toList(growable: false);
  }

  Future<void> clearUserHistory() async {
    final userId = _currentUserId;
    if (userId == null) return;

    await client.from('scanning').delete().eq('user_id', userId);
  }
}
