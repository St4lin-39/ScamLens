import 'package:scamlens/features/auth/data/datasources/supabase_auth_datasource.dart';
import 'package:scamlens/features/auth/domain/auth_failure.dart';
import 'package:scamlens/features/auth/domain/entities/user_entity.dart';
import 'package:scamlens/features/auth/domain/repositories/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepositoryImpl implements AuthRepository {
  final SupabaseAuthDatasource datasource;

  AuthRepositoryImpl(this.datasource);

  @override
  String? getCurrentUserId() {
    return datasource.getCurrentUserId();
  }

  @override
  Future<UserEntity> signUp({required String email, required String password}) {
    return _translateFailure(
      () => datasource.signUp(email: email, password: password),
    );
  }

  @override
  Future<UserEntity> signIn({required String email, required String password}) {
    return _translateFailure(
      () => datasource.signIn(email: email, password: password),
    );
  }

  @override
  Future<void> signOut() {
    return _translateFailure(datasource.signOut);
  }

  Future<T> _translateFailure<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on AuthSessionMissingException {
      throw AuthFailure.sessionRequired;
    } on AuthException catch (error) {
      throw switch (error.code) {
        'invalid_credentials' => AuthFailure.invalidCredentials,
        'email_exists' || 'user_already_exists' =>
          AuthFailure.emailAlreadyRegistered,
        'email_not_confirmed' => AuthFailure.emailNotConfirmed,
        'weak_password' => AuthFailure.weakPassword,
        'session_not_found' || 'session_expired' => AuthFailure.sessionRequired,
        _ => AuthFailure.operationFailed,
      };
    } on AuthFailure {
      rethrow;
    } on Exception {
      throw AuthFailure.operationFailed;
    }
  }
}
