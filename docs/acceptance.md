# PureNATCheck acceptance record

Date: 2026-12-06. Development commits and the Flutter integration gate preceded specialized testing. The acceptance environment was an ARM64 macOS workstation. No production service was deployed.

## Passing checks

| Area | Evidence |
| --- | --- |
| Flutter analysis | `flutter analyze --no-pub` completed without findings. |
| Flutter tests | 38 passed with `NAT_TEST_OPENSSL` set to the local OpenSSL executable. The run includes legacy regressions, route and invitation tests, STUN protocol fixtures, NAT and gateway fixtures, and paired connectivity tests. |
| STUN | Local UDP, fragmented TCP, TLS and DTLS fixtures passed. The suite covers matching and mismatched certificate names, untrusted authorities, SHA-1 and SHA-256 integrity, an RFC 5769 IPv6 vector and exported PCAP payloads. |
| NAT and gateway behavior | Local RFC 5780 filtering fixtures cover independent, address-dependent, endpoint-dependent and insufficient-evidence cases. PCP, NAT-PMP and UPnP IGD fixtures verify lease acquisition and withdrawal, including preserving a lease whose ownership changed. |
| Peer paths | 12 local tests cover independent IPv4 and IPv6 TCP and UDP, invite validation, expiry and cancellation, controlled echo and signaling. Native WebRTC ICE interoperability requires a running platform app. |
| Go services | Three integration tests passed three repetitions with the race detector. Real local HTTP, UDP and TCP exercise authenticated pairing, temporary TURN credentials and ticketed probes. The service cross-compiled to Linux amd64 and arm64. |
| coturn | A temporary coturn 4.19.2 instance passed seven opt-in tests over each of IPv4 and IPv6. Six valid combinations cover UDP, TCP, TLS and DTLS control with UDP relay, plus TCP and TLS control with RFC 6062 TCP relay. Each valid case checks refresh, data in both directions and release. The invalid DTLS plus TCP-relay case was rejected. |
| Android | `flutter build apk --release --no-pub --target-platform android-arm64` generated an APK using the project's test signing configuration. `apksigner verify` passed. APK inspection found ARM64 OpenSSL 3.5.10 `libcrypto.so` and `libssl.so`, and the native WebRTC library. The OpenSSL source archive checksum was verified before cross-compilation with Android NDK 28.2.13676358. |

The Android artifact is `build/app/outputs/flutter-apk/app-release.apk`. SHA-256 on the acceptance build was `050ba8b617903b1d3a2f0c6aecdad46f5d75cb5aee2db322dfe58803317a8007`. To reproduce a DTLS-enabled build, stage an OpenSSL library pair for the target ABI and set `NAT_DTLS_ANDROID_JNI_LIBS` as described in the [DTLS runtime notes](../lib/protocol/README.md).

## Pending platform and external acceptance

- Android had no connected device or installed emulator. Package verification establishes the presence of native libraries. Device permission behavior, ICE and Android DTLS handshake still require a real run.
- Xcode and an iOS simulator were unavailable. iOS runtime provisioning for signed OpenSSL libraries and CA trust remains to be verified. macOS Flutter GUI packaging likewise needs Xcode.
- Windows and Linux native Flutter builds and device tests need appropriate runners. The Go service cross-build is independent of Flutter desktop packaging.
- The public STUN smoke check against the project's Google and Hot-Chilli entries observed no successful Binding response from this workstation. Those outcomes remain undetermined. The test did not establish UDP blocking or validate a public four-endpoint RFC 5780 deployment.
- External deployment still needs two address/port pairs per supported address family, public certificates, and two independent client networks. Use the [deployment checklist](../deploy/README.md) for actual response-source verification, remote ICE/relay success and real gateway behavior.
- The desktop coturn fixture and local gateway tests do not replace signed five-platform releases or cross-network/real-device acceptance.

## Implementation choices

History uses versioned JSON with legacy import and persisted records. SQLite was not introduced. The standalone STUN tool supports short-term credentials. The TURN tool handles long-term authentication. The run view is integrated into the relevant tool, and ICE evidence is grouped in the live session page.
