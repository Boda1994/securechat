# SecureChat

![SecureChat](docs/assets/brand/banner.svg)

SecureChat is a two-person messenger. The Flutter app encrypts every message on the device. An ASP.NET Core API stores the ciphertext in SQLite and never receives the private keys.

It was built as a senior mobile-engineering assessment and kept in a form that can also be read as a portfolio project, subject to that assessment's publication rules. It is not a Cyberani or Aramco product, and it does not use those logos.

The protocol is static X25519, HKDF-SHA256, and AES-256-GCM. It is not the Signal protocol and it does not provide forward secrecy. The short version is below. The byte layout is in [docs/encryption.md](docs/encryption.md).

## Contents

- [Features](#features)
- [Stack](#stack)
- [Architecture](#architecture)
- [Screenshots](#screenshots)
- [Authentication](#authentication)
- [End-to-end encryption](#end-to-end-encryption)
- [Fingerprint verification](#fingerprint-verification)
- [Run it locally](#run-it-locally)
- [Tests and builds](#tests-and-builds)
- [Repository](#repository)
- [Limitations](#limitations)
- [Publication](#publication)
- [AI-assisted development](#ai-assisted-development)

## Features

- Sign in and sign out for two seeded accounts, `alice` and `bob`
- A session that survives an app restart until the token expires
- Device-side encryption and decryption, with history loaded from stored ciphertext
- SHA-256 conversation fingerprints that both people can compare before the first send
- The same fingerprint remains available from the chat header after verification, without confirming again
- A changed peer key blocks sending and is never shown as verified
- Failed sends retry the original ciphertext and client message id
- A privacy cover over the app while it is not in the foreground

## Stack

![.NET](https://img.shields.io/badge/.NET-10-512BD4)
![ASP.NET Core](https://img.shields.io/badge/ASP.NET%20Core-Web%20API-512BD4)
![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B)
![Dart](https://img.shields.io/badge/Dart-3.13-0175C2)
![SQLite](https://img.shields.io/badge/SQLite-EF%20Core-003B57)

| Piece | Choice |
| --- | --- |
| Mobile | Flutter, Riverpod 3.5.0, Dio 5.11.1, flutter_secure_storage 11.2.0 |
| Cryptography | `cryptography` 2.9.0 for X25519, HKDF-SHA256, AES-256-GCM, and SHA-256 |
| API | ASP.NET Core 10, JWT HMAC-SHA256, ASP.NET Core `PasswordHasher` (PBKDF2) |
| Data | SQLite through EF Core, one local file |
| Tests | xUnit with `WebApplicationFactory`, Flutter widget and protocol tests |

There is no continuous-integration badge because this repository does not ship a CI workflow.

## Architecture

```mermaid
flowchart LR
  subgraph phones [Participant devices]
    app[Flutter app]
    keys[Private keys in secure storage]
  end
  subgraph server [Local API]
    api[ASP.NET Core]
    db[(SQLite ciphertext)]
  end
  app --> keys
  app -->|HTTPS| api
  api --> db
```

The phone is the encryption boundary. SQLite stores password hashes, public keys, ciphertext, and public metadata such as sender, recipient, time, nonce, and associated data. It does not store plaintext or private keys.

Diagrams for sign-in, key registration, fingerprint checks, delivery, retry, and the tables are in [docs/architecture.md](docs/architecture.md). The threat model is in [docs/threat-model.md](docs/threat-model.md).

## Screenshots

These are iOS Simulator captures of the running app. The login form is empty. The conversation text is the demo history already on the devices. The fingerprint is a public comparison value, not a private key. Android screens are not shown because Android runtime messaging was not completed.

| | |
| --- | --- |
| ![Login](docs/assets/screenshots/ios-login.jpg) | ![Conversations](docs/assets/screenshots/ios-conversation-list.jpg) |
| Sign in. The password is not used to encrypt messages. | Alice's conversation list. Bob is a verified contact. |
| ![Alice chat](docs/assets/screenshots/ios-chat-alice.jpg) | ![Bob chat](docs/assets/screenshots/ios-chat-bob.jpg) |
| Alice's chat. The header chevron opens the fingerprint. | Bob's chat for the same conversation. |
| ![Alice fingerprint](docs/assets/screenshots/ios-fingerprint-alice.jpg) | ![Bob fingerprint](docs/assets/screenshots/ios-fingerprint-bob.jpg) |
| Alice views the verified fingerprint and taps Done. | Bob's screen shows the same grouped hex. |
| ![Security](docs/assets/screenshots/ios-security.jpg) | ![Limits](docs/assets/screenshots/ios-security-limitations.jpg) |
| Security notes for keys, storage, and passwords. | The app states the static-key limits in the product. |

A wider view of the fingerprint explanation is in [docs/assets/screenshots/ios-security-fingerprint.jpg](docs/assets/screenshots/ios-security-fingerprint.jpg). Profile, the privacy overlay, and the failed-send row were not captured in this set. Those behaviors are described in [docs/testing.md](docs/testing.md).

## Authentication

`POST /auth/login` checks the username and a PBKDF2 password hash. Unknown users and wrong passwords return the same `401`. The access token is an HMAC-SHA256 JWT with a 60-minute lifetime. The signing key is not in the repository.

The app stores the token in platform secure storage. Logout revokes that token's `jti` and deletes the session keys. The identity key stays on the device, so a later sign-in can still open old messages. Details are in [docs/security.md](docs/security.md).

## End-to-end encryption

Hashing and encryption do different jobs. SHA-256 identifies the two public keys. It does not hide a message. AES-256-GCM hides the message and rejects a changed ciphertext. Password hashing stays on the server and is not an input to the message key.

X25519 is the asymmetric step. Each device generates one key pair. The private key stays on the device. The public key is registered once. X25519 produces a shared secret, and HKDF-SHA256 turns it into a direction-specific AES key. Alice-to-Bob and Bob-to-Alice therefore use different keys.

The client rejects a public key that is not 32 bytes or is all zeroes, and it rejects an all-zero shared secret before HKDF. `cryptography` 2.9.0 does not perform that check itself.

The server stores the envelope. It cannot decrypt it, and it also cannot prove that a non-compliant client put ciphertext rather than plaintext in that field. The legitimate client encrypts before `POST /messages`.

## Fingerprint verification

The fingerprint is the SHA-256 of a stable labeled encoding of both user ids and public keys, sorted so both devices show the same value. The screenshots above match.

Each device stores its own confirmation. Sending from a device stays disabled until the person using that device confirms the fingerprint. The server does not record or require the confirmation, and one person's confirmation does not unlock the other device. After confirmation, that device's chat header opens the fingerprint again. **Done** does not rewrite the trusted key. If the device later sees a different public key, it says the key changed and does not label the new key verified.

## Run it locally

The shortest path, including certificate setup and two clients, is [docs/quick-start.md](docs/quick-start.md). A review meeting sequence is [docs/demo-guide.md](docs/demo-guide.md). HTTPS hostnames are in [docs/local-https.md](docs/local-https.md).

Prerequisites: .NET SDK 10.0.404 or another 10.x SDK allowed by `global.json`, Flutter 3.47.x, Git, and OpenSSL. iOS needs Xcode. Android needs the Android SDK.

```bash
bash scripts/dev-setup.sh
dotnet run --project backend/Cyberani.SecureChat.Api --launch-profile https
```

`scripts/dev-setup.sh` stores a generated signing key and two demo passwords in .NET user secrets, outside the repository, then applies migrations. It does not trust a certificate and it does not print the secrets. Replace the prompted passwords with your own. Do not commit them.

Every clone of this repository shares one user-secrets id. Running setup in a second checkout updates that shared file. The default SQLite file is `backend/Cyberani.SecureChat.Api/appdata/securechat.db` inside that checkout. Do not delete an existing database if you need its accounts and messages.

```bash
cd mobile
flutter pub get
flutter run -d <ios-simulator-id> \
  --dart-define=SECURECHAT_BASE_URL=https://localhost:7077 \
  --dart-define=SECURECHAT_DEV_CERT="$PWD/../dev-certs/aspnet-localhost.crt"
```

Start a second `flutter run` on another simulator and sign in as the other account. Confirm the fingerprints, then send. Android uses `adb reverse` so the emulator can call `localhost`. Do not use `10.0.2.2` and do not disable certificate checks. Release builds ignore `SECURECHAT_DEV_CERT`.

To show that SQLite holds ciphertext rather than the typed message, use the queries in [docs/demo-guide.md](docs/demo-guide.md). They avoid password hashes and private keys.

The HTTP contract is [docs/api.md](docs/api.md). In Development, OpenAPI is `https://localhost:7077/openapi/v1.json`.

## Tests and builds

```bash
dotnet test Cyberani.SecureChat.slnx
cd mobile && dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test
```

Counts from the local runs recorded in [docs/testing.md](docs/testing.md):

| Check | Result |
| --- | --- |
| Backend integration tests | 24 passed, 0 failed |
| Flutter tests | 27 passed, 0 failed |
| `flutter analyze` | No issues |
| `dotnet build` | Succeeded with 0 warnings |
| iOS Simulator debug build | Succeeded |
| Android debug APK | Built successfully. The package is not committed |
| Android runtime | HTTPS and the privacy cover were checked earlier. On 6 December 2026 a smaller emulator reached the splash screen, then its UI services stopped responding. Messaging was not completed |

An isolated clone, with its own secrets id, database, passwords, and port, repeated restore, build, the 24 backend tests, API startup, OpenAPI, login, the 27 Flutter tests, and the iOS Simulator build. It did not change the existing demo database. See [docs/testing.md](docs/testing.md) before treating a future run as identical.

## Repository

```text
backend/Cyberani.SecureChat.Api    ASP.NET Core API and EF Core migrations
tests/Cyberani.SecureChat.Api.Tests Integration tests and their own SQLite files
mobile/                             Flutter client
docs/                               Architecture, security, API, and demo notes
docs/assets/                        Banner and simulator screenshots
scripts/dev-setup.sh                User secrets and migrations
scripts/start-android-lab.sh        Separate Android lab, not the iOS demo
```

`appdata/`, `dev-certs/`, `android-lab/`, user secrets, and `.env` files are gitignored.

## Limitations

- Static identity keys. There is no ratchet and no forward secrecy. One device owns an account, and a lost private key cannot be recovered from the server.
- The server sees who talked to whom and when. It can withhold, reorder, or repeat a ciphertext under a new client message id.
- Logout revokes only the token that was presented. `GET /messages` returns at most 100 messages. The app polls every four seconds while it is in the foreground.
- Login limiting is in memory and per process. SQLite is a single-node store.
- Rejecting an all-zero shared secret is a defensive check permitted by RFC 7748. It is not a full small-order blacklist.
- Android backup and cleartext traffic are disabled. Debug APK builds succeed. An earlier emulator session checked HTTPS and the privacy cover only. A later small emulator showed the splash screen and then stopped responding. Android login, messaging, and cross-platform delivery were not completed.

Future production work would add a ratchet, multi-device identity, explicit key rotation that keeps old public keys, cursor-based history, and a deployment with a public certificate. None of that is implemented here.

## Publication

Store preparation is documented in [docs/mobile.md](docs/mobile.md). This repository has not been submitted to the App Store or Google Play. A release build must use a production HTTPS origin and must not embed the ASP.NET development certificate.

No license file is included. Publication and intellectual-property terms of the original assessment still apply. Do not publish the assessment document, and do not describe this repository as an official product.

Personal portfolio wording, with those limits, is in [docs/portfolio.md](docs/portfolio.md). A review outline is in [docs/interview-presentation.md](docs/interview-presentation.md). Requirement-by-requirement status is in [docs/assessment-compliance.md](docs/assessment-compliance.md).

## AI-assisted development

AI-assisted development tools were used throughout the project to support implementation, debugging, code review, test creation, and documentation. Project direction, design decisions, functional validation, and iterative refinements were guided and reviewed by the candidate.
