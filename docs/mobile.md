# SecureChat mobile app

The Flutter app lives in `mobile/`. The package name is `securechat`. The application id on iOS and Android is `com.securechat.assessment.securechat`. The display name is SecureChat. Supported platforms are iOS and Android.

The installed SDK used for this implementation is Flutter 3.47.7 and Dart 3.13.5. Direct dependencies, as resolved in `mobile/pubspec.lock`:

| Package | Version | Role |
| --- | --- | --- |
| `flutter_riverpod` | 3.5.0 | Session and chat state |
| `dio` | 5.11.1 | HTTP client |
| `flutter_secure_storage` | 11.2.0 | Tokens and key material |
| `cryptography` | 2.9.0 | X25519, HKDF-SHA256, AES-256-GCM, SHA-256 |
| `uuid` | 4.6.0 | Client message ids |
| `flutter_lints` | 6.0.0 | Analyzer lints |

## Architecture

```text
ui/                  Material 3 screens and the shared theme
features/session/    Sign-in, identity registration, peer trust
features/chat/       History, send, retry, and polling
core/crypto/         The envelope protocol
core/network/        Dio client and the API types
core/storage/        Secure-storage wrapper and account keys
core/config/         Base URL and the debug certificate
```

Screens:

- Startup, while a saved session is checked
- Login
- A blocking identity screen when this device cannot use the registered public key
- Conversation list
- Secure chat
- Contact fingerprint confirmation
- Profile, including logout
- Security, describing the real protocol limits

The theme, colors, and shared lockup live in `mobile/lib/ui/app_theme.dart`. Presentation widgets do not encrypt and do not call the API. Controllers do that.

Outgoing bubbles are on the right. Incoming bubbles are on the left. The interface is English and left to right. A verified label is shown only after the user confirms the fingerprint. Messages from an unconfirmed contact stay hidden. A failed send keeps one local row and retries the same envelope.

## Session storage

`flutter_secure_storage` holds two separate groups of keys.

The session group is `session.token`, `session.userId`, `session.username`, `session.displayName`, and `session.expiresAt`. Logout calls `POST /auth/logout` when a token is present. The server revokes that JWT only when the call succeeds. The client then clears this group and drops the in-memory token, including when the call does not succeed. A `401` clears the same local session. Identity keys are not deleted, so a later login on this device can still open old messages.

The identity group is `identity.{userId}.private` and `identity.{userId}.public`. The private value is the base64 of the 32-byte X25519 scalar. Trust records are `trust.{userId}.{peerId}.public`, `.verifiedAt`, and an optional `.previous`. They are scoped by the signed-in user id.

The app does not write message plaintext, passwords, or tokens to application logs. The HTTP client has no body logger.

## Run against the local API

Start the API from the repository root first. See the root [README](../README.md). The default mobile URL is `https://localhost:7077`.

```bash
cd mobile
flutter pub get
flutter run
```

Override the URL when the API is not on that address:

```bash
flutter run --dart-define=SECURECHAT_BASE_URL=https://localhost:7077
```

Certificate trust is in [local-https.md](local-https.md). Debug builds can add one extra PEM certificate and still trust the normal system roots:

```bash
flutter run --dart-define=SECURECHAT_DEV_CERT="$PWD/../dev-certs/aspnet-localhost.crt"
```

`SECURECHAT_DEV_CERT` is ignored when the app is not a debug build. Release builds do not add that certificate. The client does not accept certificates through a permissive callback, and Android cleartext traffic stays off.

Sign in as `alice` on one install and `bob` on another. Passwords come from the API's user secrets. They are not in the app.

## Two installs

List devices, then start one process per device:

```bash
flutter devices
flutter run -d <first-device-id>
flutter run -d <second-device-id>
```

Use the iOS Simulator for one account. For Android, run `adb reverse tcp:7077 tcp:7077` so the emulator's `localhost` is the Mac, then start the second `flutter run`. Sign each install into a different demo account. Each person confirms the fingerprint on their own device before that device will send. The displayed values match because both devices hash the same identities. The server does not record either confirmation.

## Show that the database has ciphertext

Send a message whose text you can recognize, then read the stored envelope:

```bash
sqlite3 backend/Cyberani.SecureChat.Api/appdata/securechat.db \
  "SELECT algorithm, ciphertext, nonce FROM EncryptedMessages ORDER BY CreatedAt DESC LIMIT 3;"
```

`ciphertext` is base64 of the AES-GCM ciphertext with the tag appended. Decoding it does not produce the message you typed. The message text is not in `associatedData` or `extensions`. The private key is not in the database.

## Tests

From `mobile/`:

```bash
dart format .
flutter analyze
flutter test
```

The tests cover key agreement, encryption in both directions, Unicode text, unique nonces, a wrong key, a tampered ciphertext, tampered associated data, fingerprint stability, an unconfirmed peer, a changed peer key, a revoked session that keeps the identity key, a rejected login, and a retry that posts the same ciphertext and client message id. A widget test checks the login screen at 320 by 640 points.

## Store preparation

These steps are preparation only. This repository has not been submitted to either store.

- Keep the display name SecureChat and the id `com.securechat.assessment.securechat`, or change both together before creating the store records.
- Use your own signing key and an Apple distribution certificate. Do not ship the ASP.NET development certificate or `SECURECHAT_DEV_CERT`.
- Replace the debug API URL with the production HTTPS origin through `--dart-define=SECURECHAT_BASE_URL=...` for the release build. The release client trusts the platform roots only.
- Declare the encryption in the store questionnaires. The app uses HTTPS plus X25519, HKDF-SHA256, and AES-256-GCM. Do not describe it as Signal or as having forward secrecy.
- Provide a privacy description: the account password is sent to the API, the private key stays on the device, and message text is encrypted before upload.
- Add screenshots that contain no passwords, tokens, private keys, or real personal messages.
- The icon is an original navy shield and check.

## Known limits

- One device per account. There is no key backup and no way to replace a registered public key.
- Static identity keys, so there is no forward secrecy.
- History is the newest 100 messages the server returns. There is no cursor.
- New messages are loaded by a four-second poll while the app is in the foreground, and by pull to refresh. The poll does not run in the background and does not overlap itself.
- There are no attachments, groups, push notifications, or delivery receipts.
- A lost private key makes existing messages unreadable. The app will not mint a new identity over the registered one.
