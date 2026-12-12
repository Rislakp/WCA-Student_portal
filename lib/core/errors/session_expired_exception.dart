/// Exception thrown when authentication credentials or refresh tokens expire or are revoked.
class SessionExpiredException implements Exception {
  final String message;
  final String? code;

  const SessionExpiredException([
    this.message = 'Session expired. Please log in again.',
    this.code,
  ]);

  bool get isAccountRemoved =>
      code?.trim().toUpperCase() == 'ACCOUNT_REMOVED';

  @override
  String toString() => message;
}
