import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../config/app_config.dart';
import 'api_exception.dart';

class Account {
  const Account({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.accessToken,
    required this.expiresAt,
  });

  final String userId;
  final String username;
  final String displayName;
  final String accessToken;
  final DateTime expiresAt;
}

class Peer {
  const Peer({
    required this.userId,
    required this.username,
    required this.displayName,
  });

  final String userId;
  final String username;
  final String displayName;
}

class PublicKeyInfo {
  const PublicKeyInfo({
    required this.userId,
    required this.username,
    required this.version,
    required this.algorithm,
    required this.publicKey,
  });

  final String userId;
  final String username;
  final int version;
  final String algorithm;
  final String publicKey;
}

class RemoteMessage {
  const RemoteMessage({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.envelopeVersion,
    required this.algorithm,
    required this.ciphertext,
    required this.nonce,
    required this.associatedData,
    required this.senderKeyVersion,
    required this.recipientKeyVersion,
    required this.clientMessageId,
    required this.createdAt,
  });

  final String id;
  final String senderId;
  final String recipientId;
  final int envelopeVersion;
  final String algorithm;
  final String ciphertext;
  final String nonce;
  final String? associatedData;
  final int? senderKeyVersion;
  final int? recipientKeyVersion;
  final String clientMessageId;
  final DateTime createdAt;
}

abstract class SecureChatApi {
  String? get token;

  set token(String? value);

  Future<Account> login(String username, String password);

  Future<void> logout();

  Future<List<Peer>> peers();

  Future<PublicKeyInfo?> publicKey(String userId);

  Future<void> registerPublicKey(String publicKey);

  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  });

  Future<void> send(Map<String, Object?> body);
}

class DioSecureChatApi implements SecureChatApi {
  DioSecureChatApi({
    String? baseUrl,
    SecurityContext? securityContext,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl ?? AppConfig.baseUrl,
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 20),
               sendTimeout: const Duration(seconds: 20),
               headers: {'Accept': 'application/json'},
               responseType: ResponseType.json,
               validateStatus: (status) => status != null && status < 600,
             ),
           ) {
    if (dio == null) {
      final context = securityContext ?? AppConfig.debugSecurityContext();
      _dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient(context: context);
          client.connectionTimeout = const Duration(seconds: 15);
          return client;
        },
      );
    }
  }

  final Dio _dio;

  @override
  String? token;

  @override
  Future<Account> login(String username, String password) async {
    final response = await _send(
      '/auth/login',
      data: {'username': username.trim(), 'password': password},
      authenticated: false,
    );
    _require(response, const {200});
    final body = _map(response.data);
    return Account(
      userId: _string(body, 'userId'),
      username: _string(body, 'username'),
      displayName: _string(body, 'displayName'),
      accessToken: _string(body, 'accessToken'),
      expiresAt: DateTime.parse(_string(body, 'expiresAt')),
    );
  }

  @override
  Future<void> logout() async {
    final response = await _send('/auth/logout');
    _require(response, const {204});
  }

  @override
  Future<List<Peer>> peers() async {
    final response = await _send('/users/peers', method: 'GET');
    _require(response, const {200});
    return _list(response.data).map((item) {
      final body = _map(item);
      return Peer(
        userId: _string(body, 'userId'),
        username: _string(body, 'username'),
        displayName: _string(body, 'displayName'),
      );
    }).toList();
  }

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async {
    final response = await _send('/users/$userId/public-key', method: 'GET');
    if (response.statusCode == 404) {
      return null;
    }
    _require(response, const {200});
    final body = _map(response.data);
    return PublicKeyInfo(
      userId: _string(body, 'userId'),
      username: _string(body, 'username'),
      version: _int(body, 'version'),
      algorithm: _string(body, 'algorithm'),
      publicKey: _string(body, 'publicKey'),
    );
  }

  @override
  Future<void> registerPublicKey(String publicKey) async {
    final response = await _send(
      '/users/public-key',
      data: {'algorithm': 'X25519', 'publicKey': publicKey},
    );
    _require(response, const {201});
  }

  @override
  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  }) async {
    final response = await _send(
      '/messages',
      method: 'GET',
      query: {'with': withUserId, 'limit': limit},
    );
    _require(response, const {200});
    return _list(response.data).map(_message).toList();
  }

  @override
  Future<void> send(Map<String, Object?> body) async {
    final response = await _send('/messages', data: body);
    _require(response, const {200, 201});
  }

  Future<Response<Object?>> _send(
    String path, {
    String method = 'POST',
    Object? data,
    Map<String, Object?>? query,
    bool authenticated = true,
  }) async {
    try {
      return await _dio.request<Object?>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: authenticated && token != null
              ? {'Authorization': 'Bearer $token'}
              : null,
        ),
      );
    } on DioException catch (error) {
      throw _fromDio(error);
    }
  }

  RemoteMessage _message(Object? item) {
    final body = _map(item);
    return RemoteMessage(
      id: _string(body, 'id'),
      senderId: _string(body, 'senderId'),
      recipientId: _string(body, 'recipientId'),
      envelopeVersion: _int(body, 'envelopeVersion'),
      algorithm: _string(body, 'algorithm'),
      ciphertext: _string(body, 'ciphertext'),
      nonce: body['nonce'] as String? ?? '',
      associatedData: body['associatedData'] as String?,
      senderKeyVersion: body['senderKeyVersion'] as int?,
      recipientKeyVersion: body['recipientKeyVersion'] as int?,
      clientMessageId: body['clientMessageId'] as String? ?? '',
      createdAt: DateTime.parse(_string(body, 'createdAt')),
    );
  }

  void _require(Response<Object?> response, Set<int> expected) {
    final status = response.statusCode ?? 0;
    if (expected.contains(status)) {
      return;
    }
    throw _fromBody(status, response.data);
  }

  ApiException _fromDio(DioException error) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const ApiException(
        message: 'The request timed out.',
        code: 'timeout',
      ),
      DioExceptionType.badCertificate => const ApiException(
        message: 'The secure connection could not be verified.',
        code: 'tls',
      ),
      _ => const ApiException(
        message: 'The server is unavailable.',
        code: 'network',
      ),
    };
  }

  ApiException _fromBody(int status, Object? data) {
    final body = data is Map
        ? data.cast<String, Object?>()
        : const <String, Object?>{};
    final code = body['code'] as String? ?? 'request_failed';
    final title = body['title'] as String?;
    final message = switch (code) {
      'invalid_credentials' => 'The username or password is incorrect.',
      'unauthorized' => 'Your session has ended. Sign in again.',
      'rate_limited' =>
        'Too many sign-in attempts. Wait a minute and try again.',
      'public_key_not_found' =>
        'This contact has not registered an encryption key.',
      'recipient_not_found' => 'That contact is not available.',
      _ =>
        title == null || title.length > 180
            ? 'The request could not be completed.'
            : title,
    };
    return ApiException(message: message, status: status, code: code);
  }

  Map<String, Object?> _map(Object? value) {
    if (value is Map<String, Object?>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    if (value is String) {
      final decoded = jsonDecode(value);
      return _map(decoded);
    }
    throw const ApiException(
      message: 'The server returned an unexpected response.',
      code: 'invalid_response',
    );
  }

  List<Object?> _list(Object? value) {
    if (value is List) {
      return value;
    }
    throw const ApiException(
      message: 'The server returned an unexpected response.',
      code: 'invalid_response',
    );
  }

  String _string(Map<String, Object?> body, String key) {
    final value = body[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    throw const ApiException(
      message: 'The server returned an unexpected response.',
      code: 'invalid_response',
    );
  }

  int _int(Map<String, Object?> body, String key) {
    final value = body[key];
    if (value is int) {
      return value;
    }
    throw const ApiException(
      message: 'The server returned an unexpected response.',
      code: 'invalid_response',
    );
  }
}
