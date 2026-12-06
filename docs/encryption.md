# SecureChat message encryption

This is the protocol implemented by `mobile/lib/core/crypto/secure_chat_protocol.dart`. The server stores the envelope and does not encrypt or decrypt it.

The protocol uses static X25519 identity keys. It is not the Signal protocol. It does not provide perfect forward secrecy. A copy of either participant's private key can decrypt every message that used that identity.

## Hashing and encryption

Hashing and encryption do different jobs.

A cryptographic hash, here SHA-256, turns an input into a fixed digest. The app uses it only to display a fingerprint of the two public keys. A hash is not reversible and is not a way to hide a message. The same inputs always produce the same digest, which is why both people can compare fingerprints.

Encryption hides a message so that only someone with the right key can read it. SecureChat uses authenticated encryption: AES-256-GCM both hides the message and rejects a ciphertext or a metadata string that was changed.

Password hashing is separate and stays on the server. ASP.NET Core `PasswordHasher` stores a PBKDF2 password hash. The mobile app sends the password only to `POST /auth/login` over HTTPS. It does not derive message keys from the password, and it does not store the password.

## Asymmetric and symmetric keys

X25519 is the asymmetric step. Each device generates an identity key pair. The private key stays in platform secure storage. The 32-byte public key is registered with the server as standard base64, with `algorithm` `X25519` and version `1`.

X25519(local private key, peer public key) produces a shared secret. The operation is commutative, so Alice's private key with Bob's public key and Bob's private key with Alice's public key produce the same secret. The shared secret is not sent anywhere.

The client rejects a peer public key that is not 32 bytes or is all zeroes. After X25519 it also rejects an all-zero shared secret. RFC 7748 permits that defensive check when a small-order input collapses the shared secret. It does not require the check. The `cryptography` 2.9.0 package performs the scalar multiplication and does not do that check itself. A rejected key never becomes an AES key, and this check does not change the envelope of a message that was sealed to a normal public key.

HKDF-SHA256 turns that secret into a 32-byte AES key. The salt is the UTF-8 bytes of the fixed label `securechat-hkdf-salt-v1`. It is a domain separator, not a random salt. The info string binds the direction and both identities:

```text
securechat-hkdf-v1 || 0x00
|| lowercase(sender user id) || 0x00
|| lowercase(recipient user id) || 0x00
|| sender public key bytes || 0x00
|| recipient public key bytes
```

Alice to Bob and Bob to Alice therefore use different AES keys, even though the X25519 secret is the same. Each side derives the key for a stored message from its own private key, the peer public key it already trusts, and the sender and recipient ids on that message.

AES-256-GCM is the symmetric step. Each encryption uses a new 12-byte random nonce from the library. The 16-byte authentication tag is appended to the ciphertext.

## Plaintext and wire format

The plaintext is UTF-8 JSON, not the raw message string:

```json
{"v":1,"text":"Hello","sentAt":"2026-11-30T19:30:00.000Z"}
```

`sentAt` is UTC and is inside the authenticated ciphertext. The server's `createdAt` is not authenticated. The chat shows the decrypted `sentAt` when it can open the message.

The `POST /messages` body is:

| Field | Value |
| --- | --- |
| `envelopeVersion` | `1` |
| `algorithm` | `X25519-HKDF-SHA256-AES-256-GCM` |
| `ciphertext` | Standard base64 of `ciphertext bytes \|\| 16-byte tag` |
| `nonce` | Standard base64 of the 12-byte nonce |
| `associatedData` | The canonical string below |
| `senderKeyVersion` | `1` |
| `recipientKeyVersion` | `1` |
| `clientMessageId` | A new UUID when the user sends. A retry reuses the same id |
| `extensions` | `{"protocol":"securechat-v1"}` |

The associated data is this string, joined with `|`:

```text
securechat-aad-v1|1|X25519-HKDF-SHA256-AES-256-GCM|{senderId}|{recipientId}|1|1|{clientMessageId}
```

User ids are trimmed and lowercased. AES-GCM authenticates the UTF-8 bytes of that string. On open, the app rebuilds the string from the conversation it already trusts: the local user id, the peer id, and the client message id. It compares that string with the server's `associatedData` and then passes only the rebuilt string to AES-GCM. A server-supplied string that does not match is rejected and is never used as the authentication input by itself.

Opening a message also rejects:

- an envelope version, algorithm, or key version other than the values above
- a message whose sender and recipient are not the local user and the open peer
- a ciphertext that is not longer than 16 bytes, or a nonce that is not 12 bytes
- an AES-GCM authentication failure, including a tampered ciphertext, tag, nonce, or associated-data byte
- a decrypted JSON object that is not version `1` or has no string `text` and parseable `sentAt`

A retry of a failed send posts the original body again, including the same ciphertext, nonce, and `clientMessageId`. It does not encrypt the text a second time.

## Fingerprints and trust

The fingerprint is the uppercase hex SHA-256 of:

```text
securechat-fingerprint-v1
{userId}:{base64 public key}
{userId}:{base64 public key}
```

The two identity lines are sorted before hashing, so Alice and Bob compute the same value. The screen groups the hex into sets of four characters, four groups per line. Copying copies that grouped text.

The app will not encrypt a new message until the user confirms that fingerprint. Confirmation stores the peer public key under `trust.{localUserId}.{peerId}`. Keys for one account are not reused for another.

After that confirmation, the chat header stays tappable. The name, the verified status, and a chevron open the same fingerprint screen. When the server key still matches the trusted key, the screen shows the verified status and **Done**. Done only closes the screen. It does not write a new trust record and it does not change `verifiedAt`. An unverified contact still uses **Confirm fingerprint matches**. A server key that differs from the trusted key is shown as a key change, with **Confirm the new fingerprint**, and is never labeled verified.

If the server later returns a different public key for that peer, sending is blocked and the screen says the key changed. History can still be opened with the previously trusted key, and with one earlier key kept after an explicit confirmation. The new key is not used until the user confirms its fingerprint. There is no silent replacement.

If this device has no private key, or its public key does not match the key already registered for the account, the app stops and asks the user to sign out. It does not generate a replacement identity or call `POST /users/public-key` again. The server also returns `409` if a second registration is attempted.

## What this design does not do

- It rejects an all-zero X25519 shared secret. RFC 7748 permits that check. The check is not a full blacklist of every small-order point.
- It does not ratchet keys, delete old keys, or give forward secrecy.
- It does not support more than one device for an account. A new phone cannot recover the private key from the server.
- It does not authenticate the server's `createdAt`, delivery, or read state. The app does not show delivery or read receipts.
- It does not prove that the person reading the fingerprint out of band is who the account name says they are, beyond the keys the two people compare.
- It does not stop the server from withholding messages, reordering them, or repeating an old ciphertext. Repeating the same sender and `clientMessageId` is the server's idempotency rule. The client treats that id as the message identity.
- It is a demonstration protocol for two people. It is not a production messenger.
