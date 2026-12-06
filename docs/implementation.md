# PureNATCheck implementation checklist

Each independent deliverable uses an English Conventional Commit. Development checks cover formatting, analysis, compilation and existing regressions. Cross-network, server and five-platform acceptance starts after integration is complete.

| Workstream | Owner | Dependency | Completion |
| --- | --- | --- | --- |
| Routing, application shell and shared reports | Integration | Existing Flutter baseline | Mobile and desktop shell, legacy links, persistent configuration and report access |
| STUN transports and protocol workstation | Protocol | Shared Dart models | Binding, transport results, packet inspection and request tools |
| NAT and local network diagnostics | Network | STUN and controlled topology | Mapping, filtering, lifetime, hairpin, port behavior, network and gateway tools |
| TURN diagnostics | TURN | Public coturn | Credential and allocation lifecycle, independent control transport and relay data results |
| Pairing and ICE | Peer | Signaling contract | Manual or service-backed pairing, candidate and selected path evidence, data-channel measurements |
| Signaling, controlled probes and deployments | Service | Public infrastructure | Self-hostable service, coturn deployment and independently verifiable capabilities |
| Integration and specialized acceptance | Integration | All development above | Five-platform install and device checks, four-endpoint behavior discovery, real direct and relayed traffic |

## Specialized acceptance evidence

- Controlled NAT fixtures cover mapping, filtering, alternate-source behavior, lifetime, hairpin and endpoint reachability.
- External clients independently verify STUN transports, RFC 5780 actual response sources, TURN relay traffic and signaling/controlled probe events.
- Real client pairs cover LAN, separate networks, relay-only, mobile network switching and interrupted sessions.
- Android, iOS, Windows, macOS and Linux each record install artifact, network permissions, routing, diagnostic output and export results. Native support gaps are explicit.
- Every reproducible failure is fixed, retested on the affected path and committed separately.
