import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securechat/app.dart';
import 'package:securechat/core/network/secure_chat_api.dart';
import 'package:securechat/core/storage/key_value_store.dart';
import 'package:securechat/features/session/session_controller.dart';

void main() {
  testWidgets('login screen is left to right and does not overflow', (
    tester,
  ) async {
    final store = MemoryKeyValueStore();
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        secureChatApiProvider.overrideWithValue(_IdleApi()),
      ],
    );
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SecureChatApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Private by design.'), findsOneWidget);
    expect(find.text('SecureChat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _IdleApi implements SecureChatApi {
  @override
  String? token;

  @override
  Future<Account> login(String username, String password) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<List<RemoteMessage>> messages({
    required String withUserId,
    int limit = 100,
  }) async => const [];

  @override
  Future<List<Peer>> peers() async => const [];

  @override
  Future<PublicKeyInfo?> publicKey(String userId) async => null;

  @override
  Future<void> registerPublicKey(String publicKey) async {}

  @override
  Future<void> send(Map<String, Object?> body) async {}
}
