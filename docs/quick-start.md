# Quick start

This is the shortest path from a fresh clone to a local API and two Flutter clients. Passwords, the JWT signing key, and the development certificate private key stay outside the repository.

Commands use paths inside the clone. They do not depend on a particular macOS user, Desktop folder, or simulator UDID.

## Prerequisites

Check the tools before installing anything new:

```bash
dotnet --version
dotnet tool restore
flutter --version
openssl version
```

Expected SDK families:

- .NET SDK 10.0.404, or another 10.x SDK allowed by `global.json` (`rollForward` is `latestFeature`)
- Flutter 3.47.x with Dart 3.13.x. This project was built with Flutter 3.47.7 and Dart 3.13.5
- Xcode, for an iOS Simulator build
- Android SDK and a device or emulator, only when you launch Android
- Git and OpenSSL

`dotnet tool restore` installs the local `dotnet-ef` tool from `dotnet-tools.json`.

## One-time API setup

From the repository root:

```bash
bash scripts/dev-setup.sh
```

The script generates `Jwt:SigningKey` when one is missing, prompts for two different demo passwords of 12 to 128 characters, stores them in .NET user secrets, and applies EF Core migrations. The prompts do not echo. It does not trust a TLS certificate and it does not print the secrets.

To skip the prompts for one command, export throwaway values in that shell only:

```bash
export ALICE_PASSWORD='<choose-12-or-more-characters>'
export BOB_PASSWORD='<choose-a-different-password>'
bash scripts/dev-setup.sh
unset ALICE_PASSWORD BOB_PASSWORD
```

`<choose-12-or-more-characters>` is a placeholder. Use your own values. Do not commit them. The script rejects a short password, two identical passwords, and a few common values such as `password` and `changeme`.

The same steps by hand:

```bash
dotnet user-secrets set "Jwt:SigningKey" "$(openssl rand -base64 48)" \
  --project backend/Cyberani.SecureChat.Api
dotnet user-secrets set "DemoUsers:Seed" "true" \
  --project backend/Cyberani.SecureChat.Api
dotnet user-secrets set "DemoUsers:AlicePassword" "<alice-password>" \
  --project backend/Cyberani.SecureChat.Api
dotnet user-secrets set "DemoUsers:BobPassword" "<bob-password>" \
  --project backend/Cyberani.SecureChat.Api
dotnet tool restore
dotnet tool run dotnet-ef database update --project backend/Cyberani.SecureChat.Api
```

Seeding creates `alice` and `bob` only when those usernames are absent. It stores a password hash and does not replace an existing hash. There is no public registration endpoint and no password-reset endpoint.

### Clones share one secrets file

Every clone of this repository uses the same `UserSecretsId`. `dotnet user-secrets` and `scripts/dev-setup.sh` therefore update one machine-wide file, not a file inside the clone. Running setup in a second checkout can replace the signing key and the demo passwords used by every checkout.

The default database path is `appdata/securechat.db` inside that checkout. A second clone gets its own database unless user secrets set `ConnectionStrings:Default` to an absolute path. Do not delete an existing `securechat.db` if you want to keep its accounts and messages. Deleting it is only for a disposable database whose passwords you intend to replace.

## Start the API

```bash
dotnet run --project backend/Cyberani.SecureChat.Api --launch-profile https
```

The Development profile listens on `https://localhost:7077` and redirects `http://localhost:5205` to HTTPS. In Development, the OpenAPI document is:

```text
https://localhost:7077/openapi/v1.json
```

A request without a bearer token receives `401`. Certificate trust for simulators is in [local-https.md](local-https.md). Do not disable TLS validation.

## Flutter

```bash
cd mobile
flutter pub get
flutter run
```

The default API URL is `https://localhost:7077`. Sign in as `alice` on one device and `bob` on another. The passwords are the ones you stored in user secrets. They are not in the app.

List devices, then start a second process:

```bash
flutter devices
flutter run -d <first-device-id>
flutter run -d <second-device-id>
```

### iOS Simulator

The simulator shares the Mac network, so the base URL stays `https://localhost:7077`. Flutter's HTTP client on the simulator still needs the public development certificate even when the Mac keychain already trusts it. Export only the public certificate, as described in [local-https.md](local-https.md), then:

```bash
cd mobile
flutter run -d <ios-simulator-id> \
  --dart-define=SECURECHAT_BASE_URL=https://localhost:7077 \
  --dart-define=SECURECHAT_DEV_CERT="$PWD/../dev-certs/aspnet-localhost.crt"
```

Release and profile builds ignore `SECURECHAT_DEV_CERT`.

### Android

Do this only when a stable emulator or device is available. Do not point a fresh Android install at an existing iOS demo if you want those identities left untouched.

```bash
adb reverse tcp:7077 tcp:7077
adb push dev-certs/aspnet-localhost.crt /data/local/tmp/aspnet-localhost.crt
adb shell chmod 644 /data/local/tmp/aspnet-localhost.crt
cd mobile
flutter run -d <android-device-id> \
  --dart-define=SECURECHAT_BASE_URL=https://localhost:7077 \
  --dart-define=SECURECHAT_DEV_CERT=/data/local/tmp/aspnet-localhost.crt
```

`adb reverse` and the pushed certificate must be repeated after an emulator restart. Do not use `https://10.0.2.2:7077`. The certificate name is `localhost`, and this app does not bypass hostname checks. An isolated Android lab that does not share the iOS accounts is described in `scripts/start-android-lab.sh`. Its environment file is gitignored.

## Tests

```bash
dotnet test Cyberani.SecureChat.slnx
```

```bash
cd mobile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

Backend tests use their own SQLite files. They do not read developer user secrets or the demo passwords.

## What to open first

1. Sign in on both clients.
2. Open the other person.
3. Compare the conversation fingerprint. The two screens must show the same grouped hex.
4. Confirm once. After that, tap the name in the chat header to view the fingerprint again. Done does not ask you to confirm a second time.
5. Send a short message and confirm it appears on the other device.
