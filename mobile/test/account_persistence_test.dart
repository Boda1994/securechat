import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/core/crypto/secure_chat_protocol.dart';
import 'package:securechat/core/network/secure_chat_api.dart';
import 'package:securechat/core/storage/account_store.dart';
import 'package:securechat/core/storage/key_value_store.dart';
import 'package:securechat/features/chat/chat_controller.dart';
import 'package:securechat/features/session/session_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a new process restores the session, identity, and trust', () async {
    final store = MemoryKeyValueStore();
    final first = await _signedIn(store);
    final ready =
        first.container.read(sessionControllerProvider).value! as SessionReady;
    final registered = first.api.keys[ready.account.userId]!.publicKey;
    first.container.dispose();

    final second = _container(store, first.api);
    addTearDown(second.dispose);
    final restored =
        await second.read(sessionControllerProvider.future) as SessionReady;

    expect(restored.account.userId, ready.account.userId);
    expect(restored.identity.publicKeyBase64, registered);
    expect(restored.security[first.bobId]!.status, PeerTrustStatus.verified);
    expect(first.api.registerCount, 1);
  });

  test('logout and a later login keep the original identity', () async {
    final store = MemoryKeyValueStore();
    final harness = await _signedIn(store);
    addTearDown(harness.container.dispose);
    final ready =
        harness.container.read(sessionControllerProvider).value!
            as SessionReady;
    final registered = ready.identity.publicKeyBase64;

    await harness.container.read(sessionControllerProvider.notifier).logout();
    expect(await store.read('session.token'), isNull);
    expect(
      await store.read('identity.${ready.account.userId}.private'),
      isNotNull,
    );
    expect(
      await store.read('trust.${ready.account.userId}.${harness.bobId}.public'),
      isNotNull,
    );

    await harness.container
        .read(sessionControllerProvider.notifier)
        .login('alice', 'password');
    final again =
        harness.container.read(sessionControllerProvider).value!
            as SessionReady;
    expect(again.identity.publicKeyBase64, registered);
    expect(again.security[harness.bobId]!.status, PeerTrustStatus.verified);
    expect(harness.api.registerCount, 1);
  });

  test('an expired session is dropped without deleting identity', () async {
    final store = MemoryKeyValueStore();
    final protocol = SecureChatProtocol();
    final identity = await protocol.generateIdentity();
    const userId = 'alice-id';
    await AccountStore(store).saveIdentity(userId, identity);
    await store.write('session.token', 'expired-token');
    await store.write('session.userId', userId);
    await store.write('session.username', 'alice');
    await store.write('session.displayName', 'Alice');
    await store.write(
      'session.expiresAt',
      DateTime.utc(2026, 11, 1).toIso8601String(),
    );
    final api = _Api(throwIfCalled: true);
    final container = _container(store, api);
    addTearDown(container.dispose);

    final view = await container.read(sessionControllerProvider.future);

    expect(view, isA<SessionSignedOut>());
    expect(await store.read('session.token'), isNull);
    expect(await store.read('identity.$userId.private'), isNotNull);
  });

  test(
    'a storage failure is not followed by public key registration',
    () async {
      final api = _Api(
        account: _account,
        bob: _bob,
        bobIdentity: await SecureChatProtocol().generateIdentity(),
      );
      final container = _container(_DroppingStore(), api);
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);

      await expectLater(
        container
            .read(sessionControllerProvider.notifier)
            .login('alice', 'password'),
        throwsA(isA<StateError>()),
      );
      expect(api.registerCount, 0);
    },
  );

  test('restarted storage still decrypts the original conversation', () async {
    final store = MemoryKeyValueStore();
    final harness = await _signedIn(store);
    final ready =
        harness.container.read(sessionControllerProvider).value!
            as SessionReady;
    final envelope = await SecureChatProtocol().seal(
      text: 'history survives restart',
      senderId: ready.account.userId,
      recipientId: harness.bobId,
      sender: ready.identity,
      recipientPublicKey: harness.bobIdentity.publicKey,
      clientMessageId: 'history-1',
      sentAt: DateTime.utc(2026, 12, 1, 8),
    );
    harness.api.inbox.add(
      RemoteMessage(
        id: 'message-1',
        senderId: ready.account.userId,
        recipientId: harness.bobId,
        envelopeVersion: envelope.envelopeVersion,
        algorithm: envelope.algorithm,
        ciphertext: envelope.ciphertext,
        nonce: envelope.nonce,
        associatedData: envelope.associatedData,
        senderKeyVersion: envelope.senderKeyVersion,
        recipientKeyVersion: envelope.recipientKeyVersion,
        clientMessageId: envelope.clientMessageId,
        createdAt: DateTime.utc(2026, 12, 1, 8),
      ),
    );
    harness.container.dispose();

    final restarted = _container(store, harness.api);
    addTearDown(restarted.dispose);
    await restarted.read(sessionControllerProvider.future);
    await restarted.read(chatControllerProvider.notifier).open(harness.bobId);

    final chat = restarted.read(chatControllerProvider).value!;
    expect(chat.entries.single.text, 'history survives restart');
    expect(chat.entries.single.delivery, Delivery.sent);
  });
}

final _futureExpiry = DateTime.utc(2027, 1, 1);

final _account = Account(
  userId: 'alice-id',
  username: 'alice',
  displayName: 'Alice',
  accessToken: 'token-value',
  expiresAt: _futureExpiry,
);

final _bob = Peer(userId: 'bob-id', username: 'bob', displayName: 'Bob');

Future<_Harness> _signedIn(MemoryKeyValueStore store) async {
  final bobIdentity = await SecureChatProtocol().generateIdentity();
  final api = _Api(account: _account, bob: _bob, bobIdentity: bobIdentity);
  final container = _container(store, api);
  await container.read(sessionControllerProvider.future);
  await container
      .read(sessionControllerProvider.notifier)
      .login('alice', 'password');
  await container
      .read(sessionControllerProvider.notifier)
      .confirmPeer(_bob.userId);
  return _Harness(container, api, _bob.userId, bobIdentity);
}

ProviderContainer _container(KeyValueStore store, SecureChatApi api) {
  return ProviderContainer(
    overrides: [
      keyValueStoreProvider.overrideWithValue(store),
      secureChatApiProvider.overrideWithValue(api),
    ],
  );
}

class _Harness {
  _Harness(this.container, this.api, this.bobId, this.bobIdentity);

  final ProviderContainer container;
  final _Api api;
  final String bobId;
  final LocalIdentity bobIdentity;
}

class _DroppingStore implements KeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _Api implements SecureChatApi {
  _Api({this.account, this.bob, this.bobIdentity, this.throwIfCalled = false});

  final Account? account;
  final Peer? bob;
  final LocalIdentity? bobIdentity;
  final bool throwIfCalled;
  final Map<String, PublicKeyInfo> keys = {};
  final List<RemoteMessage> inbox = [];
  int registerCount = 0;

  @override
  String? token;

  @override
  Future<Account> login(String username, String password) async {
    return account!;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  }) async {
    _guard();
    return inbox;
  }

  @override
  Future<List<Peer>> peers() async {
    _guard();
    return [bob!];
  }

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async {
    _guard();
    if (userId == bob!.userId) {
      return PublicKeyInfo(
        userId: bob!.userId,
        username: bob!.username,
        version: 1,
        algorithm: 'X25519',
        publicKey: bobIdentity!.publicKeyBase64,
      );
    }
    return keys[userId];
  }

  @override
  Future<void> registerPublicKey(String publicKey) async {
    _guard();
    registerCount += 1;
    keys[account!.userId] = PublicKeyInfo(
      userId: account!.userId,
      username: account!.username,
      version: 1,
      algorithm: 'X25519',
      publicKey: publicKey,
    );
  }

  @override
  Future<void> send(Map<String, Object?> body) async {}

  void _guard() {
    if (throwIfCalled) {
      throw StateError('The expired session called the API.');
    }
  }
}
