class ThreatReportSessionRequiredException implements Exception {
  const ThreatReportSessionRequiredException();

  @override
  String toString() => 'Exception: No authenticated user';
}

/// The server rejected the insert and the report was not committed.
abstract interface class ThreatReportSubmissionRejected implements Exception {}
