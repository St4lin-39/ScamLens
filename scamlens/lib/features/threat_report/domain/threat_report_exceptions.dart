class ThreatReportSessionRequiredException implements Exception {
  const ThreatReportSessionRequiredException();

  @override
  String toString() => 'Exception: No authenticated user';
}

/// The server rejected the insert and the report was not committed.
class ThreatReportSubmissionRejected implements Exception {
  const ThreatReportSubmissionRejected();
}

class ThreatReportRequestFailed implements Exception {
  const ThreatReportRequestFailed();
}
