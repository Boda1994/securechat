# Demo guide

Use this sequence in a technical review. Start from the existing API and the two clients. Do not delete the database, uninstall the apps, or generate new identity keys unless you are demonstrating a disposable checkout.

The example below uses the local Development profile. Passwords are the values you stored in user secrets. This guide does not contain them.

## 1. Start the backend

```bash
dotnet run --project backend/Cyberani.SecureChat.Api --launch-profile https
```

Show `https://localhost:7077/openapi/v1.json` and a `401` from `GET /users/peers` without a token.

## 2. Launch two clients

Use two iOS Simulators, or one simulator and one Android device when Android runtime has been verified on that machine. Sign in as `alice` on one and `bob` on the other. This repository's completed manual demo used two iOS Simulators. Android runtime testing is still incomplete.

## 3. Sign in

Each login sends the password once over HTTPS. The app stores the access token in platform secure storage. It does not use the password as a message key.

## 4. Identity keys

On first sign-in, the device generates an X25519 key pair, stores the private scalar locally, and registers the 32-byte public key. A later sign-in reuses that key. If the server already has a public key and this device does not have the matching private key, the app stops. It does not create a replacement and it does not call `POST /users/public-key` again.

## 5. Compare fingerprints

Open the conversation. Before that device has confirmed the contact, sending is blocked and the screen offers **Confirm fingerprint matches**. Confirmation is stored only on that device. The server does not record it, and it does not unlock the other phone. After verification, tap the contact name, **Verified contact**, or the chevron. Both phones compute the same grouped SHA-256 fingerprint. A confirmed device shows the verified status and **Done**.

Done only closes the screen. A key that no longer matches the stored public key is shown as **Key change blocked**, never as verified.

## 6. Send encrypted messages

Send from each side. The composer is available only when the peer is verified and the server public key still matches the trusted key. The other phone shows the text after its next poll or a refresh.

## 7. History

Leave the conversation and open it again, or restart the app and sign in as the same account. History is decrypted on the device from the stored ciphertext. The API returns at most the newest 100 messages.

## 8. Ciphertext in SQLite

Stop before you print password hashes, public-key bytes, tokens, or full ciphertext if the room should not see those values. These queries show that a message row exists and that the stored payload is not the typed text:

```bash
sqlite3 backend/Cyberani.SecureChat.Api/appdata/securechat.db <<'SQL'
SELECT COUNT(*) AS users FROM Users;
SELECT COUNT(*) AS messages FROM EncryptedMessages;
SELECT algorithm,
       length(ciphertext) AS ciphertext_chars,
       length(nonce) AS nonce_chars,
       substr(ciphertext, 1, 8) || '...' AS ciphertext_prefix
FROM EncryptedMessages
ORDER BY CreatedAt;
SQL
```

The prefix is opaque base64. Decoding it does not produce the message. The text is not stored in `associatedData`. There is no private-key column. Do not run `SELECT passwordHash` or `SELECT publicKey`.

The live assessment database, checked without printing those columns, still has two users and eight encrypted messages. A clean checkout creates its own empty database and does not change that file.

## 9. Connection failure and retry

Turn the API off, send a message, and show the failed row. Start the API again and retry. The client posts the original ciphertext, nonce, and `clientMessageId`. It does not seal the text a second time. The server returns the original row when that payload matches, and `409` when the same id is reused with a different payload.

A screenshot of the failed row was not captured in the current gallery. The behavior is covered by the Flutter retry test and by an earlier manual check.

## 10. Passwords and sessions

The server stores a PBKDF2 hash from ASP.NET Core `PasswordHasher`. Unknown users and wrong passwords return the same `401` title. The JWT is HMAC-SHA256, lasts 60 minutes, and is rejected after logout because its `jti` is stored. Logout deletes the session keys on the device and leaves the identity key in place.

## 11. Limitations

Say these limits directly:

- Identity keys are static. There is no forward secrecy.
- One device owns an account. The server cannot restore a private key.
- The server sees who talked to whom, when, and the envelope metadata.
- The server cannot prove that a ciphertext field is actually encrypted.
- This is not the Signal protocol and it is not a production messenger.

Production work that is not in this repository: a key ratchet, multi-device identity, explicit key rotation that keeps old public keys, cursor-based history, a shared database for more than one API instance, and store signing with a production HTTPS origin.

## Submission checklist

The assessment asks for a GitHub repository the reviewers can run. These items are still manual:

- [ ] Create or update the GitHub repository. This workspace has not been pushed.
- [ ] If the repository is private, grant the assessment team access.
- [ ] Confirm the README, `docs/`, source, tests, and commit history are on that remote.
- [ ] Do not upload the original assessment PDF, user secrets, `appdata/securechat.db`, `android-lab/`, or `dev-certs/`.
- [ ] Be ready to demonstrate two clients, the matching fingerprints, and a ciphertext row.
- [ ] Be ready to explain the protocol and to change the code during the review.
- [ ] State that Android runtime testing is incomplete on this machine.
- [ ] State that AI tools were used and that you can explain and modify the result.

Completed before that manual step: Flutter source for iOS and Android, the API, local commits, documentation, automated tests, an iOS simulator build, and an Android debug APK build. See [assessment-compliance.md](assessment-compliance.md) and [testing.md](testing.md).
