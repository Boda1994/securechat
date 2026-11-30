import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/chat_controller.dart';
import '../features/session/session_controller.dart';
import 'app_theme.dart';
import 'verify_screen.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.peerId});

  final String peerId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider).value;
    final chat =
        ref.watch(chatControllerProvider).value ?? const ChatState(entries: []);
    if (session is! SessionReady) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final security = session.security[widget.peerId];
    final peer = security?.peer;
    if (security == null || peer == null) {
      return const Scaffold(
        body: Center(child: Text('This conversation is no longer available.')),
      );
    }
    final entries = chat.peerId == widget.peerId
        ? chat.entries
        : const <ChatEntry>[];
    final verified = security.status == PeerTrustStatus.verified;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  CircleAvatar(
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.primary,
                    child: Text(
                      peer.displayName.isEmpty
                          ? '?'
                          : peer.displayName[0].toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          peer.displayName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          switch (security.status) {
                            PeerTrustStatus.verified => 'Verified contact',
                            PeerTrustStatus.keyChanged => 'Key change blocked',
                            PeerTrustStatus.missingKey =>
                              'Waiting for an encryption key',
                            PeerTrustStatus.unverified => 'Not verified',
                          },
                          style: TextStyle(
                            color: verified
                                ? AppColors.secure
                                : security.status == PeerTrustStatus.keyChanged
                                ? AppColors.error
                                : AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.line),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () =>
                    ref.read(chatControllerProvider.notifier).refresh(),
                child: ListView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  children: [
                    SurfaceNote(
                      title: verified
                          ? 'End-to-end encrypted'
                          : security.status == PeerTrustStatus.keyChanged
                          ? 'Sending is blocked'
                          : 'Verification required',
                      message: verified
                          ? 'Only this device can read these messages'
                          : security.status == PeerTrustStatus.keyChanged
                          ? 'The contact key changed. Review the fingerprint before sending.'
                          : 'Compare fingerprints before sending a message.',
                      icon: verified
                          ? Icons.lock_outline
                          : Icons.warning_amber_outlined,
                      color: verified ? AppColors.secure : AppColors.error,
                    ),
                    if (chat.error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        chat.error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (entries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Text(
                          'No messages yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      )
                    else
                      ...entries.map(
                        (entry) => _Bubble(
                          entry: entry,
                          onRetry: () => ref
                              .read(chatControllerProvider.notifier)
                              .retry(entry.clientMessageId),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: security.canSend
                  ? Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _composer,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: const InputDecoration(
                              hintText: 'Type a message',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: AppColors.primary,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Send',
                            color: Colors.white,
                            onPressed: _send,
                            icon: const Icon(Icons.send),
                          ),
                        ),
                      ],
                    )
                  : FilledButton(
                      onPressed: security.serverPublicKey == null
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    VerifyScreen(peerId: widget.peerId),
                              ),
                            ),
                      child: Text(
                        security.status == PeerTrustStatus.keyChanged
                            ? 'Review security warning'
                            : 'Verify contact',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) {
      return;
    }
    _composer.clear();
    await ref.read(chatControllerProvider.notifier).send(text);
    if (_scroll.hasClients) {
      await _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry, required this.onRetry});

  final ChatEntry entry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final outgoing = entry.outgoing;
    final failed = entry.delivery == Delivery.failed;
    final color = outgoing ? AppColors.primary : AppColors.surface;
    final textColor = outgoing ? Colors.white : AppColors.primary;
    final body = switch (entry.delivery) {
      Delivery.locked => 'Encrypted message hidden until verification',
      Delivery.undecryptable => 'This message could not be authenticated',
      Delivery.sending => entry.text ?? '',
      Delivery.failed => entry.text ?? 'Message was not sent',
      Delivery.sent => entry.text ?? '',
    };
    final time = entry.sentAt ?? entry.serverTime;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(18),
              border: failed
                  ? Border.all(color: AppColors.error, width: 1.4)
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    body,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (entry.delivery == Delivery.sending) ...[
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: textColor.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (time != null)
                        Text(
                          formatClock(time),
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.75),
                            fontSize: 12,
                          ),
                        ),
                      if (failed) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: onRetry,
                          child: const Text(
                            'Retry',
                            style: TextStyle(
                              color: AppColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
