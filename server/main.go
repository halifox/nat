package main

import (
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"io"
	"log"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

type application struct {
	sessions    sessionStore
	probes      probeStore
	turnSecret  string
	turnURIs    []string
	trustProxy  bool
	joinLimiter joinLimiter
}

type joinLimiter struct {
	mu      sync.Mutex
	clients map[string]usage
}

func (limiter *joinLimiter) allow(ip string, now time.Time) bool {
	limiter.mu.Lock()
	defer limiter.mu.Unlock()

	current := limiter.clients[ip]
	if !current.deadline.After(now) {
		for key, entry := range limiter.clients {
			if !entry.deadline.After(now) {
				delete(limiter.clients, key)
			}
		}
		if len(limiter.clients) >= 4096 {
			return false
		}
		current = usage{deadline: now.Add(time.Minute)}
	}
	if current.count >= 20 {
		return false
	}
	current.count++
	limiter.clients[ip] = current
	return true
}

func (a *application) clientIP(r *http.Request) string {
	host, _, _ := net.SplitHostPort(r.RemoteAddr)
	direct, err := netip.ParseAddr(host)
	if err != nil {
		return r.RemoteAddr
	}
	if a.trustProxy && direct.IsLoopback() {
		if forwarded, err := netip.ParseAddr(r.Header.Get("X-Real-IP")); err == nil {
			return forwarded.Unmap().String()
		}
	}
	return direct.Unmap().String()
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}

func writeError(w http.ResponseWriter, status int, code string) {
	writeJSON(w, status, map[string]string{"error": code})
}

func statusError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, errNotFound), errors.Is(err, errProbeNotFound):
		writeError(w, http.StatusNotFound, err.Error())
	case errors.Is(err, errFull), errors.Is(err, errClosed),
		errors.Is(err, errCandidate), errors.Is(err, errProbeInProgress):
		writeError(w, http.StatusConflict, err.Error())
	case errors.Is(err, errCapacity), errors.Is(err, errProbeCapacity):
		writeError(w, http.StatusTooManyRequests, err.Error())
	case errors.Is(err, errProbeUnavailable):
		writeError(w, http.StatusServiceUnavailable, err.Error())
	default:
		log.Printf("API error: %v", err)
		writeError(w, http.StatusInternalServerError, "internal_error")
	}
}

func readJSON(w http.ResponseWriter, r *http.Request, dst any) bool {
	r.Body = http.MaxBytesReader(w, r.Body, 6*candidateLimit+512)
	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(dst); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json")
		return false
	}
	if err := decoder.Decode(new(any)); err != io.EOF {
		writeError(w, http.StatusBadRequest, "invalid_json")
		return false
	}
	return true
}

func bearer(r *http.Request) string {
	scheme, value, found := strings.Cut(r.Header.Get("Authorization"), " ")
	if !found || !strings.EqualFold(scheme, "Bearer") || len(value) != 43 {
		return ""
	}
	return value
}

func (a *application) create(w http.ResponseWriter, r *http.Request) {
	result, err := a.sessions.create(a.clientIP(r), time.Now().UTC())
	if err != nil {
		statusError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, result)
}

func (a *application) join(w http.ResponseWriter, r *http.Request) {
	now := time.Now().UTC()
	if !a.joinLimiter.allow(a.clientIP(r), now) {
		writeError(w, http.StatusTooManyRequests, "join_rate_limit")
		return
	}
	var body struct {
		Code string `json:"code"`
	}
	if !readJSON(w, r, &body) {
		return
	}
	result, err := a.sessions.join(strings.ToUpper(strings.TrimSpace(body.Code)), now)
	if err != nil {
		statusError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, result)
}

func (a *application) transition(action sessionAction) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Code string `json:"code"`
		}
		if action == publishCandidate {
			if !readJSON(w, r, &body) {
				return
			}
			if body.Code == "" || len(body.Code) > candidateLimit {
				writeError(w, http.StatusBadRequest, "invalid_candidate")
				return
			}
		}
		result, err := a.sessions.access(r.PathValue("id"), bearer(r), action, body.Code, time.Now().UTC())
		if err != nil {
			statusError(w, err)
			return
		}
		writeJSON(w, http.StatusOK, result)
	}
}

func (a *application) activeSession(w http.ResponseWriter, r *http.Request) (snapshot, bool) {
	view, err := a.sessions.access(r.PathValue("id"), bearer(r), viewSession, "", time.Now().UTC())
	if err != nil {
		statusError(w, err)
		return snapshot{}, false
	}
	if view.Closed {
		statusError(w, errClosed)
		return snapshot{}, false
	}
	return view, true
}

func (a *application) turn(w http.ResponseWriter, r *http.Request) {
	view, ok := a.activeSession(w, r)
	if !ok {
		return
	}
	if a.turnSecret == "" || len(a.turnURIs) == 0 {
		writeError(w, http.StatusServiceUnavailable, "turn_unavailable")
		return
	}
	expiry := time.Now().UTC().Add(5 * time.Minute)
	if view.ExpiresAt.Before(expiry) {
		expiry = view.ExpiresAt
	}
	expiry = expiry.Truncate(time.Second)
	participant := sha256.Sum256([]byte(bearer(r)))
	username := strconv.FormatInt(expiry.Unix(), 10) + ":" + hex.EncodeToString(participant[:8])
	// coturn TURN REST credentials use HMAC-SHA1 irrespective of TLS.
	mac := hmac.New(sha1.New, []byte(a.turnSecret))
	_, _ = mac.Write([]byte(username))
	writeJSON(w, http.StatusOK, map[string]any{
		"uris": a.turnURIs, "username": username, "expiresAt": expiry,
		"password": base64.StdEncoding.EncodeToString(mac.Sum(nil)),
	})
}

func (a *application) ticket(w http.ResponseWriter, r *http.Request) {
	view, ok := a.activeSession(w, r)
	if !ok {
		return
	}
	var body struct {
		Transport string `json:"transport"`
		DelayMs   int    `json:"delayMs"`
	}
	if !readJSON(w, r, &body) {
		return
	}
	if body.Transport == "" {
		body.Transport = "udp"
	}
	if (body.Transport != "udp" && body.Transport != "tcp") || body.DelayMs < 0 || body.DelayMs > probeDelayLimit {
		writeError(w, http.StatusBadRequest, "invalid_probe")
		return
	}
	result, err := a.probes.issue(view.ID, bearer(r), body.Transport, body.DelayMs, time.Now().UTC(), view.ExpiresAt)
	if err != nil {
		statusError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, result)
}

func (a *application) ticketStatus(w http.ResponseWriter, r *http.Request) {
	view, ok := a.activeSession(w, r)
	if !ok {
		return
	}
	status, err := a.probes.status(r.PathValue("ticket"), view.ID, bearer(r), time.Now().UTC())
	if err != nil {
		statusError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, status)
}

func (a *application) router() *http.ServeMux {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"status": "ok", "udpProbe": a.probes.udpPort != 0, "tcpProbe": a.probes.tcpPort != 0,
			"turnCredentials": a.turnSecret != "" && len(a.turnURIs) != 0,
		})
	})
	mux.HandleFunc("POST /v1/sessions", a.create)
	mux.HandleFunc("POST /v1/sessions/join", a.join)
	mux.HandleFunc("GET /v1/sessions/{id}", a.transition(viewSession))
	mux.HandleFunc("PUT /v1/sessions/{id}/candidate", a.transition(publishCandidate))
	mux.HandleFunc("POST /v1/sessions/{id}/ready", a.transition(markReady))
	mux.HandleFunc("DELETE /v1/sessions/{id}", a.transition(closeSession))
	mux.HandleFunc("GET /v1/sessions/{id}/turn", a.turn)
	mux.HandleFunc("POST /v1/sessions/{id}/probe-ticket", a.ticket)
	mux.HandleFunc("GET /v1/sessions/{id}/probe-ticket/{ticket}", a.ticketStatus)
	mux.HandleFunc("/", func(w http.ResponseWriter, _ *http.Request) {
		writeError(w, http.StatusNotFound, "route_not_found")
	})
	return mux
}

func turnURIs(raw string) []string {
	var result []string
	for _, entry := range strings.Split(raw, ",") {
		uri := strings.TrimSpace(entry)
		if strings.HasPrefix(uri, "turn:") || strings.HasPrefix(uri, "turns:") {
			result = append(result, uri)
		}
	}
	return result
}

func run() error {
	httpAddr := flag.String("http", "127.0.0.1:8080", "HTTP listen address")
	probeHost := flag.String("probe-host", "", "probe hostname or IP advertised to clients")
	udpAddr := flag.String("udp", "", "optional UDP probe listen address")
	tcpAddr := flag.String("tcp", "", "optional TCP probe listen address")
	trustProxy := flag.Bool("trust-local-proxy", false, "accept X-Real-IP from a loopback reverse proxy")
	flag.Parse()

	a := application{
		sessions: sessionStore{sessions: make(map[string]*session), codes: make(map[string]*session)},
		probes: probeStore{
			records: make(map[string]*probeRecord), used: make(map[string]usage), host: *probeHost,
		},
		turnSecret: os.Getenv("NAT_TURN_SHARED_SECRET"),
		turnURIs:   turnURIs(os.Getenv("NAT_TURN_URIS")), trustProxy: *trustProxy,
		joinLimiter: joinLimiter{clients: make(map[string]usage)},
	}
	if (*udpAddr != "" || *tcpAddr != "") && *probeHost == "" {
		return errors.New("-probe-host is required when a probe listener is enabled")
	}
	a.probes.isActive = func(sessionID, memberToken string) bool {
		result, err := a.sessions.access(sessionID, memberToken, viewSession, "", time.Now().UTC())
		return err == nil && !result.Closed
	}
	if *udpAddr != "" {
		addr, err := net.ResolveUDPAddr("udp", *udpAddr)
		if err != nil {
			return err
		}
		listener, err := net.ListenUDP("udp", addr)
		if err != nil {
			return err
		}
		defer listener.Close()
		a.probes.udpPort = listener.LocalAddr().(*net.UDPAddr).Port
		go a.probes.serveUDP(listener)
	}
	if *tcpAddr != "" {
		addr, err := net.ResolveTCPAddr("tcp", *tcpAddr)
		if err != nil {
			return err
		}
		listener, err := net.ListenTCP("tcp", addr)
		if err != nil {
			return err
		}
		defer listener.Close()
		a.probes.tcpPort = listener.Addr().(*net.TCPAddr).Port
		go a.probes.serveTCP(listener)
	}

	service := &http.Server{
		Addr: *httpAddr, Handler: a.router(), ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout: 12 * time.Second, WriteTimeout: 15 * time.Second, IdleTimeout: 45 * time.Second,
		MaxHeaderBytes: 16 << 10,
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	stopped := make(chan error, 1)
	go func() {
		log.Printf("NAT Toolbox API listening on %s", service.Addr)
		stopped <- service.ListenAndServe()
	}()
	select {
	case <-ctx.Done():
		shutdown, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		return service.Shutdown(shutdown)
	case err := <-stopped:
		return err
	}
}

func main() {
	if err := run(); err != nil {
		log.Fatal(err)
	}
}
