# STUN lookup and protocol tools

The Binding tool uses Dart sockets for UDP, TCP, and TLS. DTLS uses
`VerifiedDtlsSocket` with OpenSSL. The transport matrix records the actual
response source and elapsed time for each transport independently. Select a
source IP when the test needs a specific interface address. A wildcard in
the report records the socket binding.

The server-capabilities page first reads `RESPONSE-ORIGIN` and
`OTHER-ADDRESS`, then sends a fresh request asking the server to respond
from its alternate address and port. The probe verifies the transaction and
actual source. An unavailable alternate response has an inconclusive result.

The SRV tool sends one DNS message to a user-selected DNS-over-HTTPS endpoint
using `application/dns-message`. Choose the transport to select the service
label, then select an answer to use that target. The regular Binding test uses
the entered URI or host with the OS address resolver. It begins without
contacting a preset DoH provider.

## Authentication and capture

The Binding request tool supports pre-provisioned short-term credentials with
either HMAC-SHA1 or HMAC-SHA256. Supply the algorithm required by the endpoint.
The client validates the same integrity attribute on a successful response.
This tool accepts the printable ASCII subset of OpaqueString credentials.
Credentials and raw authenticated packets are excluded from the capture and
the generated-packet preview.

The Binding lookup can capture the application STUN packets it sends or
receives when recording is enabled. PCAP records contain exact STUN payloads
and endpoint metadata available from the socket. TLS/DTLS entries contain
application data after transport decryption. Wildcard local bindings leave
the corresponding address tag empty. The capture can contain public and
private addresses. On Android choose where to save the file in the system
document picker. On other platforms the tool displays the path inside the
application documents directory.

## DTLS runtime

- **macOS** supports a matching OpenSSL 3 installation, including the usual
  Homebrew Apple Silicon and Intel paths. A signed distribution can instead
  provide explicitly configured, signed libraries.
- **Linux** can use the distribution's OpenSSL 3 runtime and configured CA
  files.
- **Windows** needs compatible OpenSSL 3 DLLs for the application
  architecture and an OpenSSL-readable CA store.
- **Android** derives trust anchors from the system Android CA store, excluding
  user-added authorities. Build with `NAT_DTLS_ANDROID_JNI_LIBS` set to the
  directory containing a matching `libssl.so` and `libcrypto.so` in each target
  ABI folder. Use libraries built for Android with compatible ELF dependency
  names and page alignment. Confirm them in the APK under `lib/<abi>/`. The
  default build omits these native libraries.
- **iOS** requires a signed OpenSSL 3 runtime and CA provisioning in the app
  bundle. Builds without a resolvable native library report that DTLS is
  unavailable.

For a desktop installation, `OPENSSL_LIBSSL_PATH` and
`OPENSSL_LIBCRYPTO_PATH` can select a matching library pair. The build-time
defines `NAT_DTLS_LIB_SSL` and `NAT_DTLS_LIB_CRYPTO` allow a distributor to
select paths or names resolvable in the packaged process. A custom PEM CA
bundle can be supplied by `NAT_DTLS_CA_FILE` as an environment variable or
build-time define. Its certificates are added to the OpenSSL default trust
paths. A bundled CA file must be made available as a real readable file to
the app process.

DTLS always verifies the peer certificate chain and the requested DNS name.
The adapter sends the requested DNS name as SNI. A numeric endpoint can be
used as the transport destination when a DNS certificate identity is provided
separately by the calling tool. A library load error, untrusted chain,
hostname mismatch or timeout fails the DTLS check. UDP, TCP and TLS remain
separate tests.

For deployment validation after integration, use a DTLS STUN or TURN endpoint
with a trusted certificate. Test the matching name, a mismatched name for
the same IP, an untrusted certificate, and an unreachable UDP port in
separate runs. Confirm that only the trusted matching name returns a valid
response, then repeat from each target platform's packaged app.

### Local coturn interoperability

Run `bash integration_test/run_coturn_loopback.sh` with coturn 4.19.2 and
OpenSSL available. The runner creates a temporary localhost certificate and
runs the IPv4 and IPv6 suites against separate loopback listeners. Set
`NAT_TEST_TURNSERVER` or `NAT_TEST_OPENSSL` to use a particular executable.
This verifies the Dart transport against coturn. Native app packaging and the
availability of platform OpenSSL libraries are separate checks.
