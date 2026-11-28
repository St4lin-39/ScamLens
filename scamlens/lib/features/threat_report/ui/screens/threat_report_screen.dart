import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scamlens/components/error_message.dart';
import 'package:scamlens/components/primary_button.dart';
import 'package:scamlens/theme/app_theme.dart';

import '../../domain/usecases/upload_threat_report_evidence_usecase.dart';
import '../bloc/threat_report_bloc.dart';
import 'my_threat_reports_screen.dart';

class ThreatReportScreen extends StatelessWidget {
  final ThreatReportBlocFactory createBloc;
  final String? initialUrl;
  final String? initialMessage;
  final Future<XFile?> Function()? pickEvidence;
  final VoidCallback? onSubmitted;

  const ThreatReportScreen({
    super.key,
    required this.createBloc,
    this.initialUrl,
    this.initialMessage,
    this.pickEvidence,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => createBloc(),
    child: _ThreatReportForm(screen: this),
  );
}

class _ThreatReportForm extends StatefulWidget {
  final ThreatReportScreen screen;

  const _ThreatReportForm({required this.screen});

  @override
  State<_ThreatReportForm> createState() => _ThreatReportFormState();
}

class _ThreatReportFormState extends State<_ThreatReportForm> {
  late final _url = TextEditingController(text: widget.screen.initialUrl);
  late final _message = TextEditingController(
    text: widget.screen.initialMessage,
  );
  ({Uint8List bytes, String mimeType})? _evidence;
  String? _pickerError;
  bool _picking = false;
  bool _reviewed = false;

  @override
  void dispose() {
    _url.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickEvidence() async {
    if (_picking ||
        context.read<ThreatReportBloc>().state is ThreatReportSubmittingState) {
      return;
    }
    setState(() {
      _picking = true;
      _pickerError = null;
    });
    try {
      final select = widget.screen.pickEvidence;
      final image =
          await (select?.call() ??
              ImagePicker().pickImage(
                source: ImageSource.gallery,
                requestFullMetadata: false,
              ));
      if (!mounted || image == null) return;
      final length = await image.length();
      if (!mounted) return;
      if (length > UploadThreatReportEvidenceUseCase.maxSizeBytes) {
        _pickerError = 'Choose an image that is 5 MB or smaller.';
        return;
      }
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      if (bytes.length > UploadThreatReportEvidenceUseCase.maxSizeBytes) {
        _pickerError = 'Choose an image that is 5 MB or smaller.';
        return;
      }
      final mimeType = UploadThreatReportEvidenceUseCase.detectMimeType(bytes);
      if (mimeType == null) {
        _pickerError = 'Choose a JPEG or PNG image.';
        return;
      }
      _evidence = (bytes: bytes, mimeType: mimeType);
    } catch (_) {
      if (mounted) {
        _pickerError = 'Could not select or read the image. Try again.';
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _submit() {
    final bloc = context.read<ThreatReportBloc>();
    final state = bloc.state;
    if (_picking ||
        state is ThreatReportSubmittingState ||
        state is ThreatReportSubmittedState ||
        (_isUncertain(state) && !_reviewed)) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (_reviewed) setState(() => _reviewed = false);
    final message = _message.text;
    bloc.add(
      SubmitThreatReportEvent(
        reportUrl: _url.text,
        textMessage: message.isEmpty ? null : message,
        evidenceBytes: _evidence?.bytes,
        evidenceMimeType: _evidence?.mimeType,
      ),
    );
  }

  bool _isUncertain(ThreatReportBlocState state) =>
      state is ThreatReportSubmitErrorState &&
      state.reason == ThreatReportFailure.submissionOutcomeUnknown;

  Future<void> _reviewReports() async {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final reviewed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MyThreatReportsScreen(
          createBloc: widget.screen.createBloc,
          reviewBeforeRetry: true,
        ),
      ),
    );
    if (mounted && reviewed == true) setState(() => _reviewed = true);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ThreatReportBloc, ThreatReportBlocState>(
      listener: (_, state) {
        if (state is ThreatReportSubmittedState) {
          widget.screen.onSubmitted?.call();
        }
      },
      builder: (context, state) {
        final submitting = state is ThreatReportSubmittingState;
        return PopScope(
          canPop: !submitting,
          child: Scaffold(
            appBar: AppBar(title: const Text('Report a threat')),
            body: SafeArea(
              child: state is ThreatReportSubmittedState
                  ? _buildConfirmation(context)
                  : _buildForm(state, submitting),
            ),
          ),
        );
      },
    );
  }

  Widget _buildConfirmation(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(
        Icons.check_circle_outline,
        color: AppColors.safeGreen,
        size: 48,
      ),
      const SizedBox(height: 16),
      Text(
        'Report submitted',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      const Text('Your report is pending review.', textAlign: TextAlign.center),
      if (Navigator.of(context).canPop()) ...[
        const SizedBox(height: 24),
        PrimaryButton(
          label: 'Done',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ],
  );

  Widget _buildForm(ThreatReportBlocState state, bool submitting) {
    final uncertain = _isUncertain(state);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Share a suspicious link and any context that could help us review it.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _url,
          enabled: !submitting,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Suspicious URL (required)',
            prefixIcon: Icon(Icons.link),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _message,
          enabled: !submitting,
          keyboardType: TextInputType.multiline,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Message or context (optional)',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 16),
        if (_evidence != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.image_outlined,
              color: AppColors.accentCyan,
            ),
            title: const Text('Image attached'),
            trailing: IconButton(
              tooltip: 'Remove image',
              onPressed: submitting || _picking
                  ? null
                  : () => setState(() {
                      _evidence = null;
                      _pickerError = null;
                    }),
              icon: const Icon(Icons.close),
            ),
          ),
        OutlinedButton.icon(
          onPressed: submitting || _picking ? null : _pickEvidence,
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(
            _evidence == null ? 'Attach image (optional)' : 'Replace image',
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'JPEG or PNG, up to 5 MB',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        if (_pickerError case final error?) ...[
          const SizedBox(height: 12),
          ErrorMessage(message: error),
        ],
        if (state is ThreatReportSubmitErrorState) ...[
          const SizedBox(height: 12),
          ErrorMessage(message: _submissionMessage(state.reason)),
        ],
        if (uncertain) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _picking ? null : _reviewReports,
            child: const Text('Review my reports'),
          ),
          if (_reviewed)
            const Text(
              'The list may not confirm the previous result. Sending again may create a duplicate.',
            ),
        ],
        const SizedBox(height: 20),
        if (_picking || (uncertain && !_reviewed))
          const FilledButton(onPressed: null, child: Text('SEND REPORT'))
        else
          PrimaryButton(
            label: 'Send report',
            isLoading: submitting,
            onPressed: _submit,
          ),
      ],
    );
  }

  String _submissionMessage(ThreatReportFailure failure) => switch (failure) {
    ThreatReportFailure.invalidReport =>
      'Enter a valid web URL and check the length of the URL and message.',
    ThreatReportFailure.invalidEvidence =>
      'Choose a valid JPEG or PNG image up to 5 MB.',
    ThreatReportFailure.uploadFailed =>
      'Could not upload the image. Your report was not sent.',
    ThreatReportFailure.submissionRejected =>
      'Could not save the report. Check the details before trying again.',
    ThreatReportFailure.submissionOutcomeUnknown => 'Your report may have been saved. Review your reports before sending it again.',
    ThreatReportFailure.sessionRequired => 'Sign in to submit a report.',
    ThreatReportFailure.loadFailed => 'Could not send the report.',
  };
}
