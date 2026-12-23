/// Exception thrown when authentication credentials or refresh tokens expire or are revoked.
class SessionExpiredException implements Exception {
  final String message;
  final String? code;

  const SessionExpiredException([
    this.message = 'Session expired. Please log in again.',
    this.code,
  ]);

  @override
  String toString() => message;
}
