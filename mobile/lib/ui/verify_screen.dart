import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/crypto/secure_chat_protocol.dart';
import '../features/chat/chat_controller.dart';
import '../features/session/session_controller.dart';
import 'app_theme.dart';

class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key, required this.peerId});

  final String peerId;

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  String? _fingerprint;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider).value;
    if (session is! SessionReady) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final security = session.security[widget.peerId];
    final serverKey = security?.serverPublicKey;
    if (security == null || serverKey == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final fingerprint = await ref
        .read(protocolProvider)
        .fingerprint(
          userIdA: session.account.userId,
          publicKeyA: session.identity.publicKey,
          userIdB: security.peer.userId,
          publicKeyB: base64Decode(serverKey),
        );
    if (mounted) {
      setState(() {
        _fingerprint = fingerprint;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider).value;
    final security = session is SessionReady
        ? session.security[widget.peerId]
        : null;
    final changed = security?.status == PeerTrustStatus.keyChanged;
    final missing = security?.serverPublicKey == null;
    final viewingVerified = security?.canSend == true;
    final name = security?.peer.displayName ?? 'your contact';
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: Text(
                    viewingVerified ? 'Verified contact' : 'Verify contact',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 12),
            const Center(
              child: CircleAvatar(
                radius: 36,
                backgroundColor: AppColors.surface,
                child: Icon(
                  Icons.fingerprint,
                  color: AppColors.primary,
                  size: 36,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Security fingerprint',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Compare this fingerprint with $name through a trusted channel.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.muted,
                height: 1.35,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 18),
            if (viewingVerified)
              const SurfaceNote(
                title: 'Verified contact',
                message: 'This is the fingerprint you confirmed for this conversation.',
                icon: Icons.verified_outlined,
                color: AppColors.secure,
              ),
            if (changed)
              const SurfaceNote(
                title: 'This key is not the one you verified',
                message: 'Sending stays blocked until you compare the new fingerprint and confirm it.',
                icon: Icons.warning_amber_outlined,
                color: AppColors.error,
              ),
            if (missing)
              const SurfaceNote(
                title: 'No public key yet',
                message: 'This contact has not registered an encryption key.',
                icon: Icons.key_off_outlined,
                color: AppColors.muted,
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (_fingerprint != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Conversation fingerprint',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      SecureChatProtocol.groupedFingerprint(_fingerprint!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        letterSpacing: 0.6,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: SecureChatProtocol.groupedFingerprint(
                        _fingerprint!,
                      ),
                    ),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Fingerprint copied')),
                    );
                  }
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy fingerprint'),
              ),
            ],
            const SizedBox(height: 12),
            if (!viewingVerified)
              const SurfaceNote(
                title: 'Only confirm if both fingerprints match exactly',
                message: 'A different fingerprint can mean the key changed.',
                icon: Icons.info_outline,
                color: AppColors.primary,
              ),
            const SizedBox(height: 16),
            if (viewingVerified)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              )
            else
              FilledButton(
                onPressed: missing || _fingerprint == null
                    ? null
                    : () async {
                        await ref
                            .read(sessionControllerProvider.notifier)
                            .confirmPeer(widget.peerId);
                        await ref
                            .read(chatControllerProvider.notifier)
                            .refresh();
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                child: Text(
                  changed
                      ? 'Confirm the new fingerprint'
                      : 'Confirm fingerprint matches',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
