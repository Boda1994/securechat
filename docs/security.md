# Security boundaries

## What the server stores

- Username, display name, and a PBKDF2 password hash from ASP.NET Core `PasswordHasher`
- Public key material, a client algorithm name, a version, and the registration time
- Opaque message ciphertext plus public envelope metadata: version, algorithm name, optional nonce, optional associated data, key versions, client message id, and a JSON extensions object
- Revoked JWT ids (`jti`) and their expiry, so logout can reject that token

## What the server must not store or receive

- Plaintext messages
- Private encryption keys
- Shared encryption secrets
- Message decryption keys

The API does not implement encryption or decryption. A request that looks like a PEM private key is rejected at the public-key endpoint, and private-key markers are rejected in associated data and extensions. That check is a safeguard against an accidental upload. It is not a cryptographic proof.

The Flutter client encrypts on the device and sends ciphertext only. The protocol is static X25519, HKDF-SHA256, and AES-256-GCM, documented in [encryption.md](encryption.md). It has no forward secrecy and no key recovery. The server cannot stop a non-compliant client from uploading arbitrary bytes inside the ciphertext field.

## Authentication

Passwords are verified with `PasswordHasher`. An unknown username still runs a hash verification so the failure path is not an obvious early return. Both failures return `401` with `code` `invalid_credentials` and the same title.

JWTs are signed with HMAC-SHA256. The issuer, audience, lifetime, and signature are validated. Clock skew is one minute. `IdentityModelEventSource.ShowPII` is left off, and the JWT bearer logger is set to `None` so validation failures are not written with the token in the message. Application logs record success or failure and the user id. They do not record passwords, tokens, signing keys, or ciphertext.

The signing key is read from `Jwt:SigningKey` (user secrets or `Jwt__SigningKey`). It is not in `appsettings.json`.

Login attempts are limited per connection address with a fixed one-minute window. The limiter is in memory and per process.

## Logout

`POST /auth/logout` requires the current bearer token. The server saves that token's `jti`. Access checks reject the id while the row exists. JWT lifetime validation still allows one minute of clock skew, so the row is kept until one minute after the token's expiry. A revoked token does not become valid again during that window. The next request with the same token receives `401`.

Limitations:

- Only the presented token is revoked. A second login for the same user stays valid until that token expires or is itself logged out.
- Calling logout again with the revoked token returns `401`, because the endpoint requires a token that still authenticates.
- Revocation state is the SQLite `RevokedTokens` table. Another process sees it only when it uses that same database. Rows are removed after the token expiry plus the one-minute clock skew.
- A database restored from a backup taken before logout can accept the token again until its original expiry.
- There is no refresh token. After expiry or logout, the client logs in again.
- The client must delete its copy from secure storage. The server can reject a token; it cannot reach into the device and erase it.

## Public key changes

`POST /users/public-key` inserts version 1. If a row already exists, the endpoint returns `409 Conflict` and does not update or delete that row. Silent replacement would break messages encrypted to the previous key and could hide a key substitution.

Key rotation is not implemented. A later explicit operation should:

- insert version N+1
- leave every previous public key in place
- keep using the `senderKeyVersion` and `recipientKeyVersion` stored on each message
- require a deliberate client action so the other participant can see that the version changed

`GET /users/{id}/public-key` returns the highest version. Any authenticated user can read it, because the other participant needs the public key before sending. Anonymous callers cannot.

An `X25519` registration must decode to exactly 32 bytes and must not be all zeroes. Other algorithm labels still follow the general size and private-key-marker checks. The Flutter client only registers `X25519` and refuses to encrypt to a public key of the wrong length or to an all-zero shared secret.

## Transport and responses

The Android manifest sets `android:allowBackup="false"` and `android:usesCleartextTraffic="false"`. The only declared permission is `INTERNET`. iOS has no App Transport Security exception. Debug builds can add the public development certificate through `SECURECHAT_DEV_CERT`. Release and profile builds ignore that value because `debugSecurityContext()` returns null unless `kDebugMode` is true.

HTTPS redirection is enabled outside the automated test host. HSTS is enabled outside Development and Testing. The Kestrel server header is removed. Responses include `Cache-Control: no-store`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, and `X-Frame-Options: DENY`. Request bodies are limited to 256 KB.

Error responses use problem JSON and do not include stack traces or the submitted secret. JSON parser failures are replaced with a generic message so a truncated body is not echoed back.

EF Core sensitive-data logging is off, so SQL logs do not include parameter values such as ciphertext or password hashes.
