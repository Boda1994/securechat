# Local HTTPS for the simulators

The API's Development profile listens on `https://localhost:7077` and redirects `http://localhost:5205` to HTTPS. Certificate validation stays enabled. The app does not include a certificate-bypass callback, and it does not allow cleartext traffic.

The ASP.NET Core development certificate is issued for `localhost`. A client must trust that certificate and must connect to a hostname that matches it.

Nothing in this repository changes the macOS trust store or an emulator trust store. The commands below are manual. Run the trust and emulator steps only if you want those stores changed.

## iOS Simulator

The simulator uses the Mac's network and the Mac's trust store. Its `localhost` is the Mac, so the base URL is:

```text
https://localhost:7077
```

Check that a development certificate exists, without trusting it:

```bash
dotnet dev-certs https --check --trust
```

`--check --trust` reports whether the certificate is already trusted. It does not install trust by itself. If the check says the certificate is not trusted, this command changes the macOS login keychain and may prompt for your password:

```bash
dotnet dev-certs https --trust
```

Do not disable App Transport Security, and do not accept any server certificate in the Flutter HTTP client. After the Mac trusts the development certificate, the simulator can validate `localhost`.

## Android Emulator

From the emulator, `10.0.2.2` is the host machine. `localhost` inside the emulator is the emulator itself.

`https://10.0.2.2:7077` fails hostname validation because the development certificate says `localhost`, not `10.0.2.2`. Do not bypass that failure, and do not set `usesCleartextTraffic`.

Use `adb reverse` so the emulator can call `localhost` and the hostname matches the certificate:

```bash
adb reverse tcp:7077 tcp:7077
```

The Flutter debug build can then use the same base URL as iOS:

```text
https://localhost:7077
```

Run `adb reverse` again after the emulator restarts. This command does not change trust stores.

Android still needs to trust the certificate. Export only the public certificate into the gitignored `dev-certs/` directory:

```bash
mkdir -p dev-certs
dotnet dev-certs https --export-path dev-certs/aspnet-localhost.pfx -p 'export-only'
openssl pkcs12 -in dev-certs/aspnet-localhost.pfx -nokeys -clcerts -passin pass:export-only -out dev-certs/aspnet-localhost.crt
rm -f dev-certs/aspnet-localhost.pfx
```

`dev-certs/aspnet-localhost.pfx` contains the private key. Delete it after producing the `.crt`, and do not commit either file. `dev-certs/`, `*.pfx`, `*.pem`, and `*.key` are gitignored.

Install `dev-certs/aspnet-localhost.crt` from the emulator's Settings, under Security, as a CA certificate. That changes the emulator's user credential store. Android 7 and later do not use user CAs for an app unless that app's debug network security config says so. The Flutter project is not in this phase. When it is added, the debug configuration may trust user-installed CAs. Release builds must not include that debug configuration, and they must not enable cleartext traffic.

## What this project will not do

- `HttpClientHandler.ServerCertificateCustomValidationCallback` that returns true
- A global `android:usesCleartextTraffic="true"`
- `dotnet dev-certs https --trust` run automatically
- `adb` commands that install a certificate into an emulator without you running them
