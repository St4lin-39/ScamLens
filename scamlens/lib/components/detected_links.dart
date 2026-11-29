import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/url_processing/domain/entities/url_processing_result.dart';
import '../shared/url_processing/domain/services/web_url_recognizer.dart';
import '../theme/app_theme.dart';

class DetectedLinks extends StatelessWidget {
  final UrlProcessingResult result;

  const DetectedLinks({super.key, required this.result});

  Uri? _comparableUrl(String value) {
    final url = value.trim();
    final uri = Uri.tryParse(
      WebUrlRecognizer.hasHttpScheme(url) ? url : 'https://$url',
    );
    return uri?.path == '' ? uri?.replace(path: '/') : uri;
  }

  @override
  Widget build(BuildContext context) {
    final original = result.contentRaw;
    final destination = result.expansion?.verifiedDestination;
    final distinctDestination =
        destination != null &&
        original != destination &&
        _comparableUrl(original) != _comparableUrl(destination);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CopyableLink(
          label: distinctDestination ? 'Original link' : 'Detected link',
          url: original,
        ),
        if (distinctDestination)
          _CopyableLink(label: 'Final destination', url: destination),
      ],
    );
  }
}

class _CopyableLink extends StatelessWidget {
  final String label;
  final String url;

  const _CopyableLink({required this.label, required this.url});

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not copy link.')));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Link copied.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                url,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Copy ${label.toLowerCase()}',
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined),
        ),
      ],
    );
  }
}
