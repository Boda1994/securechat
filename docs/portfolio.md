# Portfolio notes

These notes are for a possible future personal portfolio. They are not a submission by themselves.

Do not publish this repository, these notes, or the original assessment until that assessment's confidentiality and intellectual-property terms allow it. The assessment document is not in this repository. Nothing here publishes the project, opens a pull request, or creates a license. No license file was added because publication rights were not established.

This is an independent technical exercise. It is not a Cyberani product, an Aramco product, or an endorsed deployment. Do not add those logos or claim a commercial launch, a user count, or production traffic.

## CV project description

SecureChat is a two-person mobile messenger. A Flutter client encrypts each message with static X25519, HKDF-SHA256, and AES-256-GCM before an ASP.NET Core API stores the ciphertext in SQLite. The server authenticates with JWT and never receives private keys or plaintext.

## CV bullets

- Built a Flutter iOS and Android client and an ASP.NET Core API that store ciphertext only, with X25519 key agreement, HKDF-SHA256, and AES-256-GCM on the device.
- Required an out-of-band SHA-256 fingerprint match before send, and kept a verified fingerprint viewable later without rewriting the trusted key.
- Covered login, token revocation, conversation isolation, tampered ciphertext, and session restoration with automated tests, and documented the lack of forward secrecy and multi-device recovery.

## GitHub repository description

Two-person Flutter messenger with device-side X25519 and AES-256-GCM. The ASP.NET Core API stores ciphertext and cannot decrypt it.

## Suggested topics

`flutter` `dart` `aspnetcore` `dotnet` `sqlite` `end-to-end-encryption` `x25519` `aes-gcm`

Use those topics only if the repository is yours to publish.

## LinkedIn draft

I completed a technical assessment messenger called SecureChat. The Flutter app encrypts messages on the device with X25519, HKDF-SHA256, and AES-256-GCM. An ASP.NET Core API stores the ciphertext in SQLite and never sees the private keys. Both people compare a SHA-256 fingerprint before the first send, and they can open that fingerprint again after verification.

It is a two-person demo with static identity keys, one device per account, and no forward secrecy. I used AI-assisted tools and reviewed the protocol, tests, and documentation myself. I am not presenting it as a production messenger or as a product of any employer.

Publish that text only if the assessment allows public discussion of the work.

## Skills the project can support in an interview

- Flutter application structure, Riverpod state, and platform secure storage
- ASP.NET Core APIs, JWT, EF Core, and SQLite
- Password hashing versus message encryption
- A concrete end-to-end envelope, including associated data and idempotent retry
- Trust-on-first-use verification and what a key change should do
- Test design for cryptographic failures and authorization
- Honest limits: metadata, static keys, single device, no key recovery

## AI-assisted development

AI tools were used for implementation, review, testing, and documentation. The protocol, storage rules, and tests in this repository are the implementation that was reviewed. An interview should assume the author can explain every choice and change the code without the tool.

## Technical overview

Alice and Bob sign in to a local HTTPS API. Each device generates one X25519 identity, registers the public key once, and refuses to replace it. Each device blocks sending until the person using it confirms the fingerprint locally. The server does not enforce that confirmation. Messages are JSON sealed with AES-256-GCM. The API returns those envelopes to the two participants. Logout revokes one token and leaves the identity key on the device.
