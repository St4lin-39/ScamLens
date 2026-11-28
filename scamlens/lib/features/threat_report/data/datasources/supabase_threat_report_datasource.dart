import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/threat_report_exceptions.dart';
import '../models/threat_report_model.dart';

class SupabaseThreatReportDatasource {
  final SupabaseClient client;

  const SupabaseThreatReportDatasource({required this.client});

  Future<ThreatReportModel> submit({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async {
    _requireSession();
    final Map<String, dynamic> row;
    try {
      row = await client
          .schema('public')
          .from('threat_report')
          .insert({
            'report_url': reportUrl,
            'text_message': ?textMessage,
            'evidence': ?evidence,
          })
          .select()
          .single();
    } on PostgrestException catch (error, stackTrace) {
      final code = error.code;
      // Permission and integrity violations abort the SQL transaction.
      if (code == '42501' || (code?.startsWith('23') ?? false)) {
        Error.throwWithStackTrace(_RejectedInsert(error), stackTrace);
      }
      rethrow;
    }
    return ThreatReportModel.fromJson(row);
  }

  Future<List<ThreatReportModel>> getMyReports() async {
    _requireSession();
    final rows = await client
        .schema('public')
        .from('threat_report')
        .select()
        .order('created_in', ascending: false)
        .order('id', ascending: false);
    return rows.map(ThreatReportModel.fromJson).toList(growable: false);
  }

  void _requireSession() {
    if (client.auth.currentSession == null) {
      throw const ThreatReportSessionRequiredException();
    }
  }
}

class _RejectedInsert extends PostgrestException
    implements ThreatReportSubmissionRejected {
  _RejectedInsert(PostgrestException error)
    : super(
        message: error.message,
        code: error.code,
        details: error.details,
        hint: error.hint,
      );
}
