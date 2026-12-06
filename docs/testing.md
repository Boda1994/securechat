# Testing

Results below are from commands that were actually run. Historical checks are labeled with the phase that produced them. Nothing in this file is a stand-in for a test that was not executed.

The live demo database was not reset. Before and after the clean-install run it had 2 users and 8 encrypted messages, and its file size and modification time were unchanged. User secrets for the main project were not rewritten. Password hashes, ciphertext, tokens, and private keys were not printed.

## Automated, this phase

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

The temporary checkout, database, and process were removed afterward. The Android debug APK was built from the main workspace, not from that deleted checkout, so the package is the one kept for submission. See the build section below.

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
| iOS login, messaging, and history between Alice and Bob | Verified in earlier phases | Eight encrypted messages, both directions, still present |
| Matching verified fingerprints | Verified on 6 December 2026 | Both simulators showed the same grouped fingerprint. Screenshots are in `docs/assets/screenshots/` |
| Fingerprint remains available after verification | Verified | Chat header opens the verified screen with Done. Widget tests cover the trust record |
| Session survives restart | Verified earlier, and again when the simulators were reopened | A signed-in Alice session restored. Bob's simulator had returned to the sign-in screen after an earlier expiry and was signed in again as Bob. Identity keys were not regenerated |
| Message retry after a connection failure | Verified in an earlier manual session | The history contains the retry demonstration message. A screenshot of the failed row itself was not captured. The retry test posts the original envelope |
| Privacy overlay | Verified on Android in Phase 4 for the cover behavior, and by a widget test for the 14px label | No new overlay screenshot was taken in this phase |
| Profile and logout | Implemented and used in earlier iOS sessions | No profile screenshot is in the current gallery |
| Android install, HTTPS, and privacy cover on an emulator | Partially verified in Phase 4 | Login and messaging on Android were not executed |
| Android runtime in this phase | Not executed | No emulator was started |

## Builds

| Build | Result |
| --- | --- |
| iOS Simulator debug, isolated clone, 6 December 2026 | Succeeded. The checkout was deleted afterward |
| iOS Simulator debug, main workspace, 6 December 2026 | Succeeded in 42.2 seconds. `mobile/build/ios/iphonesimulator/Runner.app` |
| Android debug APK, main workspace, 6 December 2026 | Succeeded in 44.9 seconds. `mobile/build/app/outputs/flutter-apk/app-debug.apk` (about 234 MB, debug build, not committed) |
| .NET build, main workspace and isolated clone | Succeeded with 0 warnings and 0 errors |

The same afternoon, the main workspace also ran `dart format` (26 files, no changes), `flutter analyze` (no issues), `flutter test` (27 passed), and `dotnet test` (24 passed).

The iOS app id is `com.securechat.assessment.securechat`. Simulator installs of the fingerprint update were made earlier without uninstalling the existing apps. This documentation pass did not uninstall them and did not erase simulator data.

## What was not claimed

- No Android-to-Android or Android-to-iOS conversation was completed.
- No App Store or Play Store submission was made.
- No third-party security certification was performed.
- The clean install did not click through the Flutter UI. It proved the API, tests, and iOS compile from a fresh checkout.
