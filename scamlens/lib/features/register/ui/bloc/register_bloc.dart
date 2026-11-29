import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scamlens/features/auth/domain/auth_failure.dart';
import 'package:scamlens/features/auth/domain/entities/profile.dart';
import 'package:scamlens/features/auth/domain/usescases/register_usecase.dart';

abstract class RegisterEvent {}

class OnRegisterSubmittedEvent extends RegisterEvent {
  final String name;
  final String lastName;
  final String email;
  final String password;

  OnRegisterSubmittedEvent({
    required this.name,
    required this.lastName,
    required this.email,
    required this.password,
  });
}

abstract class RegisterState {}

class RegisterIdleState extends RegisterState {}

class RegisterLoadingState extends RegisterState {}

class RegisterErrorState extends RegisterState {
  final String errorMessage;
  RegisterErrorState({required this.errorMessage});
}

class RegisterSuccessState extends RegisterState {
  final Profile profile;
  RegisterSuccessState({
    required this.profile,
  });
}

class RegisterBloc extends Bloc<RegisterEvent, RegisterState> {
  final RegisterUseCase registerUseCase;

  RegisterBloc({required this.registerUseCase}) : super(RegisterIdleState()) {
    on<OnRegisterSubmittedEvent>(_onRegisterSubmitted);
  }

  Future<void> _onRegisterSubmitted(
    OnRegisterSubmittedEvent event,
    Emitter<RegisterState> emit,
  ) async {
    emit(RegisterLoadingState());
    try {
      final profile = await registerUseCase(
        name: event.name,
        lastName: event.lastName,
        email: event.email,
        password: event.password,
      );
      emit(RegisterSuccessState(
        profile: profile,
      ));
    } catch (error) {
      final message = switch (error) {
        AuthFailure.emailAlreadyRegistered => 'User already registered',
        AuthFailure.weakPassword => 'Password must contain at least 6 characters.',
        AuthFailure.sessionRequired => 'No authenticated user',
        _ => 'User registration failed.',
      };
      emit(RegisterErrorState(errorMessage: message));
    }
  }
}
