import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_processing_result.dart';
import 'package:scamlens/shared/url_processing/domain/services/web_url_recognizer.dart';

import '../bloc/threat_report_bloc.dart';
import '../screens/threat_report_screen.dart';

String? reportableSourceUrl(UrlProcessingResult result) {
  // Report the link the user encountered, including the shortener if present.
  final source = result.contentRaw.trim();
  return result.isUrl && WebUrlRecognizer.isWebUrl(source) ? source : null;
}

class ReportThreatButton extends StatelessWidget {
  final String url;
  final String? message;

  const ReportThreatButton({super.key, required this.url, this.message});

  @override
  Widget build(BuildContext context) {
    final createBloc = context.watch<ThreatReportBlocFactory?>();
    if (createBloc == null) return const SizedBox.shrink();

    return OutlinedButton.icon(
      onPressed: () {
        if (ModalRoute.of(context)?.isCurrent == false) return;
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ThreatReportScreen(
              createBloc: createBloc,
              initialUrl: url,
              initialMessage: message,
            ),
          ),
        );
      },
      icon: const Icon(Icons.flag_outlined),
      label: const Text('Report Threat'),
    );
  }
}
