package main

import (
	"errors"
	"io"
	"log"
	"net"
	"net/netip"
	"sync"
	"time"
)

const (
	probeTokenLength  = 43
	probeDelayLimit   = 120_000
	probeClaimWindow  = 20 * time.Second
	probeRecordWindow = 45 * time.Second
	probeGlobalLimit  = 256
	probeMemberLimit  = 30
)

type probeTicket struct {
	Token     string    `json:"token"`
	Transport string    `json:"transport"`
	Host      string    `json:"host"`
	Port      int       `json:"port"`
	UDPHost   string    `json:"udpHost,omitempty"`
	UDPPort   int       `json:"udpPort,omitempty"`
	ExpiresAt time.Time `json:"expiresAt"`
	DelayMs   int       `json:"delayMs"`
}

type probeStatus struct {
	Status          string `json:"status"`
	ObservedAddress string `json:"observedAddress,omitempty"`
	ObservedPort    int    `json:"observedPort,omitempty"`
}

type probeRecord struct {
	probeTicket
	probeStatus
	memberToken string
	sessionID   string
	removeAt    time.Time
}

type probeStore struct {
	mu       sync.Mutex
	records  map[string]*probeRecord
	used     map[string]usage
	host     string
	udpPort  int
	tcpPort  int
	isActive func(sessionID, memberToken string) bool
}

type usage struct {
	count    int
	deadline time.Time
}

var (
	errProbeUnavailable = errors.New("probe_unavailable")
	errProbeInProgress  = errors.New("probe_in_progress")
	errProbeCapacity    = errors.New("probe_capacity")
	errProbeNotFound    = errors.New("probe_not_found")
)

func (s *probeStore) issue(sessionID, memberToken, transport string, delayMs int, now, sessionExpiry time.Time) (probeTicket, error) {
	port := s.udpPort
	if transport == "tcp" {
		port = s.tcpPort
	}
	if port == 0 || s.host == "" {
		return probeTicket{}, errProbeUnavailable
	}
	delay := time.Duration(delayMs) * time.Millisecond
	expires := now.Add(probeClaimWindow)
	if expires.Add(delay).After(sessionExpiry) {
		return probeTicket{}, errClosed
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	for key, record := range s.records {
		if !record.removeAt.After(now) {
			delete(s.records, key)
			continue
		}
		if record.memberToken == memberToken {
			switch record.Status {
			case "waiting":
				if record.ExpiresAt.After(now) {
					return probeTicket{}, errProbeInProgress
				}
			case "received":
				return probeTicket{}, errProbeInProgress
			}
		}
	}
	for key, value := range s.used {
		if !value.deadline.After(now) {
			delete(s.used, key)
		}
	}
	previous := s.used[memberToken]
	if len(s.records) >= probeGlobalLimit || previous.count >= probeMemberLimit {
		return probeTicket{}, errProbeCapacity
	}
	token, err := randomToken(32)
	if err != nil {
		return probeTicket{}, err
	}
	ticket := probeTicket{
		Token: token, Transport: transport, Host: s.host, Port: port,
		UDPHost: s.host, UDPPort: s.udpPort, ExpiresAt: expires, DelayMs: delayMs,
	}
	s.records[token] = &probeRecord{
		probeTicket: ticket, probeStatus: probeStatus{Status: "waiting"},
		memberToken: memberToken, sessionID: sessionID,
		removeAt: expires.Add(delay + probeRecordWindow),
	}
	s.used[memberToken] = usage{previous.count + 1, sessionExpiry}
	return ticket, nil
}

func (s *probeStore) status(token, sessionID, memberToken string, now time.Time) (probeStatus, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	record := s.records[token]
	if record == nil || record.sessionID != sessionID || record.memberToken != memberToken || !record.removeAt.After(now) {
		return probeStatus{}, errProbeNotFound
	}
	status := record.probeStatus
	if status.Status == "waiting" && !record.ExpiresAt.After(now) {
		status.Status = "expired"
	}
	return status, nil
}

func (s *probeStore) claim(token, transport string, from netip.AddrPort, now time.Time) (probeRecord, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()

	record := s.records[token]
	if record == nil || record.Transport != transport || record.Status != "waiting" || !record.ExpiresAt.After(now) {
		return probeRecord{}, false
	}
	record.probeStatus = probeStatus{
		Status: "received", ObservedAddress: from.Addr().Unmap().String(),
		ObservedPort: int(from.Port()),
	}
	return *record, true
}

func (s *probeStore) finish(token, status string) {
	s.mu.Lock()
	defer s.mu.Unlock()

	if record := s.records[token]; record != nil {
		record.Status = status
	}
}

func (s *probeStore) reply(record probeRecord, send func() error) {
	time.Sleep(time.Duration(record.DelayMs) * time.Millisecond)
	if !s.isActive(record.sessionID, record.memberToken) {
		s.finish(record.Token, "cancelled")
		return
	}
	if err := send(); err != nil {
		s.finish(record.Token, "failed")
		return
	}
	s.finish(record.Token, "sent")
}

func (s *probeStore) serveUDP(listener *net.UDPConn) {
	buffer := make([]byte, probeTokenLength+1)
	for {
		count, from, err := listener.ReadFromUDPAddrPort(buffer)
		if err != nil {
			if !errors.Is(err, net.ErrClosed) {
				log.Printf("UDP probe listener stopped: %v", err)
			}
			return
		}
		if count != probeTokenLength {
			continue
		}
		record, ok := s.claim(string(buffer[:count]), "udp", from, time.Now())
		if ok {
			go s.reply(record, func() error {
				_, err := listener.WriteToUDPAddrPort([]byte(record.Token), from)
				return err
			})
		}
	}
}

func (s *probeStore) serveTCP(listener *net.TCPListener) {
	slots := make(chan struct{}, 64)
	for {
		conn, err := listener.AcceptTCP()
		if err != nil {
			if !errors.Is(err, net.ErrClosed) {
				log.Printf("TCP probe listener stopped: %v", err)
			}
			return
		}
		select {
		case slots <- struct{}{}:
			go func() {
				defer func() { <-slots }()
				defer conn.Close()
				_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
				buffer := make([]byte, probeTokenLength)
				if _, err := io.ReadFull(conn, buffer); err != nil {
					return
				}
				from := conn.RemoteAddr().(*net.TCPAddr).AddrPort()
				record, ok := s.claim(string(buffer), "tcp", from, time.Now())
				if ok {
					s.reply(record, func() error {
						_ = conn.SetWriteDeadline(time.Now().Add(3 * time.Second))
						_, err := io.WriteString(conn, record.Token)
						return err
					})
				}
			}()
		default:
			_ = conn.Close()
		}
	}
}
