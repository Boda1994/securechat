#!/usr/bin/env bash
# Starts an isolated SecureChat API for Android testing.
# It uses its own database, port, JWT settings, and lab accounts.
# It does not read or change the iOS database on port 7077.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
lab="$root/android-lab"
env_file="$lab/lab.env"
db="$lab/data/securechat.db"
port=7088

mkdir -p "$lab/data"

if [[ ! -f "$env_file" ]]; then
  signing_key="$(openssl rand -base64 48 | tr -d '\n')"
  password_a="$(openssl rand -base64 24 | tr -d '\n')"
  password_b="$(openssl rand -base64 24 | tr -d '\n')"
  umask 077
  cat >"$env_file" <<EOF
LAB_PORT=$port
LAB_USER_A='lab-a'
LAB_USER_A_NAME='Lab A'
LAB_USER_A_PASSWORD='$password_a'
LAB_USER_B='lab-b'
LAB_USER_B_NAME='Lab B'
LAB_USER_B_PASSWORD='$password_b'
JWT_ISSUER='cyberani-securechat-android-lab'
JWT_AUDIENCE='cyberani-securechat-android-lab'
JWT_SIGNING_KEY='$signing_key'
EOF
  echo "Created $env_file. Open that file for the lab usernames and passwords. It is gitignored."
fi

# shellcheck disable=SC1090
set -a
source "$env_file"
set +a

if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "Port $port is already in use. Leave it running, or stop that process before starting another lab API." >&2
  exit 1
fi

export ASPNETCORE_ENVIRONMENT=Development
export ASPNETCORE_URLS="https://localhost:${LAB_PORT}"
export ConnectionStrings__Default="Data Source=$db"
export Jwt__Issuer="$JWT_ISSUER"
export Jwt__Audience="$JWT_AUDIENCE"
export Jwt__SigningKey="$JWT_SIGNING_KEY"
export Jwt__ExpirationMinutes=60
export DemoUsers__Seed=true
export DemoUsers__Users__0__Username="$LAB_USER_A"
export DemoUsers__Users__0__DisplayName="$LAB_USER_A_NAME"
export DemoUsers__Users__0__Password="$LAB_USER_A_PASSWORD"
export DemoUsers__Users__1__Username="$LAB_USER_B"
export DemoUsers__Users__1__DisplayName="$LAB_USER_B_NAME"
export DemoUsers__Users__1__Password="$LAB_USER_B_PASSWORD"

echo "Android lab API: https://localhost:${LAB_PORT}"
echo "Database: $db"
echo "Accounts: ${LAB_USER_A} and ${LAB_USER_B}. Passwords stay in $env_file."

cd "$root/backend/Cyberani.SecureChat.Api"
exec dotnet run --no-launch-profile
