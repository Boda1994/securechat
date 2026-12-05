import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/crypto/secure_chat_protocol.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/secure_chat_api.dart';
import '../session/session_controller.dart';

final chatControllerProvider = AsyncNotifierProvider<ChatController, ChatState>(
  ChatController.new,
);

enum Delivery { sending, sent, failed, locked, undecryptable }

class ChatEntry {
  const ChatEntry({
    required this.clientMessageId,
    required this.outgoing,
    required this.delivery,
    this.text,
    this.sentAt,
    this.serverTime,
    this.retryBody,
  });

  final String clientMessageId;
  final bool outgoing;
  final Delivery delivery;
  final String? text;
  final DateTime? sentAt;
  final DateTime? serverTime;
  final Map<String, Object?>? retryBody;

  ChatEntry copyWith({Delivery? delivery, Map<String, Object?>? retryBody}) {
    return ChatEntry(
      clientMessageId: clientMessageId,
      outgoing: outgoing,
      delivery: delivery ?? this.delivery,
      text: text,
      sentAt: sentAt,
      serverTime: serverTime,
      retryBody: retryBody ?? this.retryBody,
    );
  }
}

class ChatState {
  const ChatState({required this.entries, this.peerId, this.error});

  final List<ChatEntry> entries;
  final String? peerId;
  final String? error;

  ChatState copyWith({
    List<ChatEntry>? entries,
    String? peerId,
    String? error,
    bool clearError = false,
  }) {
    return ChatState(
      entries: entries ?? this.entries,
      peerId: peerId ?? this.peerId,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class ChatController extends AsyncNotifier<ChatState> {
  final Uuid _ids = const Uuid();
  bool _busy = false;

  @override
  Future<ChatState> build() async {
    ref.listen(sessionControllerProvider, (previous, next) {
      if (next.value is! SessionReady) {
        state = const AsyncData(ChatState(entries: []));
      }
    });
    return const ChatState(entries: []);
  }

  Future<void> open(String peerId) async {
    state = AsyncData(ChatState(entries: const [], peerId: peerId));
    await refresh();
  }

  Future<void> poll() {
    if (_busy) {
      return Future<void>.value();
    }
    return refresh();
  }

  Future<void> refresh() async {
    if (_busy) {
      return;
    }
    _busy = true;
    try {
      await _reload();
    } finally {
      _busy = false;
    }
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _busy) {
      return;
    }
    final session = _ready();
    final peerId = state.value?.peerId;
    if (session == null || peerId == null) {
      return;
    }
    final security = session.security[peerId];
    if (security == null ||
        !security.canSend ||
        security.trustedPublicKey == null) {
      state = AsyncData(
        (state.value ?? const ChatState(entries: [])).copyWith(
          error: 'Verify this contact before sending.',
        ),
      );
      return;
    }
    _busy = true;
    final clientMessageId = _ids.v4();
    try {
      final envelope = await ref
          .read(protocolProvider)
          .seal(
            text: trimmed,
            senderId: session.account.userId,
            recipientId: peerId,
            sender: session.identity,
            recipientPublicKey: base64Decode(security.trustedPublicKey!),
            clientMessageId: clientMessageId,
          );
      final body = envelope.toJson(peerId);
      final pending = ChatEntry(
        clientMessageId: clientMessageId,
        outgoing: true,
        delivery: Delivery.sending,
        text: trimmed,
        sentAt: DateTime.now().toUtc(),
        retryBody: body,
      );
      final current = state.value ?? const ChatState(entries: []);
      state = AsyncData(
        current.copyWith(
          entries: [...current.entries, pending],
          clearError: true,
        ),
      );
      await ref.read(secureChatApiProvider).send(body);
      await _reload();
    } on ApiException catch (error) {
      _markFailed(clientMessageId, error.message);
    } on ProtocolException catch (error) {
      _markFailed(clientMessageId, error.message);
    } finally {
      _busy = false;
    }
  }

  Future<void> retry(String clientMessageId) async {
    if (_busy) {
      return;
    }
    final current = state.value;
    final entry = current?.entries
        .where((item) => item.clientMessageId == clientMessageId)
        .firstOrNull;
    final body = entry?.retryBody;
    if (current == null || entry == null || body == null) {
      return;
    }
    _busy = true;
    state = AsyncData(
      current.copyWith(
        entries: current.entries
            .map(
              (item) => item.clientMessageId == clientMessageId
                  ? item.copyWith(delivery: Delivery.sending)
                  : item,
            )
            .toList(),
        clearError: true,
      ),
    );
    try {
      await ref.read(secureChatApiProvider).send(body);
      await _reload();
    } on ApiException catch (error) {
      _markFailed(clientMessageId, error.message);
    } finally {
      _busy = false;
    }
  }

  Future<void> _reload() async {
    final session = _ready();
    final peerId = state.value?.peerId;
    if (session == null || peerId == null) {
      return;
    }
    final security = session.security[peerId];
    if (security == null) {
      return;
    }
    try {
      final remote = await ref
          .read(secureChatApiProvider)
          .messages(withUserId: peerId);
      final entries = <ChatEntry>[];
      for (final message in remote) {
        entries.add(await _entry(session, security, message));
      }
      final remoteIds = entries.map((entry) => entry.clientMessageId).toSet();
      final pending = (state.value?.entries ?? const <ChatEntry>[]).where((
        entry,
      ) {
        return (entry.delivery == Delivery.failed ||
                entry.delivery == Delivery.sending) &&
            !remoteIds.contains(entry.clientMessageId);
      });
      state = AsyncData(
        ChatState(entries: [...entries, ...pending], peerId: peerId),
      );
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await ref.read(sessionControllerProvider.notifier).logout();
        return;
      }
      final current = state.value ?? const ChatState(entries: []);
      state = AsyncData(current.copyWith(error: error.message));
    }
  }

  Future<ChatEntry> _entry(
    SessionReady session,
    PeerSecurity security,
    RemoteMessage message,
  ) {
    return decodeRemoteMessage(
      ref.read(protocolProvider),
      session,
      security,
      message,
    );
  }

  void _markFailed(String clientMessageId, String message) {
    final current = state.value ?? const ChatState(entries: []);
    state = AsyncData(
      current.copyWith(
        error: message,
        entries: current.entries.map((item) {
          if (item.clientMessageId != clientMessageId) {
            return item;
          }
          return item.copyWith(delivery: Delivery.failed);
        }).toList(),
      ),
    );
  }

  SessionReady? _ready() {
    final view = ref.read(sessionControllerProvider).value;
    return view is SessionReady ? view : null;
  }
}

Future<ChatEntry> decodeRemoteMessage(
  SecureChatProtocol protocol,
  SessionReady session,
  PeerSecurity security,
  RemoteMessage message,
) async {
  final outgoing =
      message.senderId.toLowerCase() == session.account.userId.toLowerCase();
  if (security.status != PeerTrustStatus.verified &&
      security.status != PeerTrustStatus.keyChanged) {
    return ChatEntry(
      clientMessageId: message.clientMessageId,
      outgoing: outgoing,
      delivery: Delivery.locked,
      serverTime: message.createdAt,
    );
  }
  final keys = <String>[
    if (security.trustedPublicKey != null) security.trustedPublicKey!,
    if (security.previousPublicKey != null) security.previousPublicKey!,
  ];
  for (final key in keys) {
    try {
      final opened = await protocol.open(
        envelope: SealedEnvelope(
          ciphertext: message.ciphertext,
          nonce: message.nonce,
          associatedData: message.associatedData ?? '',
          clientMessageId: message.clientMessageId,
          envelopeVersion: message.envelopeVersion,
          algorithm: message.algorithm,
          senderKeyVersion: message.senderKeyVersion ?? 0,
          recipientKeyVersion: message.recipientKeyVersion ?? 0,
        ),
        senderId: message.senderId,
        recipientId: message.recipientId,
        identity: session.identity,
        localUserId: session.account.userId,
        peerUserId: security.peer.userId,
        peerPublicKey: base64Decode(key),
      );
      return ChatEntry(
        clientMessageId: message.clientMessageId,
        outgoing: outgoing,
        delivery: Delivery.sent,
        text: opened.text,
        sentAt: opened.sentAt,
      );
    } on ProtocolException {
      continue;
    } on FormatException {
      continue;
    }
  }
  return ChatEntry(
    clientMessageId: message.clientMessageId,
    outgoing: outgoing,
    delivery: Delivery.undecryptable,
    serverTime: message.createdAt,
  );
}
