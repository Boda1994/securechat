import 'dart:convert';

import '../crypto/secure_chat_protocol.dart';
import '../network/secure_chat_api.dart';
import 'key_value_store.dart';

class StoredTrust {
  const StoredTrust({
    required this.publicKey,
    required this.verifiedAt,
    this.previousPublicKey,
  });

  final String publicKey;
  final DateTime verifiedAt;
  final String? previousPublicKey;
}

class AccountStore {
  AccountStore(this._keys);

  final KeyValueStore _keys;

  Future<void> saveSession(Account account) async {
    await _keys.write('session.token', account.accessToken);
    await _keys.write('session.userId', account.userId);
    await _keys.write('session.username', account.username);
    await _keys.write('session.displayName', account.displayName);
    await _keys.write(
      'session.expiresAt',
      account.expiresAt.toUtc().toIso8601String(),
    );
  }

  Future<Account?> readSession() async {
    final token = await _keys.read('session.token');
    final userId = await _keys.read('session.userId');
    final username = await _keys.read('session.username');
    final displayName = await _keys.read('session.displayName');
    final expiresAt = await _keys.read('session.expiresAt');
    if (token == null ||
        userId == null ||
        username == null ||
        displayName == null ||
        expiresAt == null) {
      return null;
    }
    final parsed = DateTime.tryParse(expiresAt);
    if (parsed == null) {
      return null;
    }
    return Account(
      userId: userId,
      username: username,
      displayName: displayName,
      accessToken: token,
      expiresAt: parsed,
    );
  }

  Future<void> clearSession() async {
    for (final key in [
      'session.token',
      'session.userId',
      'session.username',
      'session.displayName',
      'session.expiresAt',
    ]) {
      await _keys.delete(key);
    }
  }

  Future<void> saveIdentity(String userId, LocalIdentity identity) async {
    final prefix = _identity(userId);
    final privateKey = base64Encode(identity.privateKey);
    await _keys.write('$prefix.private', privateKey);
    await _keys.write('$prefix.public', identity.publicKeyBase64);
    final storedPrivate = await _keys.read('$prefix.private');
    final storedPublic = await _keys.read('$prefix.public');
    if (storedPrivate != privateKey ||
        storedPublic != identity.publicKeyBase64) {
      throw StateError('The identity key could not be stored on this device.');
    }
  }

  Future<LocalIdentity?> readIdentity(
    String userId,
    SecureChatProtocol protocol,
  ) async {
    final prefix = _identity(userId);
    final privateKey = await _keys.read('$prefix.private');
    final publicKey = await _keys.read('$prefix.public');
    if (privateKey == null || publicKey == null) {
      return null;
    }
    try {
      final identity = await protocol.identityFromPrivateKey(
        base64Decode(privateKey),
      );
      if (identity.publicKeyBase64 != publicKey) {
        return null;
      }
      return identity;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveTrust({
    required String userId,
    required String peerId,
    required String publicKey,
    String? previousPublicKey,
  }) async {
    final prefix = _trust(userId, peerId);
    await _keys.write('$prefix.public', publicKey);
    await _keys.write(
      '$prefix.verifiedAt',
      DateTime.now().toUtc().toIso8601String(),
    );
    if (previousPublicKey == null || previousPublicKey == publicKey) {
      await _keys.delete('$prefix.previous');
    } else {
      await _keys.write('$prefix.previous', previousPublicKey);
    }
  }

  Future<StoredTrust?> readTrust(String userId, String peerId) async {
    final prefix = _trust(userId, peerId);
    final publicKey = await _keys.read('$prefix.public');
    final verifiedAt = await _keys.read('$prefix.verifiedAt');
    if (publicKey == null || verifiedAt == null) {
      return null;
    }
    final parsed = DateTime.tryParse(verifiedAt);
    if (parsed == null) {
      return null;
    }
    return StoredTrust(
      publicKey: publicKey,
      verifiedAt: parsed,
      previousPublicKey: await _keys.read('$prefix.previous'),
    );
  }

  String _identity(String userId) => 'identity.${userId.trim().toLowerCase()}';

  String _trust(String userId, String peerId) =>
      'trust.${userId.trim().toLowerCase()}.${peerId.trim().toLowerCase()}';
}
