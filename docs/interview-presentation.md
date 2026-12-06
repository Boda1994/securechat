# Interview presentation

A concise outline for a live review. Speak from the running simulators when they are available. This page is the backup if a simulator will not boot.

Screenshots are the real iOS Simulator captures in [assets/screenshots](assets/screenshots/). They contain demo conversation text and the public fingerprint. They do not contain passwords, tokens, or private keys. Profile, the privacy overlay, and the failed-send row were not captured in this set.

## 1. Overview

SecureChat lets two people exchange text that the server cannot read. The Flutter app encrypts. The ASP.NET Core API authenticates, stores public keys, and stores ciphertext in SQLite.

It was built for a mobile engineering assessment. It is not a product of the employer and it is not a production messenger.

## 2. Problem and objectives

The assessment asks for a Flutter app on iOS and Android, login and logout, history, a session that survives restart, visible error handling, and end-to-end encryption. The backend must support two accounts, keep other people out of a conversation, and never receive plaintext or private keys. A local API is enough. WebSockets and self-registration are not required.

The review also expects an explanation of the design, not only a demo.

## 3. Screenshots and features

| Screen | What to say |
| --- | --- |
| [Login](assets/screenshots/ios-login.jpg) | Empty form. The password is checked by the server and is not a message key. |
| [Conversation list](assets/screenshots/ios-conversation-list.jpg) | Alice is signed in. Bob is already a verified contact. |
| [Alice's chat](assets/screenshots/ios-chat-alice.jpg) | The header shows Bob, **Verified contact**, and a chevron. Tap it to open the fingerprint. |
| [Bob's chat](assets/screenshots/ios-chat-bob.jpg) | The same conversation from the other device. Outgoing bubbles are on the right. |
| [Alice's fingerprint](assets/screenshots/ios-fingerprint-alice.jpg) | Verified view with **Done**. This does not confirm the contact again. |
| [Bob's fingerprint](assets/screenshots/ios-fingerprint-bob.jpg) | The grouped hex matches Alice's screen. |
| [Security](assets/screenshots/ios-security.jpg) | The in-app explanation of keys, storage, and limits. |

The matching fingerprint in those two captures is:

```text
E1A4 7063 EFA7 4121
E5A5 D937 0040 2879
67FD 9B25 956D 759D
B1B7 0134 ED30 C07C
```

That value is the SHA-256 fingerprint of the two account ids and public keys. It is not a private key.

## 4. Architecture

Use the diagrams in [architecture.md](architecture.md).

One sentence: two phones hold private keys, and the API is outside the encryption boundary.

## 5. Authentication and session

Login returns an HMAC-SHA256 JWT. The app stores it in `flutter_secure_storage` with the expiry. Logout revokes that token's `jti` and deletes the session keys only. A restart before expiry restores the session and the same identity. A `401` or an expired token returns the user to sign-in without deleting the identity key.

## 6. Encryption and verification

Each device generates one X25519 key pair. The private scalar stays on the device. The public key is registered once.

X25519 produces a shared secret. HKDF-SHA256, with a fixed domain-separation salt, derives a different AES key for each direction. AES-256-GCM seals a small JSON object and authenticates a canonical associated-data string. The recipient rebuilds that string locally.

The fingerprint is SHA-256 of a labeled, sorted encoding of both user ids and public keys, so both screens match. Unverified peers cannot be sent a message, and their history stays hidden. After verification, the header opens the same fingerprint with **Done**. A changed server key blocks send and is not labeled verified. Older messages still open with the trusted key, plus one previous key after a later confirmation.

The client rejects a public key that is not 32 bytes or is all zeroes, and it rejects an all-zero shared secret before HKDF.

## 7. Database

SQLite stores the password hash, the public key, and the envelope. The envelope includes ciphertext, nonce, associated data, key versions, and the client message id. Show the safe queries in [demo-guide.md](demo-guide.md). The live demo still has two users and eight encrypted messages.

## 8. Testing

Automated coverage is in [testing.md](testing.md). Say which checks were automated, which were watched on the iOS Simulators, and which were not run.

Android has a debug APK build. Android runtime messaging was not completed on a stable emulator, so do not describe an Android conversation as verified.

## 9. Security findings and fixes

The review in [security-review.md](security-review.md) found no critical or high issue. The confirmed gap was that `cryptography` 2.9.0 does not reject an all-zero X25519 shared secret. The client and the X25519 registration endpoint now reject unusable keys and an all-zero secret. Android backup and cleartext traffic are explicitly disabled. The iOS keychain accessibility was left unchanged so existing identity keys stay readable.

## 10. Limitations and what would come next

- Static identity keys, so a stolen private key exposes old and new messages for that identity.
- No forward secrecy and no Signal-style ratchet.
- One device per account and no private-key recovery.
- The server sees metadata and can withhold or reorder messages.
- Random 12-byte nonces, with no nonce ledger.
- At most 100 messages returned, and a four-second foreground poll.
- Logout revokes one token, not every session for that user.

A production design would add a ratchet, multi-device identity, explicit rotation that keeps old public keys, and a deployment with a public certificate and a shared database.
