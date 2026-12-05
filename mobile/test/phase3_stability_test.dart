import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/app.dart';
import 'package:securechat/core/crypto/secure_chat_protocol.dart';
import 'package:securechat/core/network/api_exception.dart';
import 'package:securechat/core/network/secure_chat_api.dart';
import 'package:securechat/core/storage/key_value_store.dart';
import 'package:securechat/features/chat/preview_controller.dart';
import 'package:securechat/features/session/session_controller.dart';
import 'package:securechat/ui/app_theme.dart';
import 'package:securechat/ui/login_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('day labels use Today, Yesterday, and a calendar date', () {
    final now = DateTime(2026, 12, 5, 15);
    expect(formatDayLabel(DateTime(2026, 12, 5, 9), now), 'Today');
    expect(formatDayLabel(DateTime(2026, 12, 4, 21), now), 'Yesterday');
    expect(formatDayLabel(DateTime(2026, 12, 1, 9), now), 'Dec 1, 2026');
  });

  test(
    'a server outage keeps the session and a later refresh sees a new key',
    () async {
      final store = MemoryKeyValueStore();
      final protocol = SecureChatProtocol();
      final bob = await protocol.generateIdentity();
      final api = _Api(bobKey: bob.publicKeyBase64);
      final container = _container(store, api);
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      await container
          .read(sessionControllerProvider.notifier)
          .login('alice', 'password');
      final ready =
          container.read(sessionControllerProvider).value! as SessionReady;
      expect(ready.security['bob-id']!.status, PeerTrustStatus.missingKey);
      final registered = ready.identity.publicKeyBase64;

      api.unavailable = true;
      await container
          .read(sessionControllerProvider.notifier)
          .refreshDirectory();
      final during =
          container.read(sessionControllerProvider).value! as SessionReady;
      expect(during.connectionNotice, 'The server is unavailable.');
      expect(during.identity.publicKeyBase64, registered);
      expect(await store.read('identity.alice-id.private'), isNotNull);

      api.unavailable = false;
      api.publishBobKey = true;
      await container
          .read(sessionControllerProvider.notifier)
          .refreshDirectory();
      final after =
          container.read(sessionControllerProvider).value! as SessionReady;
      expect(after.connectionNotice, isNull);
      expect(after.security['bob-id']!.status, PeerTrustStatus.unverified);
      expect(after.identity.publicKeyBase64, registered);
      expect(api.registerCount, 1);
    },
  );

  test(
    'an expired session signs out without deleting the identity key',
    () async {
      final store = MemoryKeyValueStore();
      final protocol = SecureChatProtocol();
      final identity = await protocol.generateIdentity();
      await store.write(
        'identity.alice-id.private',
        base64Encode(identity.privateKey),
      );
      await store.write('identity.alice-id.public', identity.publicKeyBase64);
      final api = _Api(bobKey: 'unused');
      final container = _container(store, api);
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      await container
          .read(sessionControllerProvider.notifier)
          .login('alice', 'password');

      final ready =
          container.read(sessionControllerProvider).value! as SessionReady;
      final expired = SessionReady(
        account: Account(
          userId: ready.account.userId,
          username: ready.account.username,
          displayName: ready.account.displayName,
          accessToken: ready.account.accessToken,
          expiresAt: DateTime.utc(2026, 11, 1),
        ),
        identity: ready.identity,
        peers: ready.peers,
        security: ready.security,
      );
      container.read(sessionControllerProvider.notifier).state = AsyncData(
        expired,
      );
      await container
          .read(sessionControllerProvider.notifier)
          .refreshDirectory();

      final view =
          container.read(sessionControllerProvider).value! as SessionSignedOut;
      expect(view.error, 'Your session has ended. Sign in again.');
      expect(await store.read('session.token'), isNull);
      expect(await store.read('identity.alice-id.private'), isNotNull);
    },
  );

  test(
    'a message preview is decrypted in memory and not written to storage',
    () async {
      const plaintext = 'preview stays in memory';
      final store = MemoryKeyValueStore();
      final protocol = SecureChatProtocol();
      final bob = await protocol.generateIdentity();
      final api = _Api(bobKey: bob.publicKeyBase64, publishBobKey: true);
      final container = _container(store, api);
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      await container
          .read(sessionControllerProvider.notifier)
          .login('alice', 'password');
      final ready =
          container.read(sessionControllerProvider).value! as SessionReady;
      await container
          .read(sessionControllerProvider.notifier)
          .confirmPeer('bob-id');
      final envelope = await protocol.seal(
        text: plaintext,
        senderId: ready.account.userId,
        recipientId: 'bob-id',
        sender: ready.identity,
        recipientPublicKey: bob.publicKey,
        clientMessageId: 'preview-1',
        sentAt: DateTime.utc(2026, 12, 2, 8),
      );
      api.inbox.add(
        RemoteMessage(
          id: 'message-1',
          senderId: ready.account.userId,
          recipientId: 'bob-id',
          envelopeVersion: envelope.envelopeVersion,
          algorithm: envelope.algorithm,
          ciphertext: envelope.ciphertext,
          nonce: envelope.nonce,
          associatedData: envelope.associatedData,
          senderKeyVersion: envelope.senderKeyVersion,
          recipientKeyVersion: envelope.recipientKeyVersion,
          clientMessageId: envelope.clientMessageId,
          createdAt: DateTime.utc(2026, 12, 2, 8),
        ),
      );

      await container.read(previewControllerProvider.notifier).refresh();
      final preview = container
          .read(previewControllerProvider)
          .value!['bob-id'];
      expect(preview?.text, plaintext);

      final stored = await store.read('identity.alice-id.private');
      expect(stored, isNot(contains(plaintext)));
      expect(await store.read('session.token'), isNot(contains(plaintext)));
    },
  );

  test('startup network failure keeps the saved session', () async {
    final store = MemoryKeyValueStore();
    await store.write('session.token', 'saved-token');
    await store.write('session.userId', 'alice-id');
    await store.write('session.username', 'alice');
    await store.write('session.displayName', 'Alice');
    await store.write(
      'session.expiresAt',
      DateTime.utc(2027, 6, 1).toIso8601String(),
    );
    final api = _Api(bobKey: 'unused', unavailable: true);
    final container = _container(store, api);
    addTearDown(container.dispose);
    final subscription = container.listen(sessionControllerProvider, (_, _) {});
    addTearDown(subscription.close);

    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(api.publicKeyReads, greaterThan(0));
    expect(container.read(sessionControllerProvider).hasError, isTrue);
    expect(await store.read('session.token'), 'saved-token');
  });

  testWidgets('a server outage shows an error screen instead of a blank page', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: SessionErrorScreen(detail: 'The server is unavailable.'),
        ),
      ),
    );
    expect(find.text('SecureChat cannot reach the server'), findsOneWidget);
    expect(find.text('The server is unavailable.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('navigation is Messages, Security, then Profile', (tester) async {
    final protocol = SecureChatProtocol();
    final identity = await protocol.generateIdentity();
    final bob = await protocol.generateIdentity();
    final store = MemoryKeyValueStore();
    await store.write(
      'identity.alice-id.private',
      base64Encode(identity.privateKey),
    );
    await store.write('identity.alice-id.public', identity.publicKeyBase64);
    await store.write('session.token', 'saved-token');
    await store.write('session.userId', 'alice-id');
    await store.write('session.username', 'alice');
    await store.write('session.displayName', 'Alice');
    await store.write(
      'session.expiresAt',
      DateTime.utc(2027, 6, 1).toIso8601String(),
    );
    final api = _Api(
      bobKey: bob.publicKeyBase64,
      publishBobKey: true,
      existingPublicKey: identity.publicKeyBase64,
    );
    final container = _container(store, api);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SecureChatApp(),
      ),
    );
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Signed in as Alice').evaluate().isNotEmpty) {
        break;
      }
    }

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      bar.destinations.map((item) => (item as NavigationDestination).label),
      ['Messages', 'Security', 'Profile'],
    );
    expect(bar.selectedIndex, 0);
    expect(find.text('Signed in as Alice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

ProviderContainer _container(KeyValueStore store, SecureChatApi api) {
  return ProviderContainer(
    overrides: [
      keyValueStoreProvider.overrideWithValue(store),
      secureChatApiProvider.overrideWithValue(api),
    ],
  );
}

class _Api implements SecureChatApi {
  _Api({
    required this.bobKey,
    this.publishBobKey = false,
    this.unavailable = false,
    this.existingPublicKey,
  });

  final String bobKey;
  final String? existingPublicKey;
  bool publishBobKey;
  bool unavailable;
  int publicKeyReads = 0;
  final List<RemoteMessage> inbox = [];
  String? registered;
  int registerCount = 0;

  @override
  String? token;

  @override
  Future<Account> login(String username, String password) async {
    return Account(
      userId: 'alice-id',
      username: 'alice',
      displayName: 'Alice',
      accessToken: 'token-value',
      expiresAt: DateTime.utc(2027, 6, 1),
    );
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
    return const [Peer(userId: 'bob-id', username: 'bob', displayName: 'Bob')];
  }

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async {
    publicKeyReads += 1;
    _guard();
    final aliceKey = userId == 'alice-id'
        ? existingPublicKey ?? registered
        : null;
    if (aliceKey != null) {
      return PublicKeyInfo(
        userId: userId,
        username: 'alice',
        version: 1,
        algorithm: 'X25519',
        publicKey: aliceKey,
      );
    }
    if (userId == 'bob-id' && publishBobKey) {
      return PublicKeyInfo(
        userId: userId,
        username: 'bob',
        version: 1,
        algorithm: 'X25519',
        publicKey: bobKey,
      );
    }
    return null;
  }

  @override
  Future<void> registerPublicKey(String publicKey) async {
    _guard();
    registerCount += 1;
    registered = publicKey;
  }

  @override
  Future<void> send(Map<String, Object?> body) async {}

  void _guard() {
    if (unavailable) {
      throw const ApiException(
        message: 'The server is unavailable.',
        code: 'network',
      );
    }
  }
}
