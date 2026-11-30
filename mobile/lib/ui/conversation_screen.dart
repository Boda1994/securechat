import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/chat_controller.dart';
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
      return const SizedBox.shrink();
    }
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () =>
              ref.read(sessionControllerProvider.notifier).refreshDirectory(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Row(
                children: [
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
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Messages',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const SurfaceNote(
                title: 'Private conversations',
                message: 'Messages are encrypted on your device',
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
              const SizedBox(height: 8),
              if (session.peers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        color: AppColors.secure,
                        size: 28,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'No contacts are available yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ],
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
              const SizedBox(height: 36),
              const Icon(Icons.lock_outline, color: AppColors.secure),
              const SizedBox(height: 10),
              const Text(
                'Your messages stay between you and your contact',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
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
    required this.onTap,
  });

  final String peerName;
  final String initial;
  final PeerSecurity? security;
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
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
                  Text(
                    peerName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    'Secure conversation',
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(icon, size: 16, color: color),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
