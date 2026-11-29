enum AuthFailure implements Exception {
  invalidCredentials,
  emailAlreadyRegistered,
  emailNotConfirmed,
  weakPassword,
  sessionRequired,
  operationFailed,
}
