import 'package:flutter/material.dart';
import 'package:scamlens/shared/url_risk/domain/usecases/evaluate_url_risk_usecase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/features/smishing/domain/usecases/analyze_sms_usecase.dart';
import 'package:scamlens/features/smishing/ui/bloc/smishing_bloc.dart';
import 'package:scamlens/features/smishing/ui/screens/smishing_screen.dart';
import 'package:scamlens/components/error_message.dart';
import 'package:scamlens/components/primary_button.dart';
import 'package:scamlens/components/profile_field.dart';
import 'package:scamlens/components/scamlens_header.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/usescases/get_profile_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/sign_out_usecase.dart';
import 'package:scamlens/features/home/ui/bloc/profile_bloc.dart';
import 'package:scamlens/features/login/ui/screens/login_screen.dart';
import 'package:scamlens/features/scanner/ui/bloc/scanner_bloc.dart';
import 'package:scamlens/features/scanner/ui/screens/scanner_screen.dart';
import 'package:scamlens/features/history/domain/usecases/clear_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/get_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/record_scan_history_usecase.dart';
import 'package:scamlens/features/history/ui/bloc/history_bloc.dart';
import 'package:scamlens/features/history/ui/screens/history_screen.dart';
import 'package:scamlens/features/threat_report/ui/bloc/threat_report_bloc.dart';
import 'package:scamlens/features/threat_report/ui/screens/my_threat_reports_screen.dart';
import 'package:scamlens/theme/app_theme.dart';
import 'package:scamlens/shared/url_processing/domain/usecases/process_url_usecase.dart';

class HomeScreen extends StatelessWidget {
  final Profile? initialProfile;

  const HomeScreen({super.key, Profile? initialProfile, Profile? profile})
    : initialProfile = initialProfile ?? profile;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        final bloc = ProfileBloc(
          getProfileUseCase: context.read<GetProfileUseCase>(),
          signOutUseCase: context.read<SignOutUseCase>(),
          initialProfile: initialProfile,
        );
        if (initialProfile == null) {
          bloc.add(LoadProfileEvent());
        }
        return bloc;
      },
      child: const _HomeScreenView(),
    );
  }
}

class _HomeScreenView extends StatelessWidget {
  const _HomeScreenView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile Summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: AppColors.error),
            tooltip: 'Sign out',
            onPressed: () {
              context.read<ProfileBloc>().add(SignOutRequestedEvent());
            },
          ),
        ],
      ),
      body: SafeArea(
        child: BlocListener<ProfileBloc, ProfileState>(
          listener: (context, state) {
            if (state is ProfileUnauthenticatedState) {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            }
          },
          child: BlocBuilder<ProfileBloc, ProfileState>(
            builder: (context, state) {
              if (state is ProfileLoadingState) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.accentCyan),
                );
              }

              if (state is ProfileErrorState) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ErrorMessage(message: state.errorMessage),
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'Retry',
                        onPressed: () {
                          context.read<ProfileBloc>().add(LoadProfileEvent());
                        },
                      ),
                    ],
                  ),
                );
              }

              if (state is ProfileLoadedState) {
                final createThreatReportBloc = context
                    .watch<ThreatReportBlocFactory?>();
                final profile = state.profile;
                final initial = profile.name.isNotEmpty
                    ? profile.name[0].toUpperCase()
                    : 'S';
                final formattedDate = profile.createdIn
                    .toIso8601String()
                    .split('T')
                    .first;

                return RefreshIndicator(
                  color: AppColors.accentCyan,
                  backgroundColor: AppColors.surface,
                  onRefresh: () async {
                    context.read<ProfileBloc>().add(LoadProfileEvent());
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const ScamLensHeader(showProtectedBadge: true),
                        if (createThreatReportBloc != null) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () {
                              if (ModalRoute.of(context)?.isCurrent == false) {
                                return;
                              }
                              Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => MyThreatReportsScreen(
                                    createBloc: createThreatReportBloc,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.forum_outlined),
                            label: const Text('Community Reports'),
                          ),
                        ],
                        const SizedBox(height: 28),
                        Container(
                          width: 92,
                          height: 92,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [AppColors.accentCyan, AppColors.primary],
                            ),
                            border: Border.all(
                              color: AppColors.border,
                              width: 3,
                            ),
                          ),
                          child: Text(
                            initial,
                            style: const TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              color: AppColors.buttonText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          profile.fullName,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          profile.email,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 28),
                        ProfileField(
                          icon: Icons.person_outline,
                          label: 'First name',
                          value: profile.name,
                        ),
                        const SizedBox(height: 12),
                        ProfileField(
                          icon: Icons.badge_outlined,
                          label: 'Last name',
                          value: profile.lastName,
                        ),
                        const SizedBox(height: 12),
                        ProfileField(
                          icon: Icons.mail_outline,
                          label: 'Email',
                          value: profile.email,
                        ),
                        const SizedBox(height: 12),
                        ProfileField(
                          icon: Icons.verified_user_outlined,
                          label: 'Shield status',
                          value: profile.active
                              ? 'Active • Protected'
                              : 'Inactive',
                        ),
                        const SizedBox(height: 12),
                        ProfileField(
                          icon: Icons.calendar_today_outlined,
                          label: 'Member since',
                          value: formattedDate,
                        ),
                        const SizedBox(height: 28),
                        PrimaryButton(
                          label: 'Sign out',
                          onPressed: () {
                            context.read<ProfileBloc>().add(
                              SignOutRequestedEvent(),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              }

              return const SizedBox.shrink();
            },
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondary,
        currentIndex: 3,
        onTap: (index) {
          if (index == 2) {
            final getHistory = _maybeRead<GetScanHistoryUseCase>(context);
            final clearHistory = _maybeRead<ClearScanHistoryUseCase>(context);
            if (getHistory == null || clearHistory == null) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider(
                  create: (_) => HistoryBloc(
                    getScanHistoryUseCase: getHistory,
                    clearScanHistoryUseCase: clearHistory,
                  )..add(LoadScanHistoryEvent()),
                  child: const HistoryScreen(),
                ),
              ),
            );
          }
          if (index == 1) {
            final recordHistory = _maybeRead<RecordScanHistoryUseCase>(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider(
                  create: (_) => SmishingBloc(
                    analyzeSmsUseCase: context.read<AnalyzeSmsUseCase>(),
                    recordScanHistoryUseCase: recordHistory,
                  ),
                  child: const SmishingScreen(),
                ),
              ),
            );
          }
          if (index == 0) {
            final recordHistory = _maybeRead<RecordScanHistoryUseCase>(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider(
                  create: (_) => ScannerBloc(
                    processUrlUseCase: context.read<ProcessUrlUseCase>(),
                    evaluateUrlRiskUseCase: context
                        .read<EvaluateUrlRiskUseCase>(),
                    recordScanHistoryUseCase: recordHistory,
                  )..add(CheckCameraPermissionEvent()),
                  child: const ScannerScreen(),
                ),
              ),
            );
          }
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.qr_code_scanner_rounded),
            label: 'Scanner',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            label: 'Messages',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_rounded),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.shield_outlined),
            label: 'Community / Profile',
          ),
        ],
      ),
    );
  }

  static T? _maybeRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}
