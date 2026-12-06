package main

import (
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"
)

type clientFixture struct {
	api *httptest.Server
}

func (f clientFixture) request(t *testing.T, method, path, token, body string, wantCode int, result any) {
	t.Helper()
	req, err := http.NewRequest(method, f.api.URL+path, strings.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := f.api.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != wantCode {
		payload, _ := io.ReadAll(resp.Body)
		t.Fatalf("%s %s returned %d; want %d; body: %s", method, path, resp.StatusCode, wantCode, payload)
	}
	if result != nil {
		if err := json.NewDecoder(resp.Body).Decode(result); err != nil {
			t.Fatalf("%s %s: %v", method, path, err)
		}
	}
}

func (f clientFixture) create(t *testing.T) invitation {
	t.Helper()
	var result invitation
	f.request(t, http.MethodPost, "/v1/sessions", "", "", http.StatusCreated, &result)
	return result
}

func testService(t *testing.T) (*application, clientFixture) {
	t.Helper()
	app := &application{
		sessions: sessionStore{sessions: make(map[string]*session), codes: make(map[string]*session)},
		probes: probeStore{
			records: make(map[string]*probeRecord), used: make(map[string]usage), host: "127.0.0.1",
		},
		turnSecret:  "integration-fixture-secret",
		turnURIs:    []string{"turn:turn.example.invalid:3478?transport=udp"},
		joinLimiter: joinLimiter{clients: make(map[string]usage)},
	}
	app.probes.isActive = func(sessionID, memberToken string) bool {
		view, err := app.sessions.access(sessionID, memberToken, viewSession, "", time.Now())
		return err == nil && !view.Closed
	}

	udp, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = udp.Close() })
	app.probes.udpPort = udp.LocalAddr().(*net.UDPAddr).Port
	go app.probes.serveUDP(udp)

	tcp, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = tcp.Close() })
	app.probes.tcpPort = tcp.Addr().(*net.TCPAddr).Port
	go app.probes.serveTCP(tcp)

	api := httptest.NewServer(app.router())
	t.Cleanup(api.Close)
	return app, clientFixture{api: api}
}

func TestSessionHTTPPairAndTURNAuthorization(t *testing.T) {
	app, client := testService(t)
	host := client.create(t)
	if host.Role != "host" || len(host.Code) != 8 || len(host.Token) != probeTokenLength {
		t.Fatalf("invalid host invitation: %#v", host)
	}
	path := "/v1/sessions/" + host.ID
	client.request(t, http.MethodGet, path, strings.Repeat("x", 43), "", http.StatusNotFound, nil)
	client.request(t, http.MethodPost, path+"/ready", host.Token, "", http.StatusConflict, nil)

	joinBody := `{"code":"` + strings.ToLower(host.Code) + `"}`
	var guest invitation
	client.request(t, http.MethodPost, "/v1/sessions/join", "", joinBody, http.StatusOK, &guest)
	if guest.ID != host.ID || guest.Role != "guest" || guest.Token == host.Token || !guest.ExpiresAt.Equal(host.ExpiresAt) {
		t.Fatalf("invalid pairing: host=%#v, guest=%#v", host, guest)
	}
	client.request(t, http.MethodPost, "/v1/sessions/join", "", joinBody, http.StatusConflict, nil)

	client.request(t, http.MethodPut, path+"/candidate", host.Token, `{"code":"host-candidate"}`, http.StatusOK, nil)
	client.request(t, http.MethodPut, path+"/candidate", guest.Token, `{"code":"guest-candidate"}`, http.StatusOK, nil)
	var hostView, guestView snapshot
	client.request(t, http.MethodPost, path+"/ready", host.Token, "", http.StatusOK, &hostView)
	if !hostView.Joined || hostView.StartAt != nil || hostView.PeerCode != "guest-candidate" {
		t.Fatalf("host ready before guest: %#v", hostView)
	}
	client.request(t, http.MethodPost, path+"/ready", guest.Token, "", http.StatusOK, &guestView)
	if guestView.StartAt == nil || guestView.PeerCode != "host-candidate" {
		t.Fatalf("guest ready: %#v", guestView)
	}
	client.request(t, http.MethodPut, path+"/candidate", guest.Token, `{"code":"guest-trickle"}`, http.StatusOK, nil)
	client.request(t, http.MethodGet, path, host.Token, "", http.StatusOK, &hostView)
	if hostView.StartAt == nil || !hostView.StartAt.Equal(*guestView.StartAt) || hostView.PeerCode != "guest-trickle" {
		t.Fatalf("host view differs after pairing: %#v", hostView)
	}

	var relay struct {
		URIs      []string
		Username  string
		Password  string
		ExpiresAt time.Time
	}
	client.request(t, http.MethodGet, path+"/turn", "", "", http.StatusNotFound, nil)
	client.request(t, http.MethodGet, path+"/turn", host.Token, "", http.StatusOK, &relay)
	expires, _, found := strings.Cut(relay.Username, ":")
	mac := hmac.New(sha1.New, []byte(app.turnSecret))
	_, _ = io.WriteString(mac, relay.Username)
	if !found || expires != strconv.FormatInt(relay.ExpiresAt.Unix(), 10) ||
		relay.ExpiresAt.After(host.ExpiresAt) || len(relay.URIs) != 1 || relay.URIs[0] != app.turnURIs[0] ||
		relay.Password != base64.StdEncoding.EncodeToString(mac.Sum(nil)) {
		t.Fatal("invalid TURN credential response")
	}

	client.request(t, http.MethodDelete, path, guest.Token, "", http.StatusOK, &guestView)
	client.request(t, http.MethodGet, path, host.Token, "", http.StatusOK, &hostView)
	if !guestView.Closed || !hostView.Closed {
		t.Fatal("close was not visible to both participants")
	}
	client.request(t, http.MethodGet, path+"/turn", host.Token, "", http.StatusConflict, nil)
}

func checkProbeSent(t *testing.T, client clientFixture, path, token string, localPort int) {
	t.Helper()
	deadline := time.Now().Add(time.Second)
	for {
		var status probeStatus
		client.request(t, http.MethodGet, path, token, "", http.StatusOK, &status)
		if status.Status == "sent" {
			if status.ObservedAddress != "127.0.0.1" || status.ObservedPort != localPort {
				t.Fatalf("source observation: got %#v want 127.0.0.1:%d", status, localPort)
			}
			return
		}
		if status.Status != "received" || time.Now().After(deadline) {
			t.Fatalf("unexpected probe status: %#v", status)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func expectUDPTimeout(t *testing.T, conn *net.UDPConn, payload string) {
	t.Helper()
	if _, err := conn.Write([]byte(payload)); err != nil {
		t.Fatal(err)
	}
	if err := conn.SetReadDeadline(time.Now().Add(70 * time.Millisecond)); err != nil {
		t.Fatal(err)
	}
	var buffer [64]byte
	if _, err := conn.Read(buffer[:]); err == nil {
		t.Fatal("unexpected response to invalid or used probe ticket")
	} else {
		var netErr net.Error
		if !errors.As(err, &netErr) || !netErr.Timeout() {
			t.Fatal(err)
		}
	}
}

func TestUDPDelayedEchoAndTicketValidity(t *testing.T) {
	app, client := testService(t)
	host := client.create(t)
	path := "/v1/sessions/" + host.ID + "/probe-ticket"
	var ticket probeTicket
	client.request(t, http.MethodPost, path, host.Token, `{"delayMs":150}`, http.StatusCreated, &ticket)
	client.request(t, http.MethodPost, path, host.Token, `{}`, http.StatusConflict, nil)
	target := &net.UDPAddr{IP: net.ParseIP(ticket.Host), Port: ticket.Port}
	conn, err := net.DialUDP("udp4", nil, target)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	expectUDPTimeout(t, conn, strings.Repeat("a", probeTokenLength))
	client.request(t, http.MethodGet, path+"/"+ticket.Token, strings.Repeat("a", probeTokenLength), "", http.StatusNotFound, nil)

	started := time.Now()
	if _, err := conn.Write([]byte(ticket.Token)); err != nil {
		t.Fatal(err)
	}
	if err := conn.SetReadDeadline(time.Now().Add(3 * time.Second)); err != nil {
		t.Fatal(err)
	}
	var buffer [64]byte
	count, err := conn.Read(buffer[:])
	if err != nil || string(buffer[:count]) != ticket.Token || time.Since(started) < 140*time.Millisecond {
		t.Fatalf("delayed UDP echo: bytes=%d, timing=%s, error=%v", count, time.Since(started), err)
	}
	checkProbeSent(t, client, path+"/"+ticket.Token, host.Token, conn.LocalAddr().(*net.UDPAddr).Port)
	expectUDPTimeout(t, conn, ticket.Token)

	client.request(t, http.MethodPost, path, host.Token, `{}`, http.StatusCreated, &ticket)
	app.probes.mu.Lock()
	app.probes.records[ticket.Token].ExpiresAt = time.Now().Add(-time.Second)
	app.probes.mu.Unlock()
	expectUDPTimeout(t, conn, ticket.Token)
	var status probeStatus
	client.request(t, http.MethodGet, path+"/"+ticket.Token, host.Token, "", http.StatusOK, &status)
	if status.Status != "expired" {
		t.Fatalf("expired probe status=%q", status.Status)
	}
}

func TestTCPEchoRecordsSource(t *testing.T) {
	_, client := testService(t)
	host := client.create(t)
	path := "/v1/sessions/" + host.ID + "/probe-ticket"
	var ticket probeTicket
	client.request(t, http.MethodPost, path, host.Token, `{"transport":"tcp"}`, http.StatusCreated, &ticket)
	conn, err := net.DialTimeout("tcp4", net.JoinHostPort(ticket.Host, strconv.Itoa(ticket.Port)), 2*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	if err := conn.SetDeadline(time.Now().Add(3 * time.Second)); err != nil {
		t.Fatal(err)
	}
	// TCP may segment the ticket across writes.
	if _, err := io.WriteString(conn, ticket.Token[:11]); err != nil {
		t.Fatal(err)
	}
	if _, err := io.WriteString(conn, ticket.Token[11:]); err != nil {
		t.Fatal(err)
	}
	buffer := make([]byte, len(ticket.Token))
	if _, err := io.ReadFull(conn, buffer); err != nil || string(buffer) != ticket.Token {
		t.Fatalf("TCP echo: %q, error=%v", buffer, err)
	}
	checkProbeSent(t, client, path+"/"+ticket.Token, host.Token, conn.LocalAddr().(*net.TCPAddr).Port)
}
