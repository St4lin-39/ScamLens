import 'dart:convert';

import 'package:scamlens/shared/ioc_verification/domain/services/ioc_candidate_extractor.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';
import 'package:scamlens/shared/url_processing/domain/services/web_url_recognizer.dart';

import '../entities/threat_report.dart';
import '../repositories/threat_report_repository.dart';

class PreparedThreatReport {
  final String reportUrl;
  final String? textMessage;

  const PreparedThreatReport._(this.reportUrl, this.textMessage);
}

class SubmitThreatReportUseCase {
  final ThreatReportRepository repository;
  final UrlNormalizer normalizer;
  final IocCandidateExtractor candidateExtractor;

  SubmitThreatReportUseCase({
    required this.repository,
    UrlNormalizer? normalizer,
    IocCandidateExtractor? candidateExtractor,
  }) : normalizer = normalizer ?? UrlNormalizer(),
       candidateExtractor = candidateExtractor ?? IocCandidateExtractor();

  Future<ThreatReport> call({
    required String reportUrl,
    String? textMessage,
    String? evidence,
  }) async => submitPrepared(
    prepare(reportUrl: reportUrl, textMessage: textMessage),
    evidence: evidence,
  );

  PreparedThreatReport prepare({
    required String reportUrl,
    String? textMessage,
  }) {
    final rawUrl = reportUrl.trim();
    if (!WebUrlRecognizer.isWebUrl(rawUrl)) {
      throw ArgumentError('A valid web URL is required', 'reportUrl');
    }

    final normalizedUrl = normalizer.normalizeUrl(rawUrl);
    final urls = candidateExtractor.extract(normalizedUrl: normalizedUrl).urls;
    if (urls.isEmpty) {
      throw ArgumentError('No valid URL candidate was found', 'reportUrl');
    }
    final canonicalUrl = urls.first;

    if (utf8.encode(canonicalUrl).length > 2048) {
      throw ArgumentError('Must be at most 2048 UTF-8 bytes', 'reportUrl');
    }
    if (textMessage != null && utf8.encode(textMessage).length > 16000) {
      throw ArgumentError('Must be at most 16000 UTF-8 bytes', 'textMessage');
    }
    return PreparedThreatReport._(canonicalUrl, textMessage);
  }

  Future<ThreatReport> submitPrepared(
    PreparedThreatReport report, {
    String? evidence,
  }) async {
    if (evidence != null &&
        (evidence.trim().isEmpty || utf8.encode(evidence).length > 1024)) {
      throw ArgumentError(
        'Must contain non-whitespace text and be at most 1024 UTF-8 bytes',
        'evidence',
      );
    }

    return repository.submit(
      reportUrl: report.reportUrl,
      textMessage: report.textMessage,
      evidence: evidence,
    );
  }
}
