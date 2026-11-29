import 'package:flutter/material.dart';
import 'package:scamlens/shared/url_risk/domain/usecases/evaluate_url_risk_usecase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/features/history/data/datasources/supabase_scan_history_datasource.dart';
import 'package:scamlens/features/history/data/repositories/scan_history_repository_impl.dart';
import 'package:scamlens/features/history/domain/repositories/scan_history_repository.dart';
import 'package:scamlens/features/history/domain/usecases/clear_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/get_scan_history_usecase.dart';
import 'package:scamlens/features/history/domain/usecases/record_scan_history_usecase.dart';
import 'package:scamlens/features/smishing/domain/services/sms_url_extractor.dart';
import 'package:scamlens/features/smishing/domain/usecases/analyze_sms_usecase.dart';
import 'package:scamlens/shared/brand_impersonation/data/datasources/supabase_official_brand_datasource.dart';
import 'package:scamlens/shared/brand_impersonation/data/repositories/official_brand_repository_impl.dart';
import 'package:scamlens/shared/brand_impersonation/domain/repositories/official_brand_repository.dart';
import 'package:scamlens/shared/brand_impersonation/domain/usecases/detect_brand_impersonation_usecase.dart';
import 'package:scamlens/shared/ioc_verification/data/datasources/google_safe_browsing_datasource.dart';
import 'package:scamlens/shared/ioc_verification/data/datasources/supabase_ioc_datasource.dart';
import 'package:scamlens/shared/ioc_verification/data/repositories/composite_ioc_repository.dart';
import 'package:scamlens/shared/ioc_verification/domain/repositories/ioc_repository.dart';
import 'package:scamlens/shared/ioc_verification/domain/usecases/verify_ioc_usecase.dart';
import 'package:scamlens/shared/url_processing/data/transport/expansion_http_session.dart';
import 'package:scamlens/shared/url_processing/data/transport/expansion_http_session_factory.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_normalizer.dart';
import 'package:scamlens/shared/url_processing/domain/services/url_expander.dart';
import 'package:scamlens/shared/url_processing/domain/usecases/process_url_usecase.dart';
import 'package:scamlens/shared/url_processing/data/services/http_url_expander.dart';
import 'package:scamlens/features/auth/data/datasources/supabase_auth_datasource.dart';
import 'package:scamlens/features/auth/data/datasources/supabase_profile_datasource.dart';
import 'package:scamlens/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:scamlens/features/auth/data/repositories/profile_repository_impl.dart';
import 'package:scamlens/features/auth/domain/usescases/get_profile_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/login_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/register_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/sign_out_usecase.dart';
import 'package:scamlens/features/login/ui/bloc/login_bloc.dart';
import 'package:scamlens/features/login/ui/screens/login_screen.dart';
import 'package:scamlens/features/register/ui/bloc/register_bloc.dart';
import 'package:scamlens/features/threat_report/data/datasources/supabase_threat_report_datasource.dart';
import 'package:scamlens/features/threat_report/data/datasources/supabase_threat_report_evidence_datasource.dart';
import 'package:scamlens/features/threat_report/data/repositories/threat_report_evidence_repository_impl.dart';
import 'package:scamlens/features/threat_report/data/repositories/threat_report_repository_impl.dart';
import 'package:scamlens/features/threat_report/domain/usecases/get_my_reports_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/send_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/submit_threat_report_usecase.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';
import 'package:scamlens/features/threat_report/ui/bloc/threat_report_bloc.dart';
import 'package:scamlens/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'https://whktztxzdruccvukxcuv.supabase.co';
const supabasePublishableKey = 'sb_publishable_rF5IjGKLYSvOH080Ybenbg_UiuKa5i3';
const safeBrowsingApiKey = String.fromEnvironment('SAFE_BROWSING_API_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  final supabaseClient = Supabase.instance.client;
  final authDatasource = SupabaseAuthDatasource(client: supabaseClient);
  final profileDatasource = SupabaseProfileDatasource(client: supabaseClient);
  final authRepository = AuthRepositoryImpl(authDatasource);
  final profileRepository = ProfileRepositoryImpl(profileDatasource);

  final loginUseCase = LoginUseCase(
    authRepository: authRepository,
    profileRepository: profileRepository,
  );
  final registerUseCase = RegisterUseCase(
    authRepository: authRepository,
    profileRepository: profileRepository,
  );
  final getProfileUseCase = GetProfileUseCase(
    profileRepository,
    authRepository,
  );
  final signOutUseCase = SignOutUseCase(authRepository);

  final threatReportRepository = ThreatReportRepositoryImpl(
    SupabaseThreatReportDatasource(client: supabaseClient),
  );
  final threatReportEvidenceRepository = ThreatReportEvidenceRepositoryImpl(
    SupabaseThreatReportEvidenceDatasource(client: supabaseClient),
  );
  final submitThreatReport = SubmitThreatReportUseCase(
    repository: threatReportRepository,
  );
  final getMyReports = GetMyReportsUseCase(threatReportRepository);
  final uploadThreatReportEvidence = UploadThreatReportEvidenceUseCase(
    repository: threatReportEvidenceRepository,
  );

  final sendThreatReport = SendThreatReportUseCase(
    submit: submitThreatReport,
    upload: uploadThreatReportEvidence,
  );

  runApp(
    MyApp(
      loginUseCase: loginUseCase,
      registerUseCase: registerUseCase,
      getProfileUseCase: getProfileUseCase,
      signOutUseCase: signOutUseCase,
      createThreatReportBloc: () => ThreatReportBloc(
        sendThreatReportUseCase: sendThreatReport,
        getMyReportsUseCase: getMyReports,
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  final LoginUseCase loginUseCase;
  final RegisterUseCase registerUseCase;
  final GetProfileUseCase getProfileUseCase;
  final SignOutUseCase signOutUseCase;
  final ThreatReportBlocFactory createThreatReportBloc;

  const MyApp({
    super.key,
    required this.loginUseCase,
    required this.registerUseCase,
    required this.getProfileUseCase,
    required this.signOutUseCase,
    required this.createThreatReportBloc,
  });

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<UrlNormalizer>(create: (_) => UrlNormalizer()),
        RepositoryProvider<ExpansionHttpSessionFactory>(
          create: (_) => createExpansionHttpSession,
        ),
        RepositoryProvider<UrlExpander>(
          create: (context) => HttpUrlExpander(
            sessionFactory: context.read<ExpansionHttpSessionFactory>(),
          ),
        ),
        RepositoryProvider<OfficialBrandRepository>(
          create: (_) => OfficialBrandRepositoryImpl(
            datasource: SupabaseOfficialBrandDatasource(
              client: Supabase.instance.client,
            ),
          ),
        ),
        RepositoryProvider<DetectBrandImpersonationUseCase>(
          create: (context) => DetectBrandImpersonationUseCase(
            repository: context.read<OfficialBrandRepository>(),
          ),
        ),
        RepositoryProvider<IocRepository>(
          create: (_) => CompositeIocRepository(
            supabaseDatasource: SupabaseIocDatasource(
              client: Supabase.instance.client,
            ),
            safeBrowsingDatasource: GoogleSafeBrowsingDatasource(
              apiKey: safeBrowsingApiKey,
            ),
          ),
        ),
        RepositoryProvider<VerifyIocUseCase>(
          create: (context) => VerifyIocUseCase(
            repository: context.read<IocRepository>(),
          ),
        ),
        RepositoryProvider<ProcessUrlUseCase>(
          create: (context) => ProcessUrlUseCase(
            normalizer: context.read<UrlNormalizer>(),
            expander: context.read<UrlExpander>(),
            detectBrandImpersonationUseCase: context
                .read<DetectBrandImpersonationUseCase>(),
            verifyIocUseCase: context.read<VerifyIocUseCase>(),
          ),
        ),
        RepositoryProvider<SmsUrlExtractor>(create: (_) => SmsUrlExtractor()),
        RepositoryProvider<EvaluateUrlRiskUseCase>(
          create: (_) => EvaluateUrlRiskUseCase(),
        ),
        RepositoryProvider<AnalyzeSmsUseCase>(
          create: (context) => AnalyzeSmsUseCase(
            extractor: context.read<SmsUrlExtractor>(),
            processUrlUseCase: context.read<ProcessUrlUseCase>(),
            evaluateUrlRiskUseCase: context.read<EvaluateUrlRiskUseCase>(),
          ),
        ),
        RepositoryProvider<ScanHistoryRepository>(
          create: (_) => ScanHistoryRepositoryImpl(
            datasource: SupabaseScanHistoryDatasource(
              client: Supabase.instance.client,
            ),
          ),
        ),
        RepositoryProvider<RecordScanHistoryUseCase>(
          create: (context) => RecordScanHistoryUseCase(
            repository: context.read<ScanHistoryRepository>(),
          ),
        ),
        RepositoryProvider<GetScanHistoryUseCase>(
          create: (context) => GetScanHistoryUseCase(
            context.read<ScanHistoryRepository>(),
          ),
        ),
        RepositoryProvider<ClearScanHistoryUseCase>(
          create: (context) => ClearScanHistoryUseCase(
            context.read<ScanHistoryRepository>(),
          ),
        ),
        RepositoryProvider<GetProfileUseCase>.value(value: getProfileUseCase),
        RepositoryProvider<SignOutUseCase>.value(value: signOutUseCase),
        RepositoryProvider<ThreatReportBlocFactory>.value(
          value: createThreatReportBloc,
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<LoginBloc>(
            create: (_) => LoginBloc(loginUseCase: loginUseCase),
          ),
          BlocProvider<RegisterBloc>(
            create: (_) => RegisterBloc(registerUseCase: registerUseCase),
          ),
        ],
        child: MaterialApp(
          title: 'ScamLens',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const LoginScreen(),
        ),
      ),
    );
  }
}
