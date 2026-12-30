/// A failed API call: a network problem, an HTTP error, or a response whose
/// `success` flag is false.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.errors = const {},
  });

  final String message;

  /// HTTP status, or null when the request never reached the server.
  final int? statusCode;

  /// Field errors from a 422 response, keyed by field (e.g. `items[0].qty`).
  final Map<String, String> errors;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 422;
  bool get isRateLimited => statusCode == 429;
  bool get isNetwork => statusCode == null;

  @override
  String toString() => message;
}

/// The stored session is missing, expired or was ended on the server.
class SessionExpiredException extends ApiException {
  const SessionExpiredException([
    super.message = 'Your session has expired. Please sign in again.',
  ]) : super(statusCode: 401);
}
