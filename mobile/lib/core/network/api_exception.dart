class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.status = 0,
    this.code = 'network',
  });

  final String message;
  final int status;
  final String code;

  bool get isUnauthorized => status == 401;

  @override
  String toString() => message;
}
