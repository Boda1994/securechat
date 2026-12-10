# Testing

Results below are historical results from the original assessment validation. They were recorded on 6 December 2026 and are not a new validation of the later documentation edits. Nothing in this file is a stand-in for a test that was not executed.

The live demo database was not reset. Before and after the clean-install run it had 2 users and 8 encrypted messages, and its file size and modification time were unchanged. User secrets for the main project were not rewritten. Password hashes, ciphertext, tokens, and private keys were not printed.

## Automated checks on 6 December 2026

Executed on 6 December 2026 from an isolated clone of `c3eebd1`. The clone used a new user-secrets id, a temporary SQLite file, generated passwords that were not printed, and `https://localhost:7091`. TLS validation stayed on. `curl` retrieved the OpenAPI document without a certificate bypass.

| Command | Result |
| --- | --- |
| `dotnet restore` | Restored the API and the test project |
| `dotnet tool restore` | Restored `dotnet-ef` 10.0.15 |
| `dotnet build` | Succeeded, 0 warnings, 0 errors |
| `dotnet test` | 24 passed, 0 failed, 0 skipped |
| API startup and `GET /openapi/v1.json` | Document loaded. Paths included `/auth/login`, `/auth/logout`, `/users/public-key`, and `/messages` |
| `POST /auth/login` as the temporary Alice | HTTP 200 with an access token. The token was not printed |
| `GET /users/peers` with that token | HTTP 200 |
| Temporary database | 2 users, 0 messages |
| API log | Did not contain the temporary passwords or signing key |
| `flutter pub get` | Dependencies resolved |
| `flutter analyze` | No issues |
| `flutter test` | 27 passed |
| `flutter build ios --simulator --debug` | Built `Runner.app` |

The temporary checkout, database, and process were removed afterward. The Android debug APK was built from the main workspace, not from that deleted checkout. The package was not committed. See the build section below.

## Automated coverage

Backend integration tests, in `tests/Cyberani.SecureChat.Api.Tests`:

- Login success, invalid credentials, and the same error for an unknown user
- Missing, malformed, `none`, HS384, wrong-issuer, and wrong-audience tokens
- Logout revocation, including during the JWT clock-skew window
- Public-key registration, retrieval, duplicate registration, and private-key material rejection
- X25519 registration rejects the wrong length and an all-zero key
- Peer directory
- Ciphertext storage and return only to the participants
- A third user receives an empty list for someone else's conversation
- Sender spoofing is ignored
- Invalid bodies and login rate limiting
- Demo seeding does not replace an existing password hash

Flutter tests, in `mobile/test`:

- X25519 agreement, both directions, Unicode text, and unique nonces
- A wrong key, tampered ciphertext, and tampered associated data
- Unusable public keys and an all-zero shared secret are rejected before encryption
- Fingerprint stability for the same identities
- An unconfirmed peer cannot be used to send
- A changed peer key is not treated as verified
- A verified, unchanged key can be opened from the chat header. Done does not change `verifiedAt` or the stored public key
- An unverified header still shows **Confirm fingerprint matches**
- Session restoration keeps the identity key after the session keys are cleared
- A failed send retries the same ciphertext and client message id
- Login layout, including a narrow screen and a privacy cover whose label is 14px with no underline
- An unavailable server shows an error instead of a blank page

## Manual

| Check | Status | Evidence |
| --- | --- | --- |
| iOS login, messaging, and history between Alice and Bob | Verified in earlier sessions | Eight encrypted messages, both directions, still present |
| Matching verified fingerprints | Verified on 6 December 2026 | Both simulators showed the same grouped fingerprint. Screenshots are in `docs/assets/screenshots/` |
| Fingerprint remains available after verification | Verified | Chat header opens the verified screen with Done. Widget tests cover the trust record |
| Session survives restart | Verified earlier, and again when the simulators were reopened | A signed-in Alice session restored. Bob's simulator had returned to the sign-in screen after an earlier expiry and was signed in again as Bob. Identity keys were not regenerated |
| Message retry after a connection failure | Verified in an earlier manual session | The history contains the retry demonstration message. A screenshot of the failed row itself was not captured. The retry test posts the original envelope |
| Privacy overlay | Verified on Android in an earlier emulator session for the cover behavior, and by a widget test for the 14px label | No overlay screenshot was captured |
| Profile and logout | Implemented and used in earlier iOS sessions | No profile screenshot is in the current gallery |
| Android install, HTTPS, and privacy cover on an emulator | Partially verified in an earlier emulator session | Login and messaging on Android were not executed |
| Android runtime on 6 December 2026 | Blocked | A new small API 35 emulator booted and the lab app reached its splash screen. The UI services then stopped responding. Login and the later checks were not run |

## Builds

| Build | Result |
| --- | --- |
| iOS Simulator debug, isolated clone, 6 December 2026 | Succeeded. The checkout was deleted afterward |
| iOS Simulator debug, main workspace, 6 December 2026 | Succeeded in 42.2 seconds. `mobile/build/ios/iphonesimulator/Runner.app` |
| Android debug APK, main workspace, 6 December 2026 | Succeeded in 44.9 seconds. `mobile/build/app/outputs/flutter-apk/app-debug.apk` (about 234 MB, debug build, not committed) |
| .NET build, main workspace and isolated clone | Succeeded with 0 warnings and 0 errors |

The same afternoon, the main workspace also ran `dart format` (26 files, no changes), `flutter analyze` (no issues), `flutter test` (27 passed), and `dotnet test` (24 passed).

The iOS app id is `com.securechat.assessment.securechat`. Simulator installs of the fingerprint update were made without uninstalling the existing apps and without erasing simulator data.

## Android runtime attempt, 6 December 2026

The host is an Intel x86_64 Mac with 16 GB of memory. The earlier Pixel 7 Pro emulators used a 1440×3120 display. The API 37 image uses a 16 KB page size, and a windowed emulator process had previously crashed with `SIGILL` while painting its Qt window. Those AVDs were not wiped or deleted. The iOS simulators were already shut down. The iOS database still has 2 users and 8 encrypted messages, and its size and modification time did not change.

A new AVD, `SecureChat_Lab_API35`, was created from `system-images;android-35;google_apis;x86_64`. It uses a 480×800 display, 2 CPU cores, SwiftShader, and a headless window so the emulator does not paint a Qt skin. The isolated lab API listened on `https://localhost:7088`. It reported that `lab-a` and `lab-b` already existed and that their password hashes were not changed. The lab database had 2 users and 0 messages. The debug APK was rebuilt with `SECURECHAT_BASE_URL=https://localhost:7088` and `SECURECHAT_DEV_CERT=/data/local/tmp/aspnet-localhost.crt`, installed with `adb install -r`, and launched. `adb reverse tcp:7088 tcp:7088` was set, and the public localhost certificate was pushed to `/data/local/tmp`. Certificate validation was not disabled.

`sys.boot_completed` became `1`, and `pm path android` returned the framework package. One screenshot showed the SecureChat shield on a white splash screen. After that, `screencap`, `uiautomator`, and `logcat` stopped returning, while the emulator process used roughly three CPU cores. The guest did not stay usable long enough to sign in.

Not executed on Android in this attempt: login, logout, a completed HTTPS API call from the app, public-key registration, private-key persistence, session restoration, fingerprint verification, message delivery, history, retry, and the recent-apps cover. No second client was started. The app was not pointed at Alice or Bob.

The emulator was stopped. The new AVD was left in place. The lab database was left in place.

A physical phone can finish the same checks without the emulator:

1. Start the lab with `bash scripts/start-android-lab.sh`. Read `android-lab/lab.env` locally for `lab-a` and `lab-b`. Do not commit that file or point the phone at port 7077.
2. Enable USB debugging and accept the computer's debugging prompt.
3. Run `adb reverse tcp:7088 tcp:7088`.
4. `adb push dev-certs/aspnet-localhost.crt /data/local/tmp/aspnet-localhost.crt` and `adb shell chmod 644 /data/local/tmp/aspnet-localhost.crt`.
5. Build and install the debug APK with `--dart-define=SECURECHAT_BASE_URL=https://localhost:7088` and `--dart-define=SECURECHAT_DEV_CERT=/data/local/tmp/aspnet-localhost.crt`.
6. Sign in as `lab-a`, then `lab-b`, on that phone or on a second device that also uses the reverse tunnel. Compare the fingerprints before sending.

## What was not claimed

- No Android-to-Android or Android-to-iOS conversation was completed.
- No App Store or Play Store submission was made.
- No third-party security certification was performed.
- The clean install did not click through the Flutter UI. It proved the API, tests, and iOS compile from a fresh checkout.
