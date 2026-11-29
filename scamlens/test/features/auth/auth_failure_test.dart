import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scamlens/features/auth/data/datasources/supabase_auth_datasource.dart';
import 'package:scamlens/features/auth/data/datasources/supabase_profile_datasource.dart';
import 'package:scamlens/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:scamlens/features/auth/data/repositories/profile_repository_impl.dart';
import 'package:scamlens/features/auth/domain/auth_failure.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/usescases/get_profile_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/login_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/register_usecase.dart';
import 'package:scamlens/features/auth/domain/usescases/sign_out_usecase.dart';
import 'package:scamlens/features/home/ui/bloc/profile_bloc.dart';
import 'package:scamlens/features/login/ui/bloc/login_bloc.dart';
import 'package:scamlens/features/register/ui/bloc/register_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _email = 'user@example.com';
const _password = 'example-password';
const _userId = '1d471627-7c96-45f0-a55b-20f25974f442';
const _internalMessage = 'Internal provider diagnostic';

void main() {
  late SupabaseClient client;
  late AuthRepositoryImpl auth;
  late ProfileRepositoryImpl profiles;
  late Map<String, String> response;
  late int status;

  setUp(() {
    status = 400;
    response = {'message': _internalMessage};
    final httpClient = MockClient((request) async {
      return http.Response(
        jsonEncode(response),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    client = SupabaseClient(
      'https://scamlens.example',
      'fake-project-key',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(httpClient.close);
    addTearDown(client.dispose);
    auth = AuthRepositoryImpl(SupabaseAuthDatasource(client: client));
    profiles = ProfileRepositoryImpl(SupabaseProfileDatasource(client: client));
  });

  for (final (code, expected) in [
    ('invalid_credentials', AuthFailure.invalidCredentials),
    ('email_exists', AuthFailure.emailAlreadyRegistered),
    ('user_already_exists', AuthFailure.emailAlreadyRegistered),
    ('email_not_confirmed', AuthFailure.emailNotConfirmed),
    ('weak_password', AuthFailure.weakPassword),
    ('session_not_found', AuthFailure.sessionRequired),
    ('unknown_error', AuthFailure.operationFailed),
  ]) {
    test('translates Auth code $code into a domain failure', () async {
      response['error_code'] = code;
      await expectLater(
        auth.signIn(email: _email, password: _password),
        throwsA(expected),
      );
    });
  }

  test('translates PostgREST profile read and write failures', () async {
    status = 403;
    response['code'] = '42501';
    final profile = Profile(
      id: _userId,
      name: 'Example',
      lastName: 'User',
      email: _email,
      active: true,
      createdIn: DateTime.utc(2026),
    );

    await expectLater(
      profiles.getProfile(_userId),
      throwsA(AuthFailure.operationFailed),
    );
    await expectLater(
      profiles.createProfile(profile),
      throwsA(AuthFailure.operationFailed),
    );
  });

  test(
    'RegisterBloc presents a stable message for a duplicate account',
    () async {
      response['error_code'] = 'user_already_exists';
      final bloc = RegisterBloc(
        registerUseCase: RegisterUseCase(
          authRepository: auth,
          profileRepository: profiles,
        ),
      );
      addTearDown(bloc.close);
      final failure = bloc.stream.firstWhere(
        (state) => state is RegisterErrorState,
      );

      bloc.add(
        OnRegisterSubmittedEvent(
          name: 'Example',
          lastName: 'User',
          email: _email,
          password: _password,
        ),
      );

      expect(
        (await failure as RegisterErrorState).errorMessage,
        'User already registered',
      );
    },
  );

  for (final (code, message) in [
    ('invalid_credentials', 'Invalid login credentials'),
    ('unknown_error', 'Unable to sign in. Please try again.'),
  ]) {
    test('LoginBloc presents a safe message for $code', () async {
      response['error_code'] = code;
      final bloc = LoginBloc(
        loginUseCase: LoginUseCase(
          authRepository: auth,
          profileRepository: profiles,
        ),
      );
      addTearDown(bloc.close);
      final failure = bloc.stream.firstWhere(
        (state) => state.status == LoginStatus.failure,
      );

      bloc.add(LoginSubmitted(email: _email, password: _password));

      expect((await failure).errorMessage, message);
    });
  }

  test(
    'ProfileBloc distinguishes missing sessions from profile read failures',
    () async {
      final bloc = ProfileBloc(
        getProfileUseCase: GetProfileUseCase(profiles, auth),
        signOutUseCase: SignOutUseCase(auth),
      );
      addTearDown(bloc.close);

      final missingSession = bloc.stream.firstWhere(
        (state) => state is ProfileErrorState,
      );
      bloc.add(LoadProfileEvent());
      expect(
        (await missingSession as ProfileErrorState).errorMessage,
        'No authenticated user',
      );

      status = 403;
      response['code'] = '42501';
      final readFailed = bloc.stream.firstWhere(
        (state) => state is ProfileErrorState,
      );
      bloc.add(LoadProfileEvent(userId: _userId));
      expect(
        (await readFailed as ProfileErrorState).errorMessage,
        'Unable to load profile. Please try again.',
      );
    },
  );

  test('ProfileBloc presents a safe message when sign-out fails', () async {
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': 'fake-session-token',
        'token_type': 'bearer',
        'user': {'id': _userId, 'aud': 'authenticated'},
      }),
    );
    response['error_code'] = 'unknown_error';
    final bloc = ProfileBloc(
      getProfileUseCase: GetProfileUseCase(profiles, auth),
      signOutUseCase: SignOutUseCase(auth),
    );
    addTearDown(bloc.close);
    final failure = bloc.stream.firstWhere(
      (state) => state is ProfileErrorState,
    );

    bloc.add(SignOutRequestedEvent());

    expect(
      (await failure as ProfileErrorState).errorMessage,
      'Unable to sign out. Please try again.',
    );
  });
}
