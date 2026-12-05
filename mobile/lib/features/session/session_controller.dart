import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/crypto/secure_chat_protocol.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/secure_chat_api.dart';
import '../../core/storage/account_store.dart';
import '../../core/storage/key_value_store.dart';

final protocolProvider = Provider<SecureChatProtocol>(
  (ref) => SecureChatProtocol(),
);

final keyValueStoreProvider = Provider<KeyValueStore>(
  (ref) => FlutterKeyValueStore(),
);

final accountStoreProvider = Provider<AccountStore>(
  (ref) => AccountStore(ref.watch(keyValueStoreProvider)),
);

final secureChatApiProvider = Provider<SecureChatApi>(
  (ref) => DioSecureChatApi(),
);

final sessionControllerProvider =
    AsyncNotifierProvider<SessionController, SessionView>(
      SessionController.new,
    );

enum PeerTrustStatus { missingKey, unverified, verified, keyChanged }

class PeerSecurity {
  const PeerSecurity({
    required this.peer,
    required this.status,
    this.serverPublicKey,
    this.trustedPublicKey,
    this.previousPublicKey,
    this.fingerprint,
  });

  final Peer peer;
  final PeerTrustStatus status;
  final String? serverPublicKey;
  final String? trustedPublicKey;
  final String? previousPublicKey;
  final String? fingerprint;

  bool get canSend =>
      status == PeerTrustStatus.verified &&
      serverPublicKey != null &&
      serverPublicKey == trustedPublicKey;
}

sealed class SessionView {
  const SessionView();
}

class SessionSignedOut extends SessionView {
  const SessionSignedOut({this.error});

  final String? error;
}

class SessionBlocked extends SessionView {
  const SessionBlocked({
    required this.account,
    required this.title,
    required this.message,
  });

  final Account account;
  final String title;
  final String message;
}

class SessionReady extends SessionView {
  const SessionReady({
    required this.account,
    required this.identity,
    required this.peers,
    required this.security,
    this.connectionNotice,
  });

  final Account account;
  final LocalIdentity identity;
  final List<Peer> peers;
  final Map<String, PeerSecurity> security;
  final String? connectionNotice;

  SessionReady copyWith({
    Map<String, PeerSecurity>? security,
    List<Peer>? peers,
    String? connectionNotice,
    bool clearNotice = false,
  }) {
    return SessionReady(
      account: account,
      identity: identity,
      peers: peers ?? this.peers,
      security: security ?? this.security,
      connectionNotice: clearNotice
          ? null
          : connectionNotice ?? this.connectionNotice,
    );
  }
}

class SessionController extends AsyncNotifier<SessionView> {
  @override
  Future<SessionView> build() => restore();

  Future<SessionView> restore() async {
    final store = ref.read(accountStoreProvider);
    final saved = await store.readSession();
    if (saved == null) {
      return const SessionSignedOut();
    }
    if (!saved.expiresAt.toUtc().isAfter(DateTime.now().toUtc())) {
      await _forgetSession();
      return const SessionSignedOut(
        error: 'Your session has ended. Sign in again.',
      );
    }
    ref.read(secureChatApiProvider).token = saved.accessToken;
    try {
      return await _establish(saved);
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _forgetSession();
        return const SessionSignedOut(
          error: 'Your session has ended. Sign in again.',
        );
      }
      rethrow;
    }
  }

  Future<void> retryRestore() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(restore);
  }

  Future<void> login(String username, String password) async {
    final api = ref.read(secureChatApiProvider);
    final store = ref.read(accountStoreProvider);
    try {
      final account = await api.login(username, password);
      api.token = account.accessToken;
      await store.saveSession(account);
      state = AsyncData(await _establish(account));
    } on ApiException catch (error) {
      api.token = null;
      await store.clearSession();
      state = AsyncData(SessionSignedOut(error: error.message));
    }
  }

  Future<void> refreshDirectory() async {
    final current = state.value;
    if (current is! SessionReady) {
      return;
    }
    if (!current.account.expiresAt.toUtc().isAfter(DateTime.now().toUtc())) {
      await _forgetSession();
      state = const AsyncData(
        SessionSignedOut(error: 'Your session has ended. Sign in again.'),
      );
      return;
    }
    try {
      state = AsyncData(await _establish(current.account));
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _forgetSession();
        state = const AsyncData(
          SessionSignedOut(error: 'Your session has ended. Sign in again.'),
        );
        return;
      }
      state = AsyncData(current.copyWith(connectionNotice: error.message));
    }
  }

  Future<void> logout() async {
    final api = ref.read(secureChatApiProvider);
    try {
      if (api.token != null) {
        await api.logout();
      }
    } on ApiException {
      // The local session is cleared even when the server cannot be reached.
    }
    await _forgetSession();
    state = const AsyncData(SessionSignedOut());
  }

  Future<void> _forgetSession() async {
    final api = ref.read(secureChatApiProvider);
    api.token = null;
    await ref.read(accountStoreProvider).clearSession();
  }

  Future<void> confirmPeer(String peerId) async {
    final current = state.value;
    if (current is! SessionReady) {
      return;
    }
    final security = current.security[peerId];
    final serverKey = security?.serverPublicKey;
    if (security == null || serverKey == null) {
      return;
    }
    final previous =
        security.trustedPublicKey != null &&
            security.trustedPublicKey != serverKey
        ? security.trustedPublicKey
        : security.previousPublicKey;
    await ref
        .read(accountStoreProvider)
        .saveTrust(
          userId: current.account.userId,
          peerId: peerId,
          publicKey: serverKey,
          previousPublicKey: previous,
        );
    final fingerprint = await _fingerprint(
      current.identity,
      current.account.userId,
      security.peer,
      serverKey,
    );
    final updated = Map<String, PeerSecurity>.from(current.security);
    updated[peerId] = PeerSecurity(
      peer: security.peer,
      status: PeerTrustStatus.verified,
      serverPublicKey: serverKey,
      trustedPublicKey: serverKey,
      previousPublicKey: previous == serverKey ? null : previous,
      fingerprint: fingerprint,
    );
    state = AsyncData(current.copyWith(security: updated));
  }

  Future<SessionView> _establish(Account account) async {
    final api = ref.read(secureChatApiProvider);
    final store = ref.read(accountStoreProvider);
    final protocol = ref.read(protocolProvider);
    api.token = account.accessToken;
    final local = await store.readIdentity(account.userId, protocol);
    final remote = await api.publicKey(account.userId);
    if (remote != null && !_matches(remote, local)) {
      if (local == null) {
        return SessionBlocked(
          account: account,
          title: 'Identity key is not on this device',
          message: 'This account already has a public key, and this device does not have its private key. SecureChat will not create a replacement key. Sign in on the device that created the identity.',
        );
      }
      return SessionBlocked(
        account: account,
        title: 'Identity key mismatch',
        message: 'The public key registered for this account does not match the private key on this device. Sending stays disabled so the registered identity is not overwritten.',
      );
    }

    final identity = local ?? await protocol.generateIdentity();
    if (local == null) {
      await store.saveIdentity(account.userId, identity);
    }
    if (remote == null) {
      await api.registerPublicKey(identity.publicKeyBase64);
    }

    final peers = await api.peers();
    final security = <String, PeerSecurity>{};
    for (final peer in peers) {
      security[peer.userId] = await _securityFor(
        account.userId,
        identity,
        peer,
      );
    }
    return SessionReady(
      account: account,
      identity: identity,
      peers: peers,
      security: security,
    );
  }

  Future<PeerSecurity> _securityFor(
    String userId,
    LocalIdentity identity,
    Peer peer,
  ) async {
    final remote = await ref.read(secureChatApiProvider).publicKey(peer.userId);
    if (remote == null ||
        remote.algorithm != SecureChatProtocol.publicKeyAlgorithm ||
        remote.version != SecureChatProtocol.keyVersion) {
      return PeerSecurity(
        peer: peer,
        status: remote == null
            ? PeerTrustStatus.missingKey
            : PeerTrustStatus.keyChanged,
        serverPublicKey: remote?.publicKey,
      );
    }
    final stored = await ref
        .read(accountStoreProvider)
        .readTrust(userId, peer.userId);
    if (stored == null) {
      return PeerSecurity(
        peer: peer,
        status: PeerTrustStatus.unverified,
        serverPublicKey: remote.publicKey,
      );
    }
    final fingerprint = await _fingerprint(
      identity,
      userId,
      peer,
      stored.publicKey,
    );
    if (stored.publicKey == remote.publicKey) {
      return PeerSecurity(
        peer: peer,
        status: PeerTrustStatus.verified,
        serverPublicKey: remote.publicKey,
        trustedPublicKey: stored.publicKey,
        previousPublicKey: stored.previousPublicKey,
        fingerprint: fingerprint,
      );
    }
    return PeerSecurity(
      peer: peer,
      status: PeerTrustStatus.keyChanged,
      serverPublicKey: remote.publicKey,
      trustedPublicKey: stored.publicKey,
      previousPublicKey: stored.previousPublicKey,
      fingerprint: fingerprint,
    );
  }

  Future<String> _fingerprint(
    LocalIdentity identity,
    String userId,
    Peer peer,
    String peerPublicKey,
  ) {
    return ref
        .read(protocolProvider)
        .fingerprint(
          userIdA: userId,
          publicKeyA: identity.publicKey,
          userIdB: peer.userId,
          publicKeyB: base64Decode(peerPublicKey),
        );
  }

  bool _matches(PublicKeyInfo remote, LocalIdentity? local) {
    return local != null &&
        remote.algorithm == SecureChatProtocol.publicKeyAlgorithm &&
        remote.version == SecureChatProtocol.keyVersion &&
        remote.publicKey == local.publicKeyBase64;
  }
}
