import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/secure_chat_api.dart';
import '../session/session_controller.dart';
import 'chat_controller.dart';

final previewControllerProvider =
    AsyncNotifierProvider<PreviewController, Map<String, MessagePreview>>(
      PreviewController.new,
    );

class MessagePreview {
  const MessagePreview({this.text, this.at, this.locked = false});

  final String? text;
  final DateTime? at;
  final bool locked;
}

class PreviewController extends AsyncNotifier<Map<String, MessagePreview>> {
  @override
  Future<Map<String, MessagePreview>> build() async => const {};

  Future<void> refresh() async {
    final session = ref.read(sessionControllerProvider).value;
    if (session is! SessionReady) {
      state = const AsyncData({});
      return;
    }
    final previous = state.value ?? const <String, MessagePreview>{};
    final next = Map<String, MessagePreview>.from(previous);
    for (final peer in session.peers) {
      final security = session.security[peer.userId];
      if (security == null) {
        continue;
      }
      try {
        final messages = await ref
            .read(secureChatApiProvider)
            .messages(withUserId: peer.userId);
        next[peer.userId] = await _latest(session, security, messages);
      } on ApiException {
        next.putIfAbsent(peer.userId, () => const MessagePreview());
      }
    }
    state = AsyncData(next);
  }

  Future<MessagePreview> _latest(
    SessionReady session,
    PeerSecurity security,
    List<RemoteMessage> messages,
  ) async {
    if (messages.isEmpty) {
      return const MessagePreview();
    }
    var latest = messages.first;
    for (final message in messages.skip(1)) {
      if (message.createdAt.isAfter(latest.createdAt)) {
        latest = message;
      }
    }
    final entry = await decodeRemoteMessage(
      ref.read(protocolProvider),
      session,
      security,
      latest,
    );
    if (entry.delivery == Delivery.locked) {
      return MessagePreview(at: entry.serverTime, locked: true);
    }
    if (entry.text == null) {
      return MessagePreview(at: entry.sentAt ?? entry.serverTime);
    }
    return MessagePreview(text: entry.text, at: entry.sentAt);
  }
}
