/// Error esperado con mensaje legible en español (REST o ack de Socket.IO).
final class AppException implements Exception {
  const AppException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}
