sealed class BackendException implements Exception {
  const BackendException(this.code, this.message, [this.cause]);

  final String code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'BackendException($code): $message';
}

final class ValidationException extends BackendException {
  const ValidationException(super.code, super.message);
}

final class NotFoundException extends BackendException {
  const NotFoundException(String entity)
    : super('NOT_FOUND', '$entity was not found.');
}

final class ConcurrentReviewException extends BackendException {
  const ConcurrentReviewException()
    : super(
        'REVIEW_CONFLICT',
        'The card changed in the meantime. Reload the review.',
      );
}

final class ApiException extends BackendException {
  const ApiException(super.code, super.message, this.statusCode, [super.cause]);

  final int statusCode;
}

final class EncryptionException extends BackendException {
  const EncryptionException(super.code, super.message, [super.cause]);
}

final class SyncConflictException extends BackendException {
  const SyncConflictException(String entityId)
    : super(
        'UNRESOLVED_CONFLICT',
        'Resolve the sync conflict for $entityId before editing it.',
      );
}
