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

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  var _canSend = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _composer.addListener(() {
      final next = _composer.text.trim().isNotEmpty;
      if (next != _canSend && mounted) {
        setState(() => _canSend = next);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) {
        return;
      }
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatControllerProvider, (previous, next) {
      final before = previous?.value?.entries.length ?? 0;
      final after = next.value?.entries.length ?? 0;
      if (after != before) {
        _scrollToEnd();
      }
    });
    final session = ref.watch(sessionControllerProvider).value;
    final chat =
        ref.watch(chatControllerProvider).value ?? const ChatState(entries: []);
    if (session is! SessionReady) {
      return const Scaffold(body: Center(child: Text('Checking your session')));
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
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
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
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const Key('conversation-security'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  VerifyScreen(peerId: widget.peerId),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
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
                                        PeerTrustStatus.verified =>
                                          'Verified contact',
                                        PeerTrustStatus.keyChanged =>
                                          'Key change blocked',
                                        PeerTrustStatus.missingKey =>
                                          'Waiting for an encryption key',
                                        PeerTrustStatus.unverified =>
                                          'Not verified',
                                      },
                                      style: TextStyle(
                                        color: verified
                                            ? AppColors.secure
                                            : security.status ==
                                                  PeerTrustStatus.keyChanged
                                            ? AppColors.error
                                            : AppColors.muted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: AppColors.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.line),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  await ref
                      .read(sessionControllerProvider.notifier)
                      .refreshDirectory();
                  await ref.read(chatControllerProvider.notifier).refresh();
                },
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
                          ? 'Messages are decrypted on the devices of the people in this conversation.'
                          : security.status == PeerTrustStatus.keyChanged
                          ? 'The contact key changed. Review the fingerprint before sending.'
                          : 'Compare fingerprints before sending a message.',
                      icon: verified
                          ? Icons.lock_outline
                          : Icons.warning_amber_outlined,
                      color: verified ? AppColors.secure : AppColors.error,
                    ),
                    if (session.connectionNotice != null) ...[
                      const SizedBox(height: 10),
                      StatusBanner(
                        message: session.connectionNotice!,
                        actionLabel: 'Retry',
                        onAction: () => ref
                            .read(sessionControllerProvider.notifier)
                            .refreshDirectory(),
                      ),
                    ],
                    if (chat.error != null) ...[
                      const SizedBox(height: 10),
                      StatusBanner(message: chat.error!),
                    ],
                    const SizedBox(height: 8),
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
                      ..._withDates(entries),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: security.canSend
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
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
                          color: _canSend
                              ? AppColors.primary
                              : AppColors.primary.withValues(alpha: 0.35),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Send',
                            color: Colors.white,
                            onPressed: _canSend ? _send : null,
                            icon: const Icon(Icons.send),
                          ),
                        ),
                      ],
                    )
                  : _BlockedComposer(security: security, peerId: widget.peerId),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _withDates(List<ChatEntry> entries) {
    final widgets = <Widget>[];
    String? previous;
    for (final entry in entries) {
      final time = entry.sentAt ?? entry.serverTime;
      if (time != null) {
        final label = formatDayLabel(time);
        if (label != previous) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          );
          previous = label;
        }
      }
      widgets.add(
        _Bubble(
          entry: entry,
          onRetry: () => ref
              .read(chatControllerProvider.notifier)
              .retry(entry.clientMessageId),
        ),
      );
    }
    return widgets;
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) {
      return;
    }
    _composer.clear();
    await ref.read(chatControllerProvider.notifier).send(text);
    _scrollToEnd();
  }
}

class _BlockedComposer extends ConsumerWidget {
  const _BlockedComposer({required this.security, required this.peerId});

  final PeerSecurity security;
  final String peerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missing = security.serverPublicKey == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (missing)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'This contact has not registered an encryption key yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ),
        FilledButton(
          onPressed: missing
              ? () => ref
                    .read(sessionControllerProvider.notifier)
                    .refreshDirectory()
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => VerifyScreen(peerId: peerId),
                  ),
                ),
          child: Text(
            missing
                ? 'Check again'
                : security.status == PeerTrustStatus.keyChanged
                ? 'Review security warning'
                : 'Verify contact',
          ),
        ),
      ],
    );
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
    final status = switch (entry.delivery) {
      Delivery.sending => 'Sending',
      Delivery.failed => 'Not sent',
      _ => null,
    };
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
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(outgoing ? 18 : 6),
                bottomRight: Radius.circular(outgoing ? 6 : 18),
              ),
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
                      if (status != null)
                        Text(
                          status,
                          style: TextStyle(
                            color: failed
                                ? AppColors.error
                                : textColor.withValues(alpha: 0.75),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (time != null) ...[
                        if (status != null) const SizedBox(width: 6),
                        Text(
                          formatClock(time),
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.75),
                            fontSize: 12,
                          ),
                        ),
                      ],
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
