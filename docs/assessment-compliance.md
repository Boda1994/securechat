# Assessment compliance

Source: `SWE - Mobile Chalange.pdf` (Senior Consultant Software Engineer – Mobile Technologies), read from the local Downloads folder on 6 December 2026. The PDF is not part of this repository. The assignment says the submission deadline is two weeks after the assessment is received. This project recorded receipt on 26 November 2026 and a submission date of 10 December 2026.

The assignment allows AI tools if the author understands and owns the result. AI-assisted tools were used for implementation, review, testing, and documentation. The cryptographic protocol, storage rules, and tests in this repository are the implementation that was reviewed.

A production-ready messenger is explicitly not required. Incomplete items below are limitations, not silent gaps.

| Requirement | Where it is implemented | Evidence | Status |
| --- | --- | --- | --- |
| Flutter app for iOS and Android | `mobile/` | iOS Simulator debug builds succeeded, including a clean checkout on 6 December 2026. An Android debug APK is produced from the same source. Android runtime testing is incomplete. On 6 December 2026 a small API 35 emulator booted far enough to show the splash screen, then its UI services stopped responding. Login was not completed. | Implemented. Android runtime remains manual. |
| Two users exchange text messages | Chat screen, `POST /messages`, `GET /messages` | iOS manual test: eight encrypted messages between Alice and Bob, both directions. Backend test `Encrypted_message_is_stored_and_returned_only_to_participants`. | Verified on iOS. Not re-run on Android in this phase. |
| End-to-end encryption | `mobile/lib/core/crypto/secure_chat_protocol.dart` | Protocol tests encrypt, decrypt, and reject tampered ciphertext and metadata. The API stores ciphertext and has no decrypt operation. | Implemented and covered by tests. |
| Login and logout | `AuthController`, login and profile screens | Backend authentication tests, including logout revocation. iOS manual login and logout were confirmed before this phase. | Implemented. |
| Conversation history | `GET /messages`, chat screen | iOS manual confirmation that history survived restart. Backend test returns the stored ciphertext to the participants. | Implemented. The API returns at most 100 messages. |
| Session survives restart | `account_store.dart`, `session_controller.dart` | `account_persistence_test.dart`. iOS manual re-login kept the same identity keys. | Implemented. |
| Network and application errors | Session and chat error states, retry | Widget and session tests for an unavailable server and a failed send. iOS manual retry was confirmed before this phase. | Implemented. |
| Lightweight REST backend | `backend/Cyberani.SecureChat.Api` | Controllers for the suggested auth, public-key, and message routes, plus `GET /users/peers`. | Implemented. |
| Two predefined accounts | `DemoUserSeeder` | Alice and Bob are created only when seeding is enabled and the passwords come from outside the repo. | Implemented. |
| Authentication and authorization | JWT bearer, fallback authenticated policy | Tests reject missing tokens, `none`, HS384, wrong issuer, and wrong audience. | Implemented. |
| Public-key exchange and verification | Public-key endpoints, verify screen, chat header | Registration tests. The app requires an out-of-band fingerprint match before send. After verification, the chat header opens the same fingerprint with Done and does not rewrite trust. A changed key is not labeled verified. iOS screenshots show the same grouped fingerprint on both simulators. | Implemented and checked on iOS. |
| Store and retrieve ciphertext | `MessageService` | Message tests compare the stored ciphertext with the submitted value and do not find it in logs. | Implemented. |
| No unauthorized conversation access | `MessageService.ListAsync` filters on the caller | Charlie receives an empty list for Alice and Bob's conversation in the message test. | Implemented and tested. |
| Server cannot decrypt | No server crypto for messages | Code review. The API never derives a message key. | Implemented. The server still cannot prove a client sent ciphertext rather than plaintext. |
| Secure token and key storage | `flutter_secure_storage` | Identity is stored separately from the session. Logout clears only session keys. | Implemented. |
| Established cryptographic libraries | `cryptography` 2.9.0, ASP.NET Core `PasswordHasher` and `JwtSecurityToken` | No hand-written AES, SHA-256, or X25519 implementation. | Implemented. |
| No hardcoded credentials | User secrets, `android-lab/lab.env` gitignored | Repository scan in this phase. | Implemented. Demo passwords are supplied at setup. |
| Sensitive data kept out of logs | Auth and message tests assert logs | `ShowPII` is false. EF sensitive logging is off. Dio has no body logger. | Implemented. |
| Secure API communication | HTTPS, no cleartext, debug-only dev certificate | `app_config.dart`, Android manifest, `docs/local-https.md` | Implemented. |
| Session management | 60-minute JWT, revocation on logout, client expiry check | Authentication tests. | Implemented. Revocation is per token, not per user. |
| Clean architecture and tests | Feature folders, services, widget and integration tests | `flutter analyze`, `flutter test`, `dotnet test` | Implemented. |
| README topics | `README.md`, `docs/encryption.md`, `docs/security.md`, `docs/mobile.md`, `docs/architecture.md` | Hashing versus encryption, symmetric versus asymmetric, algorithms, key lifecycle, password hashing, store publication, limitations, setup, and architecture diagrams. | Implemented across the README and `docs/`. |
| Local backend is enough | Kestrel on localhost | No cloud deployment. | Matches the assignment. |
| Real-time messaging not required | Four-second poll while resumed | Documented limitation. | Accepted. |
| User registration not required | No public register endpoint | Only seeded accounts. | Matches the assignment. |
| AI use disclosed | README disclosure and this file | — | Disclosed. |
| GitHub submission with history | Local commits | Push and publication were intentionally not done from this workspace. A private repository must grant the reviewers access. The original assessment PDF is not in the repository. | Remaining manual step. |
| Two running clients for the reviewer | iOS simulators were used for the demo | Both iOS simulators showed the same verified fingerprint on 6 December 2026. Android emulator boot is not reliable on this machine. | iOS pair verified. Android pair not demonstrated. |

No optional feature in the PDF was skipped by renaming it as done. Cloud hosting, WebSockets, and self-registration were explicitly not required.

## This documentation pass

Completed in the repository: the README, architecture diagrams, quick start, demo guide, testing record, portfolio notes, and interview outline. Real iOS screenshots are in `docs/assets/screenshots/`. Profile, the privacy overlay, and the failed-send row were not captured.

Partially verified: Android has a debug build and an earlier emulator check of HTTPS and the privacy cover. Messaging on Android was not run.

Remaining manual actions: push the repository if the assessment requires GitHub, grant access when the repository is private, and capture the three missing screenshots if the review wants them. Do not publish the original assessment document. Do not claim employer endorsement.

The clean-install procedure is recorded in [testing.md](testing.md). It used a separate secrets id so it could not overwrite the existing user-secrets file.
