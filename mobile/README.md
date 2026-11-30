# SecureChat

Private by design. This is the iOS and Android client for the SecureChat assessment API.

The app signs in as Alice or Bob, keeps the access token in platform secure storage, and encrypts each message on the device before `POST /messages`. The protocol, threat limits, and setup are in [../docs/encryption.md](../docs/encryption.md), [../docs/mobile.md](../docs/mobile.md), and [../docs/local-https.md](../docs/local-https.md).

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

The default API is `https://localhost:7077`. Pass `--dart-define=SECURECHAT_BASE_URL=...` to point somewhere else. A debug-only extra certificate is `--dart-define=SECURECHAT_DEV_CERT=/path/to/public.crt`. Release builds ignore that path.

Do not put passwords, signing keys, or development certificates in this directory.
