import 'package:scamlens/features/auth/data/datasources/supabase_profile_datasource.dart';
import 'package:scamlens/features/auth/domain/auth_failure.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/repositories/profile_repository.dart';

/// Implementa el contrato ProfileRepository usando SupabaseProfileDatasource.
class ProfileRepositoryImpl implements ProfileRepository {
  final SupabaseProfileDatasource datasource;

  ProfileRepositoryImpl(this.datasource);

  @override
  Future<void> createProfile(Profile profile) async {
    try {
      await datasource.createProfile(profile);
    } on Exception {
      throw AuthFailure.operationFailed;
    }
  }

  @override
  Future<Profile> getProfile(String id) async {
    try {
      return await datasource.getProfile(id);
    } on Exception {
      throw AuthFailure.operationFailed;
    }
  }
}
