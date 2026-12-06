import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Envelope version 1.
///
/// The server stores this envelope and never sees the plaintext. Both
/// participants derive the same directional key:
///
/// 1. X25519(identity private key, peer public key) -> shared secret.
/// 2. HKDF-SHA256 with a fixed domain-separation salt and an info string that
///    binds the protocol, the sender, the recipient, and both public keys.
/// 3. AES-256-GCM with a fresh 12-byte random nonce.
///
/// Associated data is rebuilt from the trusted protocol fields. The copy
/// stored by the server is compared with that reconstruction and is never
/// used as the AES-GCM input by itself.
class SecureChatProtocol {
  SecureChatProtocol({
    X25519? exchange,
    AesGcm? cipher,
    Hkdf? hkdf,
    HashAlgorithm? fingerprintHash,
  }) : _exchange = exchange ?? X25519(),
       _cipher = cipher ?? AesGcm.with256bits(),
       _hkdf = hkdf ?? Hkdf(hmac: Hmac.sha256(), outputLength: 32),
       _fingerprintHash = fingerprintHash ?? Sha256();

  static const envelopeVersion = 1;
  static const keyVersion = 1;
  static const publicKeyAlgorithm = 'X25519';
  static const messageAlgorithm = 'X25519-HKDF-SHA256-AES-256-GCM';
  static const hkdfSaltLabel = 'securechat-hkdf-salt-v1';
  static const hkdfInfoLabel = 'securechat-hkdf-v1';
  static const aadLabel = 'securechat-aad-v1';
  static const fingerprintLabel = 'securechat-fingerprint-v1';
  static const macLength = 16;

  final X25519 _exchange;
  final AesGcm _cipher;
  final Hkdf _hkdf;
  final HashAlgorithm _fingerprintHash;

  Future<LocalIdentity> generateIdentity() async {
    final pair = await _exchange.newKeyPair();
    return _identityFromPair(pair);
  }

  Future<LocalIdentity> identityFromPrivateKey(List<int> privateKey) async {
    if (privateKey.length != 32) {
      throw ProtocolException(
        'The stored identity key has an unexpected length.',
      );
    }
    final pair = await _exchange.newKeyPairFromSeed(privateKey);
    return _identityFromPair(pair);
  }

  Future<SealedEnvelope> seal({
    required String text,
    required String senderId,
    required String recipientId,
    required LocalIdentity sender,
    required List<int> recipientPublicKey,
    required String clientMessageId,
    DateTime? sentAt,
  }) async {
    final stamped = (sentAt ?? DateTime.now()).toUtc();
    final aad = canonicalAssociatedData(
      senderId: senderId,
      recipientId: recipientId,
      clientMessageId: clientMessageId,
    );
    final key = await _directionalKey(
      identity: sender,
      peerPublicKey: recipientPublicKey,
      senderId: senderId,
      recipientId: recipientId,
      senderPublicKey: sender.publicKey,
      recipientPublicKey: recipientPublicKey,
    );
    final payload = utf8.encode(
      jsonEncode({
        'v': envelopeVersion,
        'text': text,
        'sentAt': stamped.toIso8601String(),
      }),
    );
    final box = await _cipher.encrypt(
      payload,
      secretKey: key,
      aad: utf8.encode(aad),
    );
    final combined = Uint8List(box.cipherText.length + box.mac.bytes.length)
      ..setAll(0, box.cipherText)
      ..setAll(box.cipherText.length, box.mac.bytes);
    return SealedEnvelope(
      ciphertext: base64Encode(combined),
      nonce: base64Encode(box.nonce),
      associatedData: aad,
      clientMessageId: clientMessageId,
    );
  }

  Future<OpenedMessage> open({
    required SealedEnvelope envelope,
    required String senderId,
    required String recipientId,
    required LocalIdentity identity,
    required String localUserId,
    required String peerUserId,
    required List<int> peerPublicKey,
  }) async {
    if (envelope.envelopeVersion != envelopeVersion ||
        envelope.algorithm != messageAlgorithm) {
      throw ProtocolException(
        'This message uses an unsupported encryption version.',
      );
    }
    if (envelope.senderKeyVersion != keyVersion ||
        envelope.recipientKeyVersion != keyVersion) {
      throw ProtocolException('This message uses an unsupported key version.');
    }
    final local = _id(localUserId);
    final peer = _id(peerUserId);
    final sender = _id(senderId);
    final recipient = _id(recipientId);
    final involvesLocal =
        (sender == local && recipient == peer) ||
        (sender == peer && recipient == local);
    if (!involvesLocal) {
      throw ProtocolException(
        'This message does not belong to the open conversation.',
      );
    }

    final expectedAad = canonicalAssociatedData(
      senderId: sender,
      recipientId: recipient,
      clientMessageId: envelope.clientMessageId,
    );
    if (envelope.associatedData != expectedAad) {
      throw ProtocolException(
        'The message metadata did not match the protected context.',
      );
    }

    final senderPublic = sender == local ? identity.publicKey : peerPublicKey;
    final recipientPublic = recipient == local
        ? identity.publicKey
        : peerPublicKey;
    final key = await _directionalKey(
      identity: identity,
      peerPublicKey: peerPublicKey,
      senderId: sender,
      recipientId: recipient,
      senderPublicKey: senderPublic,
      recipientPublicKey: recipientPublic,
    );
    final combined = base64Decode(envelope.ciphertext);
    final nonce = base64Decode(envelope.nonce);
    if (combined.length <= macLength || nonce.length != 12) {
      throw ProtocolException('The encrypted envelope is incomplete.');
    }
    final cipherText = combined.sublist(0, combined.length - macLength);
    final mac = combined.sublist(combined.length - macLength);
    try {
      final clear = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
        aad: utf8.encode(expectedAad),
      );
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map ||
          decoded['v'] != envelopeVersion ||
          decoded['text'] is! String) {
        throw ProtocolException(
          'The decrypted payload was not a SecureChat message.',
        );
      }
      final sentAt = DateTime.tryParse(decoded['sentAt'] as String? ?? '');
      if (sentAt == null) {
        throw ProtocolException(
          'The decrypted payload was not a SecureChat message.',
        );
      }
      return OpenedMessage(
        text: decoded['text'] as String,
        sentAt: sentAt.toUtc(),
      );
    } on SecretBoxAuthenticationError {
      throw ProtocolException('The message failed authentication.');
    } on FormatException {
      throw ProtocolException('The encrypted envelope is incomplete.');
    }
  }

  String canonicalAssociatedData({
    required String senderId,
    required String recipientId,
    required String clientMessageId,
  }) {
    return [
      aadLabel,
      '$envelopeVersion',
      messageAlgorithm,
      _id(senderId),
      _id(recipientId),
      '$keyVersion',
      '$keyVersion',
      clientMessageId,
    ].join('|');
  }

  Future<String> fingerprint({
    required String userIdA,
    required List<int> publicKeyA,
    required String userIdB,
    required List<int> publicKeyB,
  }) async {
    final first = '${_id(userIdA)}:${base64Encode(publicKeyA)}';
    final second = '${_id(userIdB)}:${base64Encode(publicKeyB)}';
    final ordered = [first, second]..sort();
    final input = '$fingerprintLabel\n${ordered[0]}\n${ordered[1]}';
    final digest = await _fingerprintHash.hash(utf8.encode(input));
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }

  static String groupedFingerprint(String hex) {
    final groups = <String>[];
    for (var index = 0; index < hex.length; index += 4) {
      final end = index + 4 > hex.length ? hex.length : index + 4;
      groups.add(hex.substring(index, end));
    }
    final lines = <String>[];
    for (var index = 0; index < groups.length; index += 4) {
      final end = index + 4 > groups.length ? groups.length : index + 4;
      lines.add(groups.sublist(index, end).join(' '));
    }
    return lines.join('\n');
  }

  Future<SecretKey> _directionalKey({
    required LocalIdentity identity,
    required List<int> peerPublicKey,
    required String senderId,
    required String recipientId,
    required List<int> senderPublicKey,
    required List<int> recipientPublicKey,
  }) async {
    _requireX25519PublicKey(peerPublicKey);
    final pair = await _exchange.newKeyPairFromSeed(identity.privateKey);
    final shared = await _exchange.sharedSecretKey(
      keyPair: pair,
      remotePublicKey: SimplePublicKey(peerPublicKey, type: KeyPairType.x25519),
    );
    final sharedBytes = await shared.extractBytes();
    if (_isAllZero(sharedBytes)) {
      throw ProtocolException(
        'The key agreement produced an unusable shared secret.',
      );
    }
    final info = BytesBuilder(copy: false)
      ..add(utf8.encode(hkdfInfoLabel))
      ..addByte(0)
      ..add(utf8.encode(_id(senderId)))
      ..addByte(0)
      ..add(utf8.encode(_id(recipientId)))
      ..addByte(0)
      ..add(senderPublicKey)
      ..addByte(0)
      ..add(recipientPublicKey);
    return _hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode(hkdfSaltLabel),
      info: info.toBytes(),
    );
  }

  Future<LocalIdentity> _identityFromPair(SimpleKeyPair pair) async {
    final data = await pair.extract();
    final public = await pair.extractPublicKey();
    if (data.bytes.length != 32 || public.bytes.length != 32) {
      throw ProtocolException('The identity key pair was not an X25519 key.');
    }
    return LocalIdentity(
      Uint8List.fromList(data.bytes),
      Uint8List.fromList(public.bytes),
    );
  }

  static String _id(String value) => value.trim().toLowerCase();

  static void _requireX25519PublicKey(List<int> publicKey) {
    if (publicKey.length != 32 || _isAllZero(publicKey)) {
      throw ProtocolException(
        'The contact public key is not a usable X25519 key.',
      );
    }
  }

  static bool _isAllZero(List<int> bytes) {
    for (final byte in bytes) {
      if (byte != 0) {
        return false;
      }
    }
    return bytes.isNotEmpty;
  }
}

class LocalIdentity {
  const LocalIdentity(this.privateKey, this.publicKey);

  final Uint8List privateKey;
  final Uint8List publicKey;

  String get publicKeyBase64 => base64Encode(publicKey);
}

class SealedEnvelope {
  const SealedEnvelope({
    required this.ciphertext,
    required this.nonce,
    required this.associatedData,
    required this.clientMessageId,
    this.envelopeVersion = SecureChatProtocol.envelopeVersion,
    this.algorithm = SecureChatProtocol.messageAlgorithm,
    this.senderKeyVersion = SecureChatProtocol.keyVersion,
    this.recipientKeyVersion = SecureChatProtocol.keyVersion,
  });

  final int envelopeVersion;
  final String algorithm;
  final String ciphertext;
  final String nonce;
  final String associatedData;
  final int senderKeyVersion;
  final int recipientKeyVersion;
  final String clientMessageId;

  Map<String, Object?> toJson(String recipientId) {
    return {
      'recipientId': recipientId,
      'envelopeVersion': envelopeVersion,
      'algorithm': algorithm,
      'ciphertext': ciphertext,
      'nonce': nonce,
      'associatedData': associatedData,
      'senderKeyVersion': senderKeyVersion,
      'recipientKeyVersion': recipientKeyVersion,
      'clientMessageId': clientMessageId,
      'extensions': {'protocol': 'securechat-v1'},
    };
  }
}

class OpenedMessage {
  const OpenedMessage({required this.text, required this.sentAt});

  final String text;
  final DateTime sentAt;
}

class ProtocolException implements Exception {
  ProtocolException(this.message);

  final String message;

  @override
  String toString() => message;
}
