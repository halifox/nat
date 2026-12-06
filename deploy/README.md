# Self-hosting PureNATCheck services

A custom STUN endpoint is enough for basic Binding queries. NAT behavior discovery needs a STUN host capable of replying from an alternate address and port. Deploy TURN for relay tests, and deploy the Go service for invitation codes, short-lived TURN credentials, and controlled UDP/TCP echo probes.

## Addresses and firewall

| Component | Public listeners | Purpose |
| --- | --- | --- |
| STUN with behavior discovery | Two same-family public addresses on 3478/udp and 3479/udp | RFC 5780 alternate address and port |
| STUN transport diagnostics | 3478/tcp, 5349/tcp and 5349/udp | TCP, TLS and DTLS Binding |
| TURN | 3478/udp and tcp, 5349/tcp and udp | TURN control transports |
| TURN relay data | 49160–49259/udp and tcp if TCP relay is enabled | TURN allocation ports |
| Caddy | 443/tcp, plus 80/tcp for HTTP ACME challenges | HTTPS API |
| Probe listener | 34790/udp and tcp | Verified echo and delayed UDP tests |

Use different hosts or disjoint listener addresses for STUN and TURN. The examples use documentation addresses. Replace each one before installing. Add two stable addresses of the same family to the STUN configuration for each family where RFC 5780 is supported. Add IPv6 listeners and relay addresses only when the host has working IPv6 routing. Publish A and AAAA records matching the paths actually available to clients.

The STUN template assumes directly assigned public IPs. If a cloud gateway performs one-to-one NAT, configure the applicable coturn external-to-local address mapping and ensure that both ingress and egress preserve the expected address and port combinations. A proxy that changes the datagram's source cannot transparently provide behavior discovery.

## Deploy

1. Install a supported coturn release with the `rfc5780` option on the STUN host and a maintained release on the TURN host. Copy the corresponding example configuration to each host. Match certificate names to the public hostnames. These examples target coturn 4.19.2 and explicitly enable its opt-in DTLS listener. With an older server, check whether the flag is available and verify that UDP 5349 actually binds. Open the listeners and relay range in both host and cloud firewalls.
2. Start each service using the distribution's systemd unit with the corresponding configuration. For a manual foreground check, use `turnserver -c /etc/purenatcheck/stun.conf` or `turnserver -c /etc/purenatcheck/turn.conf`.
3. Generate a random TURN shared secret using `openssl rand -hex 32`. Install the same value in coturn's `static-auth-secret` and the API host's `NAT_TURN_SHARED_SECRET`. Protect both files and keep the value out of client configurations. The TURN template limits allocations and disallows common private, loopback, link-local, and multicast peer ranges. Apply the deployed environment's private and management subnet restrictions at the firewall as well.
4. Build the API binary using a supported Go toolchain (1.23 or later) with `cd server && go build -o purenatcheck-service .`. Install it as `/usr/local/bin/purenatcheck-service`. Copy the environment example to `/etc/purenatcheck/service.env` with mode 0600, replace the TURN values, and install the unit from this directory. Adjust the advertised probe hostname. Then run `systemctl daemon-reload` and `systemctl enable --now purenatcheck`.
5. Install the Caddy site configuration with the public API hostname. The Go listener stays on loopback, and only the local reverse proxy supplies the client IP header. Run `curl -fsS https://api.example.net/healthz` and inspect which listeners and credentials are configured. Exclude probe-ticket paths and invite or authorization values from public access logs.
6. Add the STUN, TURN, and API URLs to the clients. Use separate explicit URIs for each enabled TURN control transport. The example credential URI list omits DTLS until the selected client and server combination has been verified.

The service holds sessions and probe tickets in memory. A process restart expires outstanding invitations. Use one instance, or keep each entire session on the same instance when putting it behind a load balancer. For a public installation, put HTTPS rate limits in front of the service and apply local UDP rate limits at each probe host. Monitor certificate expiry, relay capacity, and the availability of every address from an external network.

## Client API

API responses are JSON. Session-specific operations use `Authorization: Bearer <token>`. Create and join are the only operations that return participant credentials. Each pair expires in 15 minutes.

| Method | Path | Request or response detail |
| --- | --- | --- |
| POST | `/v1/sessions` | Returns `id`, `code`, `token`, `role`, and `expiresAt`. |
| POST | `/v1/sessions/join` | Body `{"code":"..."}`. Returns `id`, `token`, `role`, and `expiresAt`. |
| GET | `/v1/sessions/{id}` | Returns `id`, `expiresAt`, nullable `startAt`, `joined`, `peerCode`, and `closed`. |
| PUT | `/v1/sessions/{id}/candidate` | Body `{"code":"..."}`. Replaces the participant's opaque candidate payload, up to 16 KiB in decoded UTF-8, and returns the session snapshot. Updates remain possible after readiness. |
| POST | `/v1/sessions/{id}/ready` | Marks the participant ready once a candidate payload exists. After both participants are ready, returns a shared start time three seconds in the future. |
| DELETE | `/v1/sessions/{id}` | Closes the session for both participants. |
| GET | `/v1/sessions/{id}/turn` | Returns `uris`, `username`, `password`, and `expiresAt`. The credentials last up to five minutes or until session expiry. |
| POST | `/v1/sessions/{id}/probe-ticket` | Body `{"transport":"udp","delayMs":0}`. Returns a one-time ticket with `token`, `transport`, `host`, `port`, `expiresAt`, and `delayMs`. The maximum delay is 120 seconds. |
| GET | `/v1/sessions/{id}/probe-ticket/{ticket}` | Returns `status`, and, after reception, `observedAddress` and `observedPort`. States are `waiting`, `received`, `sent`, `expired`, `failed`, and `cancelled`. |

Apply the ticket within 20 seconds. For UDP send the 43 ASCII token bytes in one datagram from the bound socket under test. For TCP open a connection to the probe listener, write those exact bytes, and read the same number back. The server echoes only to the source of that datagram or connection. A delayed UDP response tests the existing mapping without refreshing it during the wait. The client must avoid sending other traffic from the measured socket during that interval. A `sent` state means the server submitted the response to its socket. Receipt at the client is a separate observation.

For invitation errors and unconfigured TURN or probe transports, expect a status code and a JSON `error` value such as `session_not_found`, `session_closed`, `turn_unavailable`, or `probe_unavailable`. Probe tickets are single-use and subject to per-member and global limits. The API accepts no destination address for an echo. Inbound connectivity needs a listening endpoint and another participating client or a separately controlled test fixture.

## External acceptance

- Query each of the four UDP STUN address/port combinations from a host outside the server's network. Verify the actual reply source for both-change and port-only change requests. Repeat over IPv6 if two IPv6 addresses are advertised.
- Verify ordinary UDP, TCP, TLS, and DTLS Binding independently. For secure transports verify the hostname and trust chain.
- From two independent client networks, acquire TURN credentials, create distinct relay allocations, and send matching data in both directions. Compare relayed addresses, permissions, and results with coturn logs. Repeat using each advertised client-to-server transport.
- Join a session from two clients. Confirm each participant sees only the other's candidate payload, match the readiness timestamp, and verify that a closed or expired invitation cannot be reused.
- Use one zero-delay UDP ticket, one delayed UDP ticket, and one TCP ticket. Compare the service's observed address with the client receipt. Repeat with expired credentials and an unavailable transport to verify distinct outcomes.
