import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/core/crypto/secure_chat_protocol.dart';

void main() {
  final protocol = SecureChatProtocol();
  const aliceId = '019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f';
  const bobId = '019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60';

  test('two participants derive the same shared conversation and can read both directions', () async {
    final alice = await protocol.generateIdentity();
    final bob = await protocol.generateIdentity();
    final restored = await protocol.identityFromPrivateKey(alice.privateKey);
    expect(restored.publicKeyBase64, alice.publicKeyBase64);

    final aliceToBob = await protocol.seal(
      text: 'Hello Bob',
      senderId: aliceId,
      recipientId: bobId,
      sender: alice,
      recipientPublicKey: bob.publicKey,
      clientMessageId: 'alice-message-1',
      sentAt: DateTime.utc(2026, 11, 30, 10, 30),
    );
    final bobToAlice = await protocol.seal(
      text: 'Hi Alice 👋',
      senderId: bobId,
      recipientId: aliceId,
      sender: bob,
      recipientPublicKey: alice.publicKey,
      clientMessageId: 'bob-message-1',
      sentAt: DateTime.utc(2026, 11, 30, 10, 31),
    );

    final aliceReadsOwn = await protocol.open(
      envelope: aliceToBob,
      senderId: aliceId,
      recipientId: bobId,
      identity: alice,
      localUserId: aliceId,
      peerUserId: bobId,
      peerPublicKey: bob.publicKey,
    );
    final bobReadsAlice = await protocol.open(
      envelope: aliceToBob,
      senderId: aliceId,
      recipientId: bobId,
      identity: bob,
      localUserId: bobId,
      peerUserId: aliceId,
      peerPublicKey: alice.publicKey,
    );
    final aliceReadsBob = await protocol.open(
      envelope: bobToAlice,
      senderId: bobId,
      recipientId: aliceId,
      identity: alice,
      localUserId: aliceId,
      peerUserId: bobId,
      peerPublicKey: bob.publicKey,
    );

    expect(aliceReadsOwn.text, 'Hello Bob');
    expect(bobReadsAlice.text, 'Hello Bob');
    expect(aliceReadsBob.text, 'Hi Alice 👋');
    expect(aliceReadsOwn.sentAt, DateTime.utc(2026, 11, 30, 10, 30));
  });

  test('unicode survives encryption and nonces are unique', () async {
    final alice = await protocol.generateIdentity();
    final bob = await protocol.generateIdentity();
    const text = 'Hello مرحبا 🔐';
    final first = await protocol.seal(
      text: text,
      senderId: aliceId,
      recipientId: bobId,
      sender: alice,
      recipientPublicKey: bob.publicKey,
      clientMessageId: 'unicode-1',
    );
    final second = await protocol.seal(
      text: text,
      senderId: aliceId,
      recipientId: bobId,
      sender: alice,
      recipientPublicKey: bob.publicKey,
      clientMessageId: 'unicode-2',
    );
    expect(first.nonce, isNot(second.nonce));
    expect(first.ciphertext, isNot(second.ciphertext));
    final opened = await protocol.open(
      envelope: first,
      senderId: aliceId,
      recipientId: bobId,
      identity: bob,
      localUserId: bobId,
      peerUserId: aliceId,
      peerPublicKey: alice.publicKey,
    );
    expect(opened.text, text);
  });

  test(
    'wrong key, tampered ciphertext, and tampered metadata are rejected',
    () async {
      final alice = await protocol.generateIdentity();
      final bob = await protocol.generateIdentity();
      final stranger = await protocol.generateIdentity();
      final sealed = await protocol.seal(
        text: 'secret',
        senderId: aliceId,
        recipientId: bobId,
        sender: alice,
        recipientPublicKey: bob.publicKey,
        clientMessageId: 'message-1',
      );

      expect(
        () => protocol.open(
          envelope: sealed,
          senderId: aliceId,
          recipientId: bobId,
          identity: stranger,
          localUserId: bobId,
          peerUserId: aliceId,
          peerPublicKey: alice.publicKey,
        ),
        throwsA(isA<ProtocolException>()),
      );

      final cipherBytes = base64Decode(sealed.ciphertext);
      cipherBytes[0] ^= 0x01;
      final tamperedCipher = SealedEnvelope(
        ciphertext: base64Encode(cipherBytes),
        nonce: sealed.nonce,
        associatedData: sealed.associatedData,
        clientMessageId: sealed.clientMessageId,
      );
      expect(
        () => protocol.open(
          envelope: tamperedCipher,
          senderId: aliceId,
          recipientId: bobId,
          identity: bob,
          localUserId: bobId,
          peerUserId: aliceId,
          peerPublicKey: alice.publicKey,
        ),
        throwsA(isA<ProtocolException>()),
      );

      final tamperedMetadata = SealedEnvelope(
        ciphertext: sealed.ciphertext,
        nonce: sealed.nonce,
        associatedData: sealed.associatedData.replaceFirst(aliceId, bobId),
        clientMessageId: sealed.clientMessageId,
      );
      expect(
        () => protocol.open(
          envelope: tamperedMetadata,
          senderId: aliceId,
          recipientId: bobId,
          identity: bob,
          localUserId: bobId,
          peerUserId: aliceId,
          peerPublicKey: alice.publicKey,
        ),
        throwsA(isA<ProtocolException>()),
      );
    },
  );

  test('unusable X25519 public keys are rejected before encryption', () async {
    final alice = await protocol.generateIdentity();
    Future<void> sealTo(List<int> publicKey) {
      return protocol.seal(
        text: 'should not seal',
        senderId: aliceId,
        recipientId: bobId,
        sender: alice,
        recipientPublicKey: publicKey,
        clientMessageId: 'rejected-key',
      );
    }

    expect(sealTo(List<int>.filled(32, 0)), throwsA(isA<ProtocolException>()));
    expect(sealTo(const [1, 2, 3]), throwsA(isA<ProtocolException>()));
  });

  test(
    'fingerprints are stable for both participants and change with a key',
    () async {
      final alice = await protocol.generateIdentity();
      final bob = await protocol.generateIdentity();
      final other = await protocol.generateIdentity();
      final forward = await protocol.fingerprint(
        userIdA: aliceId,
        publicKeyA: alice.publicKey,
        userIdB: bobId,
        publicKeyB: bob.publicKey,
      );
      final reverse = await protocol.fingerprint(
        userIdA: bobId,
        publicKeyA: bob.publicKey,
        userIdB: aliceId,
        publicKeyB: alice.publicKey,
      );
      final changed = await protocol.fingerprint(
        userIdA: aliceId,
        publicKeyA: alice.publicKey,
        userIdB: bobId,
        publicKeyB: other.publicKey,
      );
      expect(forward, reverse);
      expect(forward, isNot(changed));
      expect(SecureChatProtocol.groupedFingerprint(forward), contains(' '));
    },
  );
}
