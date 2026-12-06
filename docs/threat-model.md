# Threat model

SecureChat is a two-account assessment messenger. The phone encrypts. The API stores ciphertext and public metadata. This is not a production threat model and it does not claim MASVS certification.

## Assets

| Asset | Where it lives | Who should be able to read it |
| --- | --- | --- |
| Password | Typed on the device, sent once over HTTPS | The API, only long enough to verify the PBKDF2 hash |
| Password hash | SQLite `Users` | Nobody in the client |
| Access token | Platform secure storage | The signed-in app, until logout or expiry |
| X25519 private key | Platform secure storage, per user id | That device only |
| X25519 public key | Device and SQLite `UserPublicKeys` | Any authenticated participant |
| Plaintext message | Device memory while the chat is open | The two participants, after they verify fingerprints |
| Ciphertext, nonce, associated data | SQLite `EncryptedMessages` | The API stores them. Only the participants can decrypt |
| Conversation fingerprint | Computed on the device | The two people comparing it out of band |

## Trust boundaries

```mermaid
flowchart LR
  subgraph phone [Participant device]
    UI[Flutter UI]
    Proto[X25519 HKDF AES-GCM]
    Store[Platform secure storage]
  end
  subgraph host [Local API host]
    API[ASP.NET Core API]
    DB[(SQLite)]
  end
  UI --> Proto
  Proto --> Store
  UI -->|HTTPS JSON| API
  API --> DB
```

The API is outside the encryption boundary. A correct client never sends plaintext, the private key, the shared secret, or the AES key. The server cannot check that a different client obeyed that rule.

## Authentication

```mermaid
sequenceDiagram
  participant App
  participant API
  participant DB
  App->>API: POST /auth/login
  API->>DB: Load user and PBKDF2 hash
  API-->>App: JWT sub, jti, exp
  App->>App: Store token in secure storage
  App->>API: Bearer request
  API->>API: Check HMAC-SHA256, issuer, audience, exp, jti
  API->>DB: Reject jti if revoked
```

Logout stores the presented `jti`. A second token for the same user stays valid until it expires or is logged out.

## Key agreement and verification

```mermaid
sequenceDiagram
  participant Alice
  participant API
  participant Bob
  Alice->>Alice: Generate X25519 identity
  Alice->>API: POST /users/public-key
  Bob->>API: GET Alice's public key
  Bob->>Bob: SHA-256 fingerprint of both ids and public keys
  Bob->>Alice: Compare fingerprint out of band
  Bob->>Bob: Store the confirmed public key
```

Sending from that device stays disabled until its user confirms. The API does not store verification, so one confirmation does not verify the contact on the other device. Afterward, either person can open the chat header and read the same fingerprint. That view does not store a new trust record. If the server later returns a different public key, sending stops and the new key is not labeled verified. History still decrypts with the key that was confirmed.

The structural diagrams, including retry and the database relationships, are in [architecture.md](architecture.md).

## Message delivery

```mermaid
sequenceDiagram
  participant Sender
  participant API
  participant Recipient
  Sender->>Sender: X25519, HKDF, AES-256-GCM
  Sender->>API: POST /messages ciphertext and public metadata
  API->>API: Store bytes, sender is the JWT subject
  Recipient->>API: GET messages with the sender
  Recipient->>Recipient: Rebuild associated data and decrypt
```

The AES key depends on the direction, both user ids, and both public keys. The authentication tag covers the ciphertext and the rebuilt associated data. The server copy of associated data is compared with that reconstruction and is not trusted by itself.

## Threats

| Threat | What the design does | What remains |
| --- | --- | --- |
| Guessed password | PBKDF2, same error for unknown user and bad password, login rate limit | The limit is in memory and per process. The demo passwords are only as strong as the values supplied outside the repo. |
| Stolen token | HTTPS, secure storage, logout revocation, 60-minute expiry | Another device that copied the token works until expiry. There is no device binding. |
| Forged JWT | HMAC-SHA256 only. `none` and other algorithms are rejected. | The signing key must stay out of the repository and out of logs. |
| Read another user's mailbox | Queries require the caller to be sender or recipient | A database operator can read ciphertext and metadata. |
| Replace a public key | Second registration returns 409. The client will not mint a replacement. | The first registration is trusted only after the fingerprint comparison. |
| Small-order X25519 key | Client and `X25519` registration reject an all-zero key and an all-zero shared secret | This is not a full small-order blacklist. |
| Tampered ciphertext or metadata | AES-GCM and the associated-data comparison fail closed | The user sees an authentication failure, not the altered text. |
| Replay of the same send | The same sender and `clientMessageId` returns the original row | A new `clientMessageId` around an old ciphertext is a new row. The server can also withhold or reorder messages. |
| Server compromise | The attacker gets ciphertext and metadata, not the private keys | Metadata shows who talked to whom and when. A malicious server can serve a different public key to a user who has not verified it. |
| Device compromise | Secure storage raises the bar against casual extraction | A compromised device exposes the token, the private key, and the open plaintext. Static keys mean past and future messages for that identity are exposed. |
| Lost phone | The private key is not on the server | That account cannot be recovered. The app will not register a new key over the old one. |
| Cleartext or debug certificate in release | Cleartext is disabled. The development certificate is added only in debug mode. | Debug builds on a simulator trust the supplied public development certificate. |

## Accepted limitations

Static identity keys, one device per account, no private-key recovery, and no forward secrecy are deliberate boundaries of this assessment. They are also stated in the security screen of the app.
