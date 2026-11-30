# Mobile application

The Flutter client for iOS and Android is not part of Phase 1.

The backend in `backend/` authenticates Alice and Bob and stores ciphertext plus public keys. The mobile app will own key generation, encryption, and decryption. It must not send private keys, shared secrets, or plaintext messages to the API.
