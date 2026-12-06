# Security review

Review date: 6 December 2026. Scope: the ASP.NET Core API, the Flutter client, the SQLite schema, dependencies, and the files tracked by Git. The live Alice and Bob database was opened read-only. No password, token, private key, or ciphertext was printed. Android emulators were not started.

This review did not find a way for one authenticated user to read another pair's messages, forge a JWT with the `none` algorithm, or replace a registered public key. It also did not prove that the system is free of every defect.

## Findings

### Medium — X25519 all-zero result was accepted

`cryptography` 2.9.0 returns the shared secret from `sharedSecretSync` without checking that it is not all zeroes. RFC 7748 permits that defensive check and does not require it. A public key of 32 zero bytes, or another input that collapses the agreement, would have been usable as HKDF input.

The client now rejects a peer public key that is not 32 bytes or is all zeroes, and it rejects an all-zero shared secret before HKDF. `POST /users/public-key` rejects those values when `algorithm` is `X25519`. Existing envelopes are unchanged because a normal X25519 public key does not produce an all-zero secret.

Verified by `unusable X25519 public keys are rejected before encryption` and `X25519_registration_rejects_the_wrong_length_and_all_zeroes`.

Remaining risk: the check is the all-zero rule, not a list of every small-order point. A future library upgrade should be checked for the same behavior.

### Low — Android backup could include application data

The manifest did not set `android:allowBackup`. The platform default is to allow backup. Token and key material are in the Android Keystore-backed store, which does not restore with a normal backup, but other app files should not be offered for backup on a messaging demo.

`android:allowBackup="false"` and `android:usesCleartextTraffic="false"` are now set. The iOS keychain accessibility was left as `first_unlock`. Changing it could hide keys already stored for Alice and Bob. An encrypted device backup can still include those keychain items. That is an accepted limitation.

### Informational — accepted boundaries

- Identity keys are static. Compromise of a private key exposes every message sealed to that identity. There is no forward secrecy and no server-side recovery.
- One device owns an account. The client will not generate a second key when the server already has one.
- The server sees sender, recipient, time, algorithm names, key versions, client message ids, nonces, and associated data. It does not see plaintext from the legitimate client.
- The server cannot prove that a ciphertext field is encrypted. It checks size, base64, and private-key markers only.
- AES-GCM nonces are random 12-byte values. A collision is unlikely at this message volume and is not tracked in a nonce database.
- Replaying a stored ciphertext under a new `clientMessageId` creates another row. The same id is idempotent.
- Login limiting is per process and per connection address. It resets on restart.
- Logout revokes one token. Password hashes use the ASP.NET Core Identity PBKDF2 defaults. Raising the iteration count would rewrite hashes on the next successful login, including the live demo accounts, so the count was left unchanged.
- `GET /messages` returns at most 100 messages.
- Debug builds trust one extra public certificate when `SECURECHAT_DEV_CERT` is set. Release and profile builds ignore it.
- The privacy overlay hides the app switcher preview. It does not set Android `FLAG_SECURE`, so a normal screenshot still works for the demo.

No critical or high issue was confirmed in this pass.

## Backend

Authentication uses HMAC-SHA256 with issuer, audience, lifetime, and signature checks. `ValidAlgorithms` and `AlgorithmValidator` allow only HS256. The user id comes from `sub`. Message send ignores any client-supplied sender. Listing requires the caller to be a participant. Public-key registration is insert-only and the unique index closes the check-then-insert race. Message idempotency uses `(SenderId, ClientMessageId)` and returns 409 when the same id is reused with a different payload. Request bodies are limited to 256 KB. Errors are problem responses without stack traces. Logs omit passwords, tokens, and ciphertext. The signing key is not in `appsettings.json`.

## Protocol

The client uses `package:cryptography` for X25519, HKDF-SHA256, AES-256-GCM, and SHA-256. The envelope is version 1. Associated data binds the protocol label, algorithm, sender, recipient, key versions, and client message id. Directional HKDF info separates Alice-to-Bob from Bob-to-Alice. Retry keeps the original sealed envelope. Fingerprints are SHA-256 of a labeled encoding of both user ids and public keys, sorted so both people see the same value. Unverified peers cannot be sent a message. A changed server key blocks send and leaves history decryptable with the trusted key.

## Mobile

Session tokens and private keys use `flutter_secure_storage`. Identity keys are stored under the user id and are not deleted on logout. `AndroidOptions.resetOnError` is false, so a cipher error does not wipe the store. Dio has timeouts and no logging interceptor. The app polls only while resumed and skips a poll that is already running. The development certificate is added only when `kDebugMode` is true, on top of the system trust anchors.

## Database

The schema stores password hashes, public keys, ciphertext, optional nonce and associated data, sender and recipient ids, and revoked token ids. The live demo database still contains Alice, Bob, and eight encrypted messages. The Android lab database is separate and was not modified by this review. Plaintext is not a column.

## Dependencies and repository

See the Phase 5 report for the command output. No tracked database, private key, signing key, or Android lab secret was found in the tree. Git history was not rewritten.
