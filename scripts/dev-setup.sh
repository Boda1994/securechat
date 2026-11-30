#!/usr/bin/env bash
# Stores the JWT signing key and demo passwords in the .NET user-secrets
# file outside this repository, then applies SQLite migrations.
# It does not print those secrets and it does not trust a TLS certificate.

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
project="backend/Cyberani.SecureChat.Api"
run_tests=0
start_api=0

for arg in "$@"; do
  case "$arg" in
    --test) run_tests=1 ;;
    --start) start_api=1 ;;
    *)
      echo "Usage: scripts/dev-setup.sh [--test] [--start]" >&2
      exit 1
      ;;
  esac
done

if ! command -v dotnet >/dev/null 2>&1; then
  echo "The .NET SDK is required." >&2
  exit 1
fi

if ! command -v openssl >/dev/null 2>&1; then
  echo "openssl is required to generate the JWT signing key." >&2
  exit 1
fi

key_value=$(dotnet user-secrets list --project "$project" 2>/dev/null | sed -n 's/^Jwt:SigningKey *= *//p' || true)
key_length=${#key_value}
unset key_value
if [ -z "$key_length" ] || [ "$key_length" -lt 32 ]; then
  signing_key=$(openssl rand -base64 48 | tr -d '\n')
  dotnet user-secrets set "Jwt:SigningKey" "$signing_key" --project "$project" >/dev/null
  unset signing_key
  echo "Stored a new Jwt:SigningKey in user secrets."
else
  echo "Jwt:SigningKey is already present in user secrets."
fi

read_secret() {
  local label=$1
  local value=""
  while [ -z "$value" ]; do
    printf '%s (12-128 characters, input hidden): ' "$label" >&2
    read -r -s value
    printf '\n' >&2
    if [ "${#value}" -lt 12 ] || [ "${#value}" -gt 128 ]; then
      echo "Use 12 to 128 characters." >&2
      value=""
    fi
  done
  printf '%s' "$value"
}

alice=${ALICE_PASSWORD-}
bob=${BOB_PASSWORD-}
if [ -z "$alice" ]; then
  alice=$(read_secret "Alice password")
fi
if [ -z "$bob" ]; then
  bob=$(read_secret "Bob password")
fi

blocked=0
case "$(printf '%s' "$alice" | tr '[:upper:]' '[:lower:]')" in
  password|password123|changeme|letmein|welcome|alice|bob) blocked=1 ;;
esac
case "$(printf '%s' "$bob" | tr '[:upper:]' '[:lower:]')" in
  password|password123|changeme|letmein|welcome|alice|bob) blocked=1 ;;
esac

if [ "$blocked" -eq 1 ] || [ "$alice" = "$bob" ] || [ "${#alice}" -lt 12 ] || [ "${#bob}" -lt 12 ] || [ "${#alice}" -gt 128 ] || [ "${#bob}" -gt 128 ]; then
  unset alice bob
  echo "Alice and Bob need different 12-128 character passwords, and not a common value such as password or changeme." >&2
  exit 1
fi

dotnet user-secrets set "DemoUsers:AlicePassword" "$alice" --project "$project" >/dev/null
dotnet user-secrets set "DemoUsers:BobPassword" "$bob" --project "$project" >/dev/null
dotnet user-secrets set "DemoUsers:Seed" "true" --project "$project" >/dev/null
unset alice bob
echo "Stored demo user settings in user secrets. Existing account hashes are not replaced."

export DOTNET_CLI_HOME="${DOTNET_CLI_HOME:-$root/.dotnet-home}"
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
export DOTNET_NOLOGO=1
dotnet tool restore >/dev/null
dotnet tool run dotnet-ef database update --project "$project" --startup-project "$project"
echo "Migrations applied to backend/Cyberani.SecureChat.Api/appdata/securechat.db."

if [ "$run_tests" -eq 1 ]; then
  dotnet test Cyberani.SecureChat.slnx
fi

if [ "$start_api" -eq 1 ]; then
  exec dotnet run --project "$project"
fi

cat <<'EOF'

Start the API:
  dotnet run --project backend/Cyberani.SecureChat.Api

Run the tests:
  dotnet test Cyberani.SecureChat.slnx

HTTPS for the iOS Simulator and the Android Emulator:
  docs/local-https.md

The development certificate was not trusted, and no emulator settings were changed.
To replace the demo passwords later, stop the API, delete
backend/Cyberani.SecureChat.Api/appdata/securechat.db, and run this script again.
EOF
