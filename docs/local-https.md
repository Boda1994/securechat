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

Dart's `HttpClient`, which Dio uses, does not read an Android Network Security Config. Installing the certificate as a user CA, or adding a debug network security config, does not make this app trust it. Do not turn on cleartext traffic, and do not accept every certificate in a callback.

Export the public certificate as above, then pass that file only to a debug run:

```bash
cd mobile
flutter run --dart-define=SECURECHAT_DEV_CERT="$PWD/../dev-certs/aspnet-localhost.crt"
```

The debug client builds a `SecurityContext` with the normal system roots and adds this one PEM file. If the path is set and the file is missing, startup fails instead of connecting anyway. Release and profile builds ignore `SECURECHAT_DEV_CERT`.

The iOS Simulator can read a path on the Mac, so the same flag works there:

```bash
flutter run -d <ios-simulator-id> \
  --dart-define=SECURECHAT_DEV_CERT="$PWD/../dev-certs/aspnet-localhost.crt"
```

Trusting the development certificate in the Mac login keychain is enough for Safari and `curl`. A Flutter debug build on the iOS Simulator still rejected that certificate with `CERTIFICATE_VERIFY_FAILED` until this public PEM was supplied. The flag does not change the Mac trust store.

On Android, the path has to exist inside the emulator, because the app process cannot read a Mac path. `adb push` the public certificate to `/data/local/tmp/aspnet-localhost.crt`, make that file readable, and pass that device path:

```bash
adb push dev-certs/aspnet-localhost.crt /data/local/tmp/aspnet-localhost.crt
adb shell chmod 644 /data/local/tmp/aspnet-localhost.crt
cd mobile
flutter run -d emulator-5554 \
  --dart-define=SECURECHAT_DEV_CERT=/data/local/tmp/aspnet-localhost.crt
```

`/data/local/tmp` is cleared on some emulator restarts. Push the certificate again after a reboot. This does not install the certificate into the emulator trust store.

`adb reverse` must be run again after the emulator restarts. It does not change trust stores. Do not point the app at `https://10.0.2.2:7077`.

## What this project will not do

- `HttpClientHandler.ServerCertificateCustomValidationCallback` that returns true
- A global `android:usesCleartextTraffic="true"`
- `dotnet dev-certs https --trust` run automatically
- `adb` commands that install a certificate into an emulator without you running them
