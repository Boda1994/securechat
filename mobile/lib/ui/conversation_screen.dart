import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/chat_controller.dart';
import '../features/chat/preview_controller.dart';
import '../features/session/session_controller.dart';
import 'app_theme.dart';
import 'chat_screen.dart';

class ConversationScreen extends ConsumerWidget {
  const ConversationScreen({super.key, required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value;
    if (session is! SessionReady) {
      return const Scaffold(body: Center(child: Text('Checking your session')));
    }
    final previews =
        ref.watch(previewControllerProvider).value ??
        const <String, MessagePreview>{};
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            await ref
                .read(sessionControllerProvider.notifier)
                .refreshDirectory();
            await ref.read(previewControllerProvider.notifier).refresh();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Messages',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Profile',
                    onPressed: onOpenProfile,
                    icon: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(
                          Icons.settings_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Signed in as ${session.account.displayName}',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                session.account.username,
                style: const TextStyle(color: AppColors.muted),
              ),
              if (session.connectionNotice != null) ...[
                const SizedBox(height: 16),
                StatusBanner(
                  message: session.connectionNotice!,
                  actionLabel: 'Retry',
                  onAction: () => ref
                      .read(sessionControllerProvider.notifier)
                      .refreshDirectory(),
                ),
              ],
              const SizedBox(height: 18),
              const Row(
                children: [
                  Icon(Icons.lock_outline, color: AppColors.secure, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Messages are decrypted on the devices of the people in each conversation.',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const Text(
                'CONVERSATIONS',
                style: TextStyle(
                  color: AppColors.muted,
                  letterSpacing: 1.1,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              if (session.peers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    'No contacts are available yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else
                ...session.peers.map((peer) {
                  final security = session.security[peer.userId];
                  return _PeerTile(
                    peerName: peer.displayName,
                    initial: peer.displayName.isEmpty
                        ? '?'
                        : peer.displayName[0].toUpperCase(),
                    security: security,
                    preview: previews[peer.userId],
                    onTap: () {
                      ref
                          .read(chatControllerProvider.notifier)
                          .open(peer.userId);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ChatScreen(peerId: peer.userId),
                        ),
                      );
                    },
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeerTile extends StatelessWidget {
  const _PeerTile({
    required this.peerName,
    required this.initial,
    required this.security,
    required this.preview,
    required this.onTap,
  });

  final String peerName;
  final String initial;
  final PeerSecurity? security;
  final MessagePreview? preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = security?.status;
    final (label, color, icon) = switch (status) {
      PeerTrustStatus.verified => (
        'Verified contact',
        AppColors.secure,
        Icons.verified_outlined,
      ),
      PeerTrustStatus.keyChanged => (
        'Key change needs review',
        AppColors.error,
        Icons.warning_amber_outlined,
      ),
      PeerTrustStatus.missingKey => (
        'No encryption key yet',
        AppColors.muted,
        Icons.key_off_outlined,
      ),
      _ => (
        'Verify contact before messaging',
        AppColors.muted,
        Icons.shield_outlined,
      ),
    };
    final previewText = switch (preview) {
      null => 'Secure conversation',
      MessagePreview(locked: true) => 'Encrypted message',
      MessagePreview(text: final text) when text != null && text.isNotEmpty =>
        text,
      _ => 'No messages yet',
    };
    final when = preview?.at;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.primary,
              child: Text(
                initial,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          peerName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (when != null)
                        Text(
                          formatMessageTime(when),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    previewText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(icon, size: 16, color: color),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Icon(Icons.chevron_right, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
