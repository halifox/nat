#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
turnserver=${NAT_TEST_TURNSERVER:-turnserver}
openssl=${NAT_TEST_OPENSSL:-openssl}
port=${NAT_TEST_TURN_PORT:-34780}
secure_port=${NAT_TEST_TURNS_PORT:-53490}
fixture=$(mktemp -d "${TMPDIR:-/tmp}/nat-coturn.XXXXXX")
server_pid=

stop_server() {
  if [[ -n "$server_pid" ]]; then
    kill "$server_pid" 2>/dev/null || true
    wait "$server_pid" 2>/dev/null || true
    server_pid=
  fi
}

cleanup() {
  stop_server
  rm -rf -- "$fixture"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cat >"$fixture/server.ext" <<CERT
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost
CERT

if ! (
  "$openssl" req -x509 -newkey rsa:2048 -nodes -days 1 \
    -subj '/CN=NAT Toolbox local test CA' \
    -addext 'basicConstraints=critical,CA:TRUE' \
    -keyout "$fixture/ca.key" -out "$fixture/ca.pem" &&
  "$openssl" req -new -newkey rsa:2048 -nodes -subj /CN=localhost \
    -keyout "$fixture/server.key" -out "$fixture/server.csr" &&
  "$openssl" x509 -req -days 1 -in "$fixture/server.csr" \
    -CA "$fixture/ca.pem" -CAkey "$fixture/ca.key" -CAcreateserial \
    -extfile "$fixture/server.ext" -out "$fixture/server.pem"
) >"$fixture/openssl.log" 2>&1; then
  cat "$fixture/openssl.log" >&2
  exit 1
fi

for family in ipv4 ipv6; do
  address=127.0.0.1
  if [[ "$family" == ipv6 ]]; then address=::1; fi
  cat >"$fixture/turnserver.conf" <<CONFIG
listening-ip=$address
relay-ip=$address
listening-port=$port
tls-listening-port=$secure_port
min-port=49200
max-port=49300
realm=nat-toolbox-loopback
lt-cred-mech
user=fixture:loopback-test-only
cert=$fixture/server.pem
pkey=$fixture/server.key
pidfile=$fixture/turnserver.pid
log-file=stdout
simple-log
no-cli
no-rfc5780
allow-loopback-peers
relay-threads=1
CONFIG

  "$turnserver" --dtls -c "$fixture/turnserver.conf" >"$fixture/server.log" 2>&1 &
  server_pid=$!
  sleep 1
  if ! kill -0 "$server_pid" 2>/dev/null; then
    cat "$fixture/server.log" >&2
    exit 1
  fi
  if ! NAT_TEST_COTURN=1 NAT_TEST_TURN_HOST=localhost \
    NAT_TEST_TURN_PORT="$port" NAT_TEST_TURNS_PORT="$secure_port" \
    NAT_TEST_TURN_USER=fixture NAT_TEST_TURN_PASSWORD=loopback-test-only \
    NAT_TEST_TURN_FAMILY="$family" NAT_DTLS_CA_FILE="$fixture/ca.pem" \
    dart test integration_test/turn_coturn_test.dart --reporter expanded; then
    cat "$fixture/server.log" >&2
    exit 1
  fi
  stop_server
done
