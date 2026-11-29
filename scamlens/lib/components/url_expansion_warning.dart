import 'package:flutter/material.dart';
import 'package:scamlens/shared/url_processing/domain/entities/url_expansion_result.dart';
import 'package:scamlens/theme/app_theme.dart';

class UrlExpansionWarning extends StatelessWidget {
  final UrlExpansionResult? expansion;

  const UrlExpansionWarning({super.key, required this.expansion});

  @override
  Widget build(BuildContext context) {
    if (expansion?.status != UrlExpansionStatus.blocked) {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(top: 8),
      child: Text(
        'The destination check was blocked for security reasons.',
        style: TextStyle(color: AppColors.warningYellow),
      ),
    );
  }
}
