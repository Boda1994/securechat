import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/core/crypto/secure_chat_protocol.dart';
import 'package:securechat/core/network/secure_chat_api.dart';
import 'package:securechat/core/storage/key_value_store.dart';
import 'package:securechat/features/session/session_controller.dart';
import 'package:securechat/ui/chat_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a verified contact can view the fingerprint without confirming again',
    (tester) async {
      final protocol = SecureChatProtocol();
      final alice = await protocol.generateIdentity();
      final bob = await protocol.generateIdentity();
      final store = MemoryKeyValueStore();
      await _saveAlice(store, alice);
      await store.write('trust.alice-id.bob-id.public', bob.publicKeyBase64);
      await store.write(
        'trust.alice-id.bob-id.verifiedAt',
        '2026-12-01T12:00:00.000Z',
      );
      final api = _Api(
        bobKey: bob.publicKeyBase64,
        aliceKey: alice.publicKeyBase64,
      );
      final container = ProviderContainer(
        overrides: [
          keyValueStoreProvider.overrideWithValue(store),
          secureChatApiProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);
      _tall(tester);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ChatScreen(peerId: 'bob-id')),
        ),
      );
      await _until(tester, find.text('Verified contact'));

      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.tap(find.byKey(const Key('conversation-security')));
      await tester.pump();
      await _until(tester, find.text('Conversation fingerprint'));

      final expected = SecureChatProtocol.groupedFingerprint(
        await protocol.fingerprint(
          userIdA: 'alice-id',
          publicKeyA: alice.publicKey,
          userIdB: 'bob-id',
          publicKeyB: bob.publicKey,
        ),
      );
      expect(find.text(expected), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Confirm fingerprint matches'), findsNothing);
      expect(find.text('Confirm the new fingerprint'), findsNothing);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Conversation fingerprint'), findsNothing);
      expect(find.text('Verified contact'), findsOneWidget);
      expect(
        await store.read('trust.alice-id.bob-id.verifiedAt'),
        '2026-12-01T12:00:00.000Z',
      );
      expect(
        await store.read('trust.alice-id.bob-id.public'),
        bob.publicKeyBase64,
      );
    },
  );

  testWidgets('an unverified contact still confirms the fingerprint', (
    tester,
  ) async {
    final protocol = SecureChatProtocol();
    final alice = await protocol.generateIdentity();
    final bob = await protocol.generateIdentity();
    final store = MemoryKeyValueStore();
    await _saveAlice(store, alice);
    final api = _Api(
      bobKey: bob.publicKeyBase64,
      aliceKey: alice.publicKeyBase64,
    );
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        secureChatApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    _tall(tester);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ChatScreen(peerId: 'bob-id')),
      ),
    );
    await _until(tester, find.text('Not verified'));
    await tester.tap(find.text('Verify contact'));
    await tester.pump();
    await _until(tester, find.text('Confirm fingerprint matches'));

    expect(find.text('Done'), findsNothing);
    expect(find.text('Verified contact'), findsNothing);
    expect(await store.read('trust.alice-id.bob-id.public'), isNull);
  });

  testWidgets('a changed key is not shown as verified', (tester) async {
    final protocol = SecureChatProtocol();
    final alice = await protocol.generateIdentity();
    final bob = await protocol.generateIdentity();
    final previous = await protocol.generateIdentity();
    final store = MemoryKeyValueStore();
    await _saveAlice(store, alice);
    await store.write('trust.alice-id.bob-id.public', previous.publicKeyBase64);
    await store.write(
      'trust.alice-id.bob-id.verifiedAt',
      '2026-12-01T12:00:00.000Z',
    );
    final api = _Api(
      bobKey: bob.publicKeyBase64,
      aliceKey: alice.publicKeyBase64,
    );
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        secureChatApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    _tall(tester);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ChatScreen(peerId: 'bob-id')),
      ),
    );
    await _until(tester, find.text('Key change blocked'));
    expect(find.text('Verified contact'), findsNothing);

    await tester.tap(find.byKey(const Key('conversation-security')));
    await tester.pump();
    await _until(tester, find.text('This key is not the one you verified'));

    expect(find.text('Confirm the new fingerprint'), findsOneWidget);
    expect(find.text('Done'), findsNothing);
    expect(find.text('Verified contact'), findsNothing);
    expect(
      await store.read('trust.alice-id.bob-id.public'),
      previous.publicKeyBase64,
    );
  });
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _saveAlice(MemoryKeyValueStore store, LocalIdentity alice) async {
  await store.write('session.token', 'saved-token');
  await store.write('session.userId', 'alice-id');
  await store.write('session.username', 'alice');
  await store.write('session.displayName', 'Alice');
  await store.write('session.expiresAt', '2027-06-01T00:00:00.000Z');
  await store.write(
    'identity.alice-id.private',
    base64Encode(alice.privateKey),
  );
  await store.write('identity.alice-id.public', alice.publicKeyBase64);
}

Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  expect(finder, findsOneWidget);
}

class _Api implements SecureChatApi {
  _Api({required this.bobKey, required this.aliceKey});

  final String bobKey;
  final String aliceKey;

  @override
  String? token;

  @override
  Future<Account> login(String username, String password) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}

  @override
  Future<List<Peer>> peers() async {
    return const [Peer(userId: 'bob-id', username: 'bob', displayName: 'Bob')];
  }

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async {
    if (userId == 'alice-id') {
      return PublicKeyInfo(
        userId: userId,
        username: 'alice',
        version: 1,
        algorithm: 'X25519',
        publicKey: aliceKey,
      );
    }
    return PublicKeyInfo(
      userId: 'bob-id',
      username: 'bob',
      version: 1,
      algorithm: 'X25519',
      publicKey: bobKey,
    );
  }

  @override
  Future<void> registerPublicKey(String publicKey) async {}

  @override
  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  }) async {
    return const [];
  }

  @override
  Future<void> send(Map<String, Object?> body) async {}
}
