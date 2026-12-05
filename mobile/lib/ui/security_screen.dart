import 'package:flutter/material.dart';

import 'app_theme.dart';

class SecurityInfoScreen extends StatelessWidget {
  const SecurityInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          children: const [
            Text(
              'Security',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text(
              'What this app actually protects, and what it does not.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 16,
                height: 1.35,
              ),
            ),
            SizedBox(height: 18),
            _SecurityCard(
              icon: Icons.key_outlined,
              title: 'Identity key',
              summary: 'Each account has one X25519 key pair. The private key stays in platform secure storage. Only the public key is registered.',
              detail: 'The private scalar is stored with flutter_secure_storage, which uses the iOS Keychain and the Android Keystore. It is not written to SQLite or application preferences. A new public key is not registered unless the private key was read back from secure storage.',
            ),
            _SecurityCard(
              icon: Icons.lock_outline,
              title: 'Message encryption',
              summary: 'A message key is derived with X25519 and HKDF-SHA256, then used with AES-256-GCM and a fresh nonce.',
              detail: 'The shared secret is X25519(local private key, peer public key). HKDF-SHA256 uses a fixed domain-separation salt and an info string that binds the sender, the recipient, and both public keys. AES-256-GCM authenticates the ciphertext and the associated data. The server stores the ciphertext and nonce, not the derived key.',
            ),
            _SecurityCard(
              icon: Icons.cloud_outlined,
              title: 'Server storage',
              summary: 'The server stores ciphertext and public metadata. It does not receive plaintext or private keys.',
              detail: 'Stored fields include the envelope version, algorithm, nonce, associated data, and ciphertext. Password hashes are stored separately and are used only to check sign-in. The password is not a message key.',
            ),
            _SecurityCard(
              icon: Icons.fingerprint,
              title: 'Fingerprint verification',
              summary: 'A SHA-256 fingerprint covers both participants and their public keys. Compare it on a channel you already trust.',
              detail: 'The fingerprint input is a stable labeled encoding of both user ids and public keys, sorted so both devices show the same value. Sending stays disabled until the contact is verified. If the registered key changes, sending is blocked and older messages can still be opened with the previously trusted key.',
            ),
            _SecurityCard(
              icon: Icons.password_outlined,
              title: 'Passwords',
              summary: 'The server stores a password hash and checks it at sign-in. The password is not used to encrypt messages.',
              detail: 'A failed sign-in does not create an identity key. Signing out revokes the access token and removes it from this device. The identity key remains in secure storage.',
            ),
            _LimitationsCard(),
          ],
        ),
      ),
    );
  }
}

class _SecurityCard extends StatelessWidget {
  const _SecurityCard({
    required this.icon,
    required this.title,
    required this.summary,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String summary;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              summary,
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [Text(detail, style: const TextStyle(height: 1.4))],
        ),
      ),
    );
  }
}

class _LimitationsCard extends StatelessWidget {
  const _LimitationsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.primary),
              SizedBox(width: 8),
              Text(
                'Limitations',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ],
          ),
          SizedBox(height: 10),
          Text(
            'These are static identity keys. There is no forward secrecy. One device holds the private key, and the server cannot recover it. This is not the Signal protocol and it is not a production-grade messenger.',
            style: TextStyle(height: 1.4),
          ),
        ],
      ),
    );
  }
}
