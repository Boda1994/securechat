# Architecture

SecureChat is a local two-person messenger. Each phone encrypts and decrypts. The API authenticates the caller, stores public keys, and stores ciphertext. It has no operation that decrypts a message.

The Flutter app is `mobile/`. The API is `backend/Cyberani.SecureChat.Api`. Integration tests live in `tests/Cyberani.SecureChat.Api.Tests`. Protocol details are in [encryption.md](encryption.md). The HTTP contract is in [api.md](api.md).

## System

```mermaid
flowchart LR
  subgraph alicePhone [Alice device]
    aliceUi[Flutter UI]
    aliceProto[X25519 HKDF AES-GCM]
    aliceStore[Platform secure storage]
  end
  subgraph bobPhone [Bob device]
    bobUi[Flutter UI]
    bobProto[X25519 HKDF AES-GCM]
    bobStore[Platform secure storage]
  end
  subgraph host [Local API host]
    api[ASP.NET Core API]
    db[(SQLite)]
  end
  aliceUi --> aliceProto
  aliceProto --> aliceStore
  bobUi --> bobProto
  bobProto --> bobStore
  aliceUi -->|HTTPS JSON| api
  bobUi -->|HTTPS JSON| api
  api --> db
```

The private keys stay in the platform secure stores. SQLite holds password hashes, public keys, ciphertext, public envelope metadata, and revoked token ids. Plaintext is not a column.

## Backend

| Folder | Responsibility |
| --- | --- |
| `Controllers` | Auth, public keys, peers, and messages |
| `Services` | Login, public-key registration, and message storage |
| `Security` | JWT creation, validation, and logout revocation |
| `Data` | EF Core context, configurations, and migrations |
| `Entities` | `User`, `UserPublicKey`, `EncryptedMessage`, `RevokedToken` |
| `Dtos` | Request and response contracts |
| `Validation` | Public-key material checks |
| `Infrastructure` | SQLite paths, seeding, errors, and security headers |

The user id on a protected request comes from the JWT `sub` claim. A sender id in the body or in `X-Sender-Id` is ignored.

## Flutter

| Folder | Responsibility |
| --- | --- |
| `ui/` | Screens and the shared theme |
| `features/session/` | Sign-in, identity registration, and peer trust |
| `features/chat/` | History, send, retry, and polling |
| `core/crypto/` | The envelope protocol |
| `core/network/` | Dio client |
| `core/storage/` | Secure storage and account keys |
| `core/config/` | Base URL and the debug-only development certificate |

Screens do not encrypt and do not call the API. Controllers do. Riverpod holds the session and the open conversation.

## Authentication

```mermaid
sequenceDiagram
  participant App
  participant API
  participant DB
  App->>API: POST /auth/login
  API->>DB: Load user and PBKDF2 hash
  API-->>App: JWT with sub, jti, and exp
  App->>App: Store the token in secure storage
  App->>API: Later request with Authorization Bearer
  API->>API: Check HMAC-SHA256, issuer, audience, and exp
  API->>DB: Reject the jti if it was revoked
```

Logout stores the presented `jti`. A second token for the same user stays valid until it expires or is logged out. The client deletes only the session keys. Identity keys remain on the device.

## Identity key

```mermaid
sequenceDiagram
  participant App
  participant Store as "Secure storage"
  participant API
  App->>Store: Read the identity for this user id
  App->>API: GET the local user's public key
  alt No local key and the server has none
    App->>App: Generate an X25519 key pair
    App->>Store: Save the private scalar and the public key
    App->>API: POST /users/public-key
  else Local public key matches the registered key
    App->>App: Continue with the stored identity
  else Local key is missing or does not match
    App->>App: Block the session and do not register a replacement
  end
```

`POST /users/public-key` inserts version 1. A second registration returns `409` and leaves the stored key unchanged.

## Fingerprint verification

```mermaid
sequenceDiagram
  participant User
  participant App
  participant API
  App->>API: GET the peer public key
  App->>App: SHA-256 of the sorted user ids and public keys
  alt Peer is not verified yet
    User->>App: Confirm fingerprint matches
    App->>App: Save the trusted public key
  else Verified and the server key is unchanged
    User->>App: Tap the chat header
    App->>User: Show the fingerprint and Done
    Note over App: Done closes the screen and does not rewrite trust
  else Server key differs from the trusted key
    App->>User: Key change blocked
    Note over App: The new key is not labeled verified
  end
```

Both devices hash the same sorted encoding, so the grouped hex matches. Each device stores only its own confirmation. The server does not record verification, and one person's confirmation does not enable sending on the other device. Sending from a device stays disabled until the person using it confirms. History encrypted to the previous trusted key can still be opened after a key change. One earlier key is kept after an explicit confirmation on that device.

## Encrypted delivery

```mermaid
sequenceDiagram
  participant Sender
  participant API
  participant Recipient
  Sender->>Sender: X25519, HKDF-SHA256, AES-256-GCM
  Sender->>API: POST /messages ciphertext and public metadata
  API->>API: Store the bytes. The sender is the JWT subject
  Recipient->>API: GET messages with the sender
  Recipient->>Recipient: Rebuild associated data and decrypt
```

The AES key depends on the direction, both user ids, and both public keys. The recipient rebuilds the associated data from the conversation it already trusts and compares that string with the stored value before decryption. The server never derives the message key.

## Retry

```mermaid
sequenceDiagram
  participant App
  participant API
  App->>App: Seal the message once
  App->>API: POST /messages
  API-->>App: Network or server error
  App->>App: Keep the same ciphertext, nonce, and clientMessageId
  App->>API: POST the original body again
  API-->>App: The original row when the payload matches
```

A different payload with the same sender and `clientMessageId` returns `409`. A new client message id is a new row, even if the ciphertext bytes are repeated.

## Database

```mermaid
erDiagram
  User ||--o{ UserPublicKey : registers
  User ||--o{ EncryptedMessage : sends
  User ||--o{ EncryptedMessage : receives
  User ||--o{ RevokedToken : revokes
  User {
    guid Id
    string Username
    string DisplayName
    string PasswordHash
    datetime CreatedAt
  }
  UserPublicKey {
    guid Id
    guid UserId
    int Version
    string Algorithm
    string PublicKey
    datetime CreatedAt
  }
  EncryptedMessage {
    guid Id
    guid SenderId
    guid RecipientId
    string Ciphertext
    string Nonce
    string AssociatedData
    string ClientMessageId
    datetime CreatedAt
  }
  RevokedToken {
    string Jti
    guid UserId
    datetime ExpiresAt
    datetime RevokedAt
  }
```

`UserPublicKeys` has a unique index on `(UserId, Version)`. `EncryptedMessages` has a unique index on `(SenderId, ClientMessageId)`. Message deletes are restricted so a user row is not removed out from under a conversation. Revoked tokens cascade with the user. There is no plaintext message column and no private-key column.
