import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/session/session_controller.dart';
import 'app_theme.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value;
    if (session is! SessionReady) {
      return const SizedBox.shrink();
    }
    final account = session.account;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const Text(
              'Profile',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      account.displayName.isEmpty
                          ? '?'
                          : account.displayName[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.displayName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          account.username,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Signing out removes this session from the device and asks the server to revoke the access token. The identity key stays in secure storage so later sign-in can still read existing messages.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
              ),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Sign out?'),
                    content: const Text(
                      'This device will forget the access token. Your identity key remains on this device.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await ref.read(sessionControllerProvider.notifier).logout();
                }
              },
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}

class SecurityInfoScreen extends StatelessWidget {
  const SecurityInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Text(
              'Security',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text(
              'How SecureChat protects a message',
              style: TextStyle(color: AppColors.muted, fontSize: 16),
            ),
            SizedBox(height: 18),
            _InfoCard(
              title: 'On this device',
              body: 'Each account has an X25519 identity key. The private key stays in platform secure storage. Only the public key is registered with the server.',
            ),
            _InfoCard(
              title: 'Between two people',
              body: 'The app derives a shared secret with X25519, then a directional AES-256-GCM key with HKDF-SHA256. A new random nonce is used for every message.',
            ),
            _InfoCard(
              title: 'What the server stores',
              body: 'The server stores ciphertext, the nonce, and public metadata. It does not receive plaintext, private keys, or the derived encryption key.',
            ),
            _InfoCard(
              title: 'Verification',
              body: 'A fingerprint is a SHA-256 value over both participants and their public keys. Compare it on a channel you already trust before sending.',
            ),
            _InfoCard(
              title: 'What this is not',
              body: 'These are static identity keys. There is no forward secrecy and this is not the Signal protocol. One device holds the identity key. A lost device cannot be recovered from the server.',
            ),
            _InfoCard(
              title: 'Passwords',
              body: 'The server stores a password hash and checks it at sign-in. The password is not an encryption key and is not written to the message store.',
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: const TextStyle(color: AppColors.primary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
