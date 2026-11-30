# Mobile API contract

Base URL for the default Development profile: `https://localhost:7077`.

Send JSON as `Content-Type: application/json` with camelCase property names. The server ignores unknown JSON fields. Successful bodies use `application/json`. Errors use `application/problem+json`. Dates are ISO-8601 UTC offsets, such as `2026-11-30T17:05:00+00:00`. User and message ids are lowercase UUID strings.

Protected routes require:

```http
Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmaWN0aW9uYWwifQ.not-a-real-signature
```

The example token is fictional and will not authenticate. The mobile app stores the `accessToken` from login and sends it back. It does not need the server signing key.

The sender of a message and the owner of a registered public key are the JWT `sub` claim. `senderId` in a body, and `X-Sender-Id`, are ignored.

These fictional users appear in the examples. They are not seeded accounts, and the password is not a configured secret.

| User | `userId` | `username` |
| --- | --- | --- |
| Alice | `019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f` | `alice` |
| Bob | `019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60` | `bob` |

## Errors

Clients should branch on HTTP status and `code`. A `traceId` may also be present.

```json
{
  "type": "https://tools.ietf.org/html/rfc9110#section-15.5.2",
  "title": "Invalid username or password.",
  "status": 401,
  "code": "invalid_credentials"
}
```

Validation failures add an `errors` object. Messages name the field. They do not echo the submitted password, token, or key material.

```json
{
  "type": "https://tools.ietf.org/html/rfc9110#section-15.5.1",
  "title": "The request is invalid.",
  "status": 400,
  "code": "invalid_request",
  "errors": {
    "Password": [
      "The Password field is required."
    ]
  }
}
```

| Status | `code` | When |
| --- | --- | --- |
| 400 | `invalid_request` | Missing or malformed fields, bad base64, self-send, bad `limit` |
| 401 | `invalid_credentials` | Unknown user or wrong password. Same title for both |
| 401 | `unauthorized` | Missing, expired, malformed, wrong signature, wrong issuer, wrong audience, wrong algorithm, or revoked token |
| 404 | `user_not_found` | Unknown user id |
| 404 | `public_key_not_found` | User exists and has no public key |
| 404 | `recipient_not_found` | Message recipient does not exist |
| 409 | `public_key_already_registered` | Caller already has a public key. The stored key is unchanged |
| 409 | `message_conflict` | Same sender and `clientMessageId`, different payload |
| 429 | `rate_limited` | Login limit exceeded. `Retry-After: 60` |
| 500 | `internal_error` | Unexpected failure. The body does not include the exception |

Login allows 10 attempts per minute per connection address unless `LoginRateLimit:PermitLimit` changes it. The limit is in memory for this process.

## POST /auth/login

Anonymous. Rate limited.

```json
{
  "username": "alice",
  "password": "<alice-password>"
}
```

`username` is 1–32 characters, `[A-Za-z0-9._-]+`, compared case-insensitively, and stored lowercase. `password` is 1–128 characters. Demo passwords configured for seeding must be 12–128 characters.

`200`:

```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJmaWN0aW9uYWwifQ.not-a-real-signature",
  "tokenType": "Bearer",
  "expiresAt": "2026-11-30T18:05:00+00:00",
  "userId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f",
  "username": "alice",
  "displayName": "Alice"
}
```

The token lifetime defaults to 60 minutes. Validation allows one minute of clock skew. The signature algorithm is HMAC-SHA256. Issuer is `cyberani-securechat`. Audience is `cyberani-securechat-mobile`. `alg` of `none`, and any algorithm other than `HS256`, is rejected.

## POST /auth/logout

Requires a bearer token that is still valid. `204` with no body.

The server stores that token's id until one minute after its expiry, which covers the clock-skew window, and then rejects the token. Another token for the same user stays valid until it expires or is logged out. Logout with an already revoked or expired token returns `401`. There is no refresh token. The app must delete its copy from secure storage. The server cannot erase that copy.

## GET /users/peers

Requires a bearer token. Returns the other accounts the caller can message. The response has no passwords, password hashes, tokens, or keys.

```json
[
  {
    "userId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60",
    "username": "bob",
    "displayName": "Bob"
  }
]
```

Anonymous requests receive `401`. The caller is omitted. This is how the mobile app discovers the other demo participant without a hardcoded user id.

## POST /users/public-key

Requires a bearer token. The key is stored for `sub`. There is no user id in the request.

```json
{
  "algorithm": "X25519",
  "publicKey": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8="
}
```

`algorithm` is 1–64 characters, `[A-Za-z0-9][A-Za-z0-9._+-]*`. The server stores the string and does not run the algorithm. `publicKey` is 32–8192 characters. It must be one line of standard base64 that decodes to 16–4096 bytes, or a PEM block containing `BEGIN PUBLIC KEY` or `BEGIN RSA PUBLIC KEY`. Material containing `PRIVATE KEY` is rejected with `400` and is not stored or written to the error body.

`201`:

```json
{
  "userId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f",
  "username": "alice",
  "version": 1,
  "algorithm": "X25519",
  "publicKey": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=",
  "createdAt": "2026-11-30T17:05:00+00:00"
}
```

The first registration is version `1`. A later POST returns `409` and does not update or delete the row. Rotation is not implemented. A future operation must append version N+1 and keep the old public key so existing ciphertext stays tied to `senderKeyVersion` and `recipientKeyVersion`.

## GET /users/{id}/public-key

Requires a bearer token. `{id}` is the other user's id from login, not their username. Any authenticated user may read it. Public keys are not secret; the sender needs the recipient's key before the first message. Anonymous requests receive `401`.

`200` uses the same shape as registration. The current key is the highest stored version. Today that version is `1`. An unknown id is `404` `user_not_found`. A known user with no key is `404` `public_key_not_found`.

## POST /messages

Requires a bearer token. `senderId` is not a request field.

```json
{
  "recipientId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60",
  "envelopeVersion": 1,
  "algorithm": "envelope-v1",
  "ciphertext": "ZmljdGlvbmFsLWNpcGhlcnRleHQtbm90LWEtbWVzc2FnZQ==",
  "nonce": "AAAAAAAAAAAAAAAA",
  "associatedData": "conversation=alice-bob",
  "senderKeyVersion": 1,
  "recipientKeyVersion": 1,
  "clientMessageId": "alice-device-0001",
  "extensions": {
    "protocol": "fictional-v1"
  }
}
```

`ciphertext` in the example is the base64 encoding of the ASCII text `fictional-ciphertext-not-a-message`. A real client sends ciphertext, not encoded plaintext. The Flutter client uses `algorithm` `X25519-HKDF-SHA256-AES-256-GCM` and the envelope in [encryption.md](encryption.md). The server still treats those fields as opaque.

| Field | Required | Rules |
| --- | --- | --- |
| `recipientId` | Yes | UUID of another existing user. Self-send is `400`. Unknown user is `404` `recipient_not_found` |
| `envelopeVersion` | Yes | Integer 1–1000 |
| `algorithm` | Yes | Same character rules as the public-key algorithm. Opaque to the server |
| `ciphertext` | Yes | Standard base64, 1–65536 characters |
| `nonce` | No | Standard base64, up to 512 characters |
| `associatedData` | No | Text up to 4096 characters. Public metadata only |
| `senderKeyVersion` | No | Integer 1–100000. Not checked against a stored key |
| `recipientKeyVersion` | No | Integer 1–100000. Not checked against a stored key |
| `clientMessageId` | No | 1–64 characters, `[A-Za-z0-9._:-]+` |
| `extensions` | No | JSON object, at most 4096 characters and depth 8 |

The server assigns `createdAt`. A client-supplied timestamp is ignored. Request bodies are limited to 256 KB.

`201` when the row is new. `200` when the same sender repeats the same `clientMessageId` and the same payload. `409` `message_conflict` when that id is reused with a different payload. Two senders may use the same `clientMessageId`.

```json
{
  "id": "019a5c40-1111-7abc-8def-0123456789ab",
  "senderId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f",
  "recipientId": "019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60",
  "envelopeVersion": 1,
  "algorithm": "envelope-v1",
  "ciphertext": "ZmljdGlvbmFsLWNpcGhlcnRleHQtbm90LWEtbWVzc2FnZQ==",
  "nonce": "AAAAAAAAAAAAAAAA",
  "associatedData": "conversation=alice-bob",
  "senderKeyVersion": 1,
  "recipientKeyVersion": 1,
  "clientMessageId": "alice-device-0001",
  "extensions": {
    "protocol": "fictional-v1"
  },
  "createdAt": "2026-11-30T17:06:00+00:00"
}
```

The server does not decrypt `ciphertext` and does not check that `algorithm` names an implementation it knows. New protocol fields should use a new `envelopeVersion` or `extensions`. Clients must ignore response fields they do not understand.

Do not put message plaintext, private keys, or shared secrets in `ciphertext`, `nonce`, `associatedData`, or `extensions`. The server rejects private-key markers in associated data and extensions. It cannot prove that the other bytes are ciphertext.

## GET /messages

Requires a bearer token. Returns a JSON array of messages where the caller is the sender or the recipient. A user who is not a participant does not receive those messages.

`GET /messages?with=019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e60&limit=50`

| Query | Default | Rules |
| --- | --- | --- |
| `with` | all of the caller's messages | The other user's UUID. Unknown user is `404` `user_not_found`. The caller is `400` |
| `limit` | `50` | Integer 1–100 |

The response is the newest `limit` matching messages, ordered oldest first. Messages with the same `createdAt` are ordered by `id`. There is no cursor for older pages. A conversation longer than 100 messages cannot be paged yet.

Each item has the same fields as the `POST /messages` response. An empty conversation is `200` and `[]`.

## Fields to finalize with the Flutter client

The server will keep storing these values opaquely. The mobile protocol needs to choose them before the client is implemented:

- Public-key `algorithm` and the exact key encoding. The example uses the name `X25519` and 32 raw bytes in standard base64. PEM public keys are also accepted. The server does not check that the bytes match the algorithm.
- Message `algorithm`, `envelopeVersion`, and whether `nonce` is required. The example nonce is 12 zero bytes, which is not a real nonce.
- What `associatedData` covers, and the canonical bytes both clients will authenticate.
- How `senderKeyVersion` and `recipientKeyVersion` map to registered public keys. The server does not reject a version that was never registered.
- The `extensions` object. It is returned unchanged and is not interpreted.
- `clientMessageId` generation. The suggested shape is a per-device id so a retried send does not create a second row.

Until that protocol exists, the backend will not encrypt, decrypt, or replace a stored public key.
