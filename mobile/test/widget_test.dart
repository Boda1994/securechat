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
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Secure authentication'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login remains visible when the keyboard consumes the screen', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        secureChatApiProvider.overrideWithValue(_IdleApi()),
      ],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(320, 220);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SecureChatApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Sign in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the app switcher covers conversation content', (tester) async {
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        secureChatApiProvider.overrideWithValue(_IdleApi()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SecureChatApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Contents hidden'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    expect(find.text('Contents hidden'), findsOneWidget);
    final cover = find.byKey(const Key('privacy-cover'));
    expect(cover, findsOneWidget);
    final label = tester.widget<Text>(
      find.descendant(of: cover, matching: find.text('Contents hidden')),
    );
    expect(label.style?.fontSize, 14);
    expect(label.style?.decoration, TextDecoration.none);
    final tagline = tester.widget<Text>(
      find.descendant(of: cover, matching: find.text('Private by design.')),
    );
    final taglineStyle = DefaultTextStyle.of(
      tester.element(
        find.descendant(of: cover, matching: find.text('Private by design.')),
      ),
    ).style.merge(tagline.style);
    expect(taglineStyle.decoration, TextDecoration.none);
    expect(taglineStyle.fontSize, isNot(48));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Contents hidden'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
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
