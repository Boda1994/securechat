import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/core/crypto/secure_chat_protocol.dart';
import 'package:securechat/core/network/api_exception.dart';
import 'package:securechat/core/network/secure_chat_api.dart';
import 'package:securechat/core/storage/key_value_store.dart';
import 'package:securechat/features/chat/chat_controller.dart';
import 'package:securechat/features/session/session_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a revoked session is cleared and the identity key remains', () async {
    final store = MemoryKeyValueStore();
    final protocol = SecureChatProtocol();
    final identity = await protocol.generateIdentity();
    await store.write(
      'identity.alice-id.private',
      base64Encode(identity.privateKey),
    );
    await store.write('identity.alice-id.public', identity.publicKeyBase64);
    await store.write('session.token', 'expired-token');
    await store.write('session.userId', 'alice-id');
    await store.write('session.username', 'alice');
    await store.write('session.displayName', 'Alice');
    await store.write(
      'session.expiresAt',
      DateTime.utc(2026).toIso8601String(),
    );
    final api = _FakeApi(unauthorized: true);
    final container = _container(store, api);
    addTearDown(container.dispose);

    final view = await container.read(sessionControllerProvider.future);

    expect(view, isA<SessionSignedOut>());
    expect(await store.read('session.token'), isNull);
    expect(await store.read('identity.alice-id.private'), isNotNull);
  });

  test('invalid credentials stay signed out without storing a token', () async {
    final store = MemoryKeyValueStore();
    final api = _FakeApi(
      loginError: const ApiException(
        message: 'The username or password is incorrect.',
        status: 401,
        code: 'invalid_credentials',
      ),
    );
    final container = _container(store, api);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);

    await container
        .read(sessionControllerProvider.notifier)
        .login('alice', 'wrong-password');

    final view =
        container.read(sessionControllerProvider).value! as SessionSignedOut;
    expect(view.error, 'The username or password is incorrect.');
    expect(await store.read('session.token'), isNull);
  });

  test(
    'an unverified peer cannot be messaged and a key change blocks sending',
    () async {
      final harness = await _ReadyHarness.create();
      addTearDown(harness.container.dispose);
      final session = await harness.container.read(
        sessionControllerProvider.future,
      ) as SessionReady;
      expect(
        session.security[harness.bobId]!.status,
        PeerTrustStatus.unverified,
      );

      await harness.container
          .read(chatControllerProvider.notifier)
          .open(harness.bobId);
      await harness.container
          .read(chatControllerProvider.notifier)
          .send('hello');
      expect(harness.api.posted, isEmpty);

      await harness.container
          .read(sessionControllerProvider.notifier)
          .confirmPeer(harness.bobId);
      final verified =
          harness.container.read(sessionControllerProvider).value!
              as SessionReady;
      expect(verified.security[harness.bobId]!.canSend, isTrue);

      final other = await SecureChatProtocol().generateIdentity();
      harness.api.keys[harness.bobId] = PublicKeyInfo(
        userId: harness.bobId,
        username: 'bob',
        version: 1,
        algorithm: 'X25519',
        publicKey: other.publicKeyBase64,
      );
      await harness.container
          .read(sessionControllerProvider.notifier)
          .refreshDirectory();
      final changed =
          harness.container.read(sessionControllerProvider).value!
              as SessionReady;
      expect(
        changed.security[harness.bobId]!.status,
        PeerTrustStatus.keyChanged,
      );
      expect(changed.security[harness.bobId]!.canSend, isFalse);
    },
  );

  test('a failed send retries the same encrypted envelope', () async {
    final harness = await _ReadyHarness.create();
    addTearDown(harness.container.dispose);
    await harness.container.read(sessionControllerProvider.future);
    await harness.container
        .read(sessionControllerProvider.notifier)
        .confirmPeer(harness.bobId);
    await harness.container
        .read(chatControllerProvider.notifier)
        .open(harness.bobId);
    harness.api.failSends = 1;

    await harness.container
        .read(chatControllerProvider.notifier)
        .send('hello again');
    final failed = harness.container
        .read(chatControllerProvider)
        .value!
        .entries
        .single;
    expect(failed.delivery, Delivery.failed);
    expect(harness.api.posted, isEmpty);

    await harness.container
        .read(chatControllerProvider.notifier)
        .retry(failed.clientMessageId);
    expect(harness.api.posted, hasLength(1));
    expect(
      harness.api.posted.single['clientMessageId'],
      failed.clientMessageId,
    );
    expect(
      harness.api.posted.single['ciphertext'],
      failed.retryBody!['ciphertext'],
    );

    await harness.container
        .read(chatControllerProvider.notifier)
        .retry(failed.clientMessageId);
    expect(harness.api.posted, hasLength(2));
    expect(
      harness.api.posted[1]['ciphertext'],
      harness.api.posted[0]['ciphertext'],
    );
    expect(harness.api.posted[1]['nonce'], harness.api.posted[0]['nonce']);
  });
}

ProviderContainer _container(MemoryKeyValueStore store, SecureChatApi api) {
  return ProviderContainer(
    overrides: [
      keyValueStoreProvider.overrideWithValue(store),
      secureChatApiProvider.overrideWithValue(api),
    ],
  );
}

class _ReadyHarness {
  _ReadyHarness(this.container, this.api, this.bobId);

  final ProviderContainer container;
  final _FakeApi api;
  final String bobId;

  static Future<_ReadyHarness> create() async {
    const aliceId = 'alice-id';
    const bobId = 'bob-id';
    final bob = await SecureChatProtocol().generateIdentity();
    final api = _FakeApi(
      account: Account(
        userId: aliceId,
        username: 'alice',
        displayName: 'Alice',
        accessToken: 'token-value',
        expiresAt: DateTime.utc(2026, 12, 1),
      ),
      bob: Peer(userId: bobId, username: 'bob', displayName: 'Bob'),
    );
    api.keys[bobId] = PublicKeyInfo(
      userId: bobId,
      username: 'bob',
      version: 1,
      algorithm: 'X25519',
      publicKey: bob.publicKeyBase64,
    );
    final container = _container(MemoryKeyValueStore(), api);
    await container.read(sessionControllerProvider.future);
    await container
        .read(sessionControllerProvider.notifier)
        .login('alice', 'password');
    return _ReadyHarness(container, api, bobId);
  }
}

class _FakeApi implements SecureChatApi {
  _FakeApi({
    this.account,
    this.bob,
    this.loginError,
    this.unauthorized = false,
  });

  final Account? account;
  final Peer? bob;
  final ApiException? loginError;
  final bool unauthorized;
  final Map<String, PublicKeyInfo> keys = {};
  final List<Map<String, Object?>> posted = [];
  int failSends = 0;

  @override
  String? token;

  @override
  Future<Account> login(String username, String password) async {
    final error = loginError;
    if (error != null) {
      throw error;
    }
    return account!;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  }) async => const [];

  @override
  Future<List<Peer>> peers() async {
    _guard();
    return [bob!];
  }

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async {
    _guard();
    return keys[userId];
  }

  @override
  Future<void> registerPublicKey(String publicKey) async {
    _guard();
    keys[account!.userId] = PublicKeyInfo(
      userId: account!.userId,
      username: account!.username,
      version: 1,
      algorithm: 'X25519',
      publicKey: publicKey,
    );
  }

  @override
  Future<void> send(Map<String, Object?> body) async {
    if (failSends > 0) {
      failSends -= 1;
      throw const ApiException(
        message: 'The server is unavailable.',
        code: 'network',
      );
    }
    posted.add(body);
  }

  void _guard() {
    if (unauthorized) {
      throw const ApiException(
        message: 'Your session has ended. Sign in again.',
        status: 401,
        code: 'unauthorized',
      );
    }
  }
}
