# SecureChat

SecureChat is a two-person messenger built for a technical assessment and kept as a portfolio project. Alice and Bob sign in to an ASP.NET Core API. The Flutter app encrypts every message on the device before the server stores it.

The server stores password hashes, public keys, and opaque ciphertext. It does not encrypt or decrypt messages, and it does not accept private keys or shared secrets. The on-device protocol is static X25519 with HKDF-SHA256 and AES-256-GCM. It is not the Signal protocol and it does not provide forward secrecy. Details are in [docs/encryption.md](docs/encryption.md).

This is an independent assessment project. It is not an official Cyberani or Aramco product, and it does not use those logos.

## Screenshots

The login screen below is the iOS Simulator with an empty form. It contains no password, token, or key. Chat, fingerprint, and settings screens are not included here because they depend on a signed-in demo and must not be faked.

![SecureChat login on the iOS Simulator](docs/screenshots/ios-login.png)

## Backend architecture

The API is one project, `backend/Cyberani.SecureChat.Api`, with a small set of folders:

| Folder | Responsibility |
| --- | --- |
| `Controllers` | HTTP adapters for auth, public keys, and messages |
| `Services` | Login, public-key registration, and message storage |
| `Security` | JWT creation, claim reading, and logout revocation |
| `Data` | EF Core context, entity configuration, and migrations |
| `Entities` | `User`, `UserPublicKey`, `EncryptedMessage`, `RevokedToken` |
| `Dtos` | Request and response contracts |
| `Validation` | Public-key material checks |
| `Configuration` | Options and startup checks |
| `Infrastructure` | SQLite paths, seeding, errors, and security headers |

`tests/Cyberani.SecureChat.Api.Tests` exercises the HTTP pipeline against a separate SQLite file per test. `mobile/` is the Flutter client. `docs/` holds the API, security, encryption, threat model, assessment compliance, and mobile notes.

Authenticated requests take the user id from the JWT `sub` claim. Message and public-key operations do not trust a sender id supplied in the body or in a header.

## Technology choices

- ASP.NET Core 10 Web API on .NET 10.
- SQLite through EF Core, which is enough for this single-node assessment and keeps the demo reproducible. It is not a multi-instance production database.
- JWT bearer authentication with HMAC-SHA256. The signing key comes from user secrets or the environment.
- ASP.NET Core `PasswordHasher` (PBKDF2). Only the hash is stored.
- xUnit and `WebApplicationFactory` for integration tests.
- A local `dotnet-ef` tool for migrations.

## Prerequisites

- .NET SDK 10.0.404, or another 10.x SDK allowed by `global.json`
- Git
- OpenSSL or another generator for the JWT signing key (`openssl rand -base64 48`)

The API itself needs the .NET SDK. Running the mobile app also needs Flutter 3.47.7 or another 3.47-compatible SDK, Dart 3.13.5, and Xcode or the Android SDK for the platform you launch.

Local HTTPS uses the ASP.NET Core development certificate for `localhost`. The iOS Simulator and the Android Emulator need different hostnames and trust steps. Those steps are manual and are documented in [docs/local-https.md](docs/local-https.md). This project does not disable TLS certificate validation, and setup does not change the Mac or emulator trust stores.

## Local setup

From the repository root, this script stores a generated signing key and the two demo passwords in .NET user secrets, outside the repository, and applies migrations:

```bash
bash scripts/dev-setup.sh
```

The password prompts do not echo. To avoid the prompts, set `ALICE_PASSWORD` and `BOB_PASSWORD` in the environment for that command only. Add `--test` to run the suite, or `--start` to launch the API after setup. The script does not trust a development certificate.

The same steps can be run by hand. They are listed in the following sections.

## Environment configuration

The API reads configuration from `appsettings.json`, environment variables, and Development user secrets. Do not put signing keys or passwords in `appsettings.json`.

Required setting:

| Configuration key | Environment variable | Purpose |
| --- | --- | --- |
| `Jwt:SigningKey` | `Jwt__SigningKey` | HMAC key, at least 32 characters |

Optional settings:

| Configuration key | Environment variable | Default |
| --- | --- | --- |
| `Jwt:Issuer` | `Jwt__Issuer` | `cyberani-securechat` |
| `Jwt:Audience` | `Jwt__Audience` | `cyberani-securechat-mobile` |
| `Jwt:ExpirationMinutes` | `Jwt__ExpirationMinutes` | `60` (allowed range 5–240) |
| `ConnectionStrings:Default` | `ConnectionStrings__Default` | `Data Source=appdata/securechat.db` |
| `LoginRateLimit:PermitLimit` | `LoginRateLimit__PermitLimit` | `10` attempts per minute per client address |

Demo account settings are below. An empty template is in `docs/env.example`. The application does not load that file automatically.

User secrets stay outside the repository. The API project already has a user-secrets id.

```bash
dotnet user-secrets set "Jwt:SigningKey" "$(openssl rand -base64 48)" \
  --project backend/Cyberani.SecureChat.Api
```

Startup fails if the signing key is missing, shorter than 32 characters, or still a placeholder.

## Demo account initialization

The supported accounts are `alice` (display name Alice) and `bob` (display name Bob). There is no public registration endpoint.

Supply both passwords from outside the process, then turn seeding on:

```bash
dotnet user-secrets set "DemoUsers:Seed" "true" \
  --project backend/Cyberani.SecureChat.Api
dotnet user-secrets set "DemoUsers:AlicePassword" "<alice-password>" \
  --project backend/Cyberani.SecureChat.Api
dotnet user-secrets set "DemoUsers:BobPassword" "<bob-password>" \
  --project backend/Cyberani.SecureChat.Api
```

The same values can be provided as `DemoUsers__Seed`, `DemoUsers__AlicePassword`, and `DemoUsers__BobPassword`. Each password must be 12 to 128 characters, the two passwords must differ, and they must not be common values such as `password` or `changeme`.

Seeding creates a user only when that username is absent. It stores a password hash and does not change an existing hash. To replace a demo password, stop the API and delete the SQLite file:

```bash
rm -f backend/Cyberani.SecureChat.Api/appdata/securechat.db
```

Start the API again with the new passwords. There is no password-reset endpoint.

## Database migrations

EF Core migrations live in `backend/Cyberani.SecureChat.Api/Data/Migrations`.

Install the local tool and apply migrations explicitly:

```bash
dotnet tool restore
dotnet tool run dotnet-ef database update --project backend/Cyberani.SecureChat.Api
```

`database update` writes `backend/Cyberani.SecureChat.Api/appdata/securechat.db`. The API also applies pending migrations when it starts. On more than one server, two processes can race while migrating, so a production deployment should run `database update` as its own step and then start the app.

The database directory is `appdata/`, not the `Data/` source folder. On a case-insensitive disk those names would be the same directory, so the SQLite file stays outside the source tree. SQLite files, WAL files, user secrets, and `.env` files are gitignored. Foreign keys are enabled on file-backed connections.

## Run the backend

```bash
dotnet run --project backend/Cyberani.SecureChat.Api
```

The first launch profile listens on `https://localhost:7077` and `http://localhost:5205`. HTTP requests redirect to HTTPS. Simulator URLs and certificate trust are in [docs/local-https.md](docs/local-https.md). In Development, the OpenAPI document is `https://localhost:7077/openapi/v1.json`. It is not mapped outside Development.

A request without a bearer token receives `401`. Login responses and message responses are sent with `Cache-Control: no-store`.

## API endpoints

| Method | Path | Auth | Result |
| --- | --- | --- | --- |
| `POST` | `/auth/login` | No | Access token |
| `POST` | `/auth/logout` | Yes | `204`; revokes the presented token |
| `POST` | `/users/public-key` | Yes | Registers the caller's public key |
| `GET` | `/users/{id}/public-key` | Yes | Current public key for that user |
| `GET` | `/users/peers` | Yes | Other accounts, without keys or secrets |
| `POST` | `/messages` | Yes | Stores ciphertext |
| `GET` | `/messages` | Yes | Messages involving the caller |

`GET /messages` accepts `with={userId}` and `limit` (default 50, maximum 100). The sender is the authenticated user. A `senderId` field or `X-Sender-Id` header in the request is ignored.

The request and response contract is in [docs/api.md](docs/api.md). Logout limits and the public-key change policy are in [docs/security.md](docs/security.md). The client envelope is in [docs/encryption.md](docs/encryption.md).

## Mobile app

The Flutter client is `mobile/`. Its layout is `ui/` for screens, `features/` for session and chat state, and `core/` for the protocol, Dio client, and secure storage. Resolved libraries are Riverpod 3.5.0, Dio 5.11.1, flutter_secure_storage 11.2.0, cryptography 2.9.0, and uuid 4.6.0.

```bash
cd mobile
flutter pub get
flutter run
```

The default base URL is `https://localhost:7077`. Android needs `adb reverse tcp:7077 tcp:7077` because the development certificate is for `localhost`. Dart's HTTP client does not use Android Network Security Config, so a debug build can be given one public certificate with `--dart-define=SECURECHAT_DEV_CERT=...`. Release builds ignore that path. The steps are in [docs/local-https.md](docs/local-https.md) and [docs/mobile.md](docs/mobile.md).

Run a second `flutter run -d <other-device>` and sign in as the other demo user. Confirm the security fingerprint on both phones before sending. To show that the database holds ciphertext, query `EncryptedMessages.ciphertext` after a send. Decoding that base64 value does not produce the typed message.

## Automated tests

```bash
dotnet test Cyberani.SecureChat.slnx
```

Each test host gets its own SQLite file under the test output directory. Tests create Alice, Bob, and a third user directly in that database so they can prove that a non-participant cannot read a conversation. They do not use developer user secrets or the demo passwords.

The suite covers successful login, invalid credentials, missing and rejected tokens, logout of one token, revocation during the JWT clock-skew window, rejection of the `none` and HS384 algorithms, wrong issuer and audience, public-key registration and retrieval, the peer directory, rejection of a second key and of private-key material, ciphertext storage, conversation isolation, sender spoofing, invalid bodies, and login rate limiting.

From `mobile/`, `dart format`, `flutter analyze`, and `flutter test` cover the envelope protocol, peer trust, session restoration, retries, and the login layout.

## Current limitations

- Message keys are static identity keys. There is no ratchet and no forward secrecy. One device owns an account, and a lost private key cannot be recovered from the server. The app will not replace a public key that is already registered.
- Logout revokes only the token that was presented. Another login for the same user remains valid until it expires or is logged out. Revocation rows live in this SQLite database until one minute after the token expiry. Restoring an older database can make a revoked token work again until it expires.
- `GET /messages` returns at most the newest 100 messages. Older history has no cursor yet. The app polls every four seconds while it is in the foreground.
- Login limiting is in memory, per process, and keyed by the immediate connection address. A reverse proxy would need its own forwarding configuration before that limit means one client.
- Re-registering a public key returns `409 Conflict` and does not change the stored key. A future explicit rotation flow should append a new version and keep the old public key. That flow is not implemented.
- There is no self-registration, password reset, message delete, attachment, or delivery receipt. The app does not show delivery or read receipts.
- SQLite and the in-memory revocation list are for this single-node demo. Multiple API instances need a shared database.
- Clients can put data in ciphertext or metadata fields. The server checks encoding, size, and private-key markers. It cannot prove that a field is free of plaintext. The Flutter client encrypts before it calls `POST /messages`.
- The server's `createdAt` is not inside the authenticated ciphertext. The visible message time comes from the encrypted payload when decryption succeeds.

## Disclosure

AI-assisted development tools were used for implementation, testing, and documentation.
