package main

import (
	"crypto/rand"
	"encoding/base64"
	"errors"
	"math/big"
	"sync"
	"time"
)

const (
	sessionLifetime = 15 * time.Minute
	sessionLimit    = 1024
	perIPLimit      = 12
	candidateLimit  = 16 << 10
)

type member struct {
	token     string
	candidate string
	ready     bool
}

type session struct {
	id        string
	code      string
	createdBy string
	expiresAt time.Time
	startAt   *time.Time
	closed    bool
	members   [2]member
}

type invitation struct {
	ID        string    `json:"id"`
	Code      string    `json:"code,omitempty"`
	Token     string    `json:"token"`
	Role      string    `json:"role"`
	ExpiresAt time.Time `json:"expiresAt"`
}

type snapshot struct {
	ID        string     `json:"id"`
	ExpiresAt time.Time  `json:"expiresAt"`
	StartAt   *time.Time `json:"startAt"`
	Joined    bool       `json:"joined"`
	PeerCode  string     `json:"peerCode"`
	Closed    bool       `json:"closed"`
}

type sessionStore struct {
	mu       sync.Mutex
	sessions map[string]*session
	codes    map[string]*session
}

var (
	errCapacity  = errors.New("session_capacity")
	errNotFound  = errors.New("session_not_found")
	errFull      = errors.New("session_full")
	errClosed    = errors.New("session_closed")
	errCandidate = errors.New("candidate_required")
)

func randomToken(bytes int) (string, error) {
	buffer := make([]byte, bytes)
	if _, err := rand.Read(buffer); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(buffer), nil
}

func invitationCode() (string, error) {
	const alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
	var code [8]byte
	for i := range code {
		index, err := rand.Int(rand.Reader, big.NewInt(int64(len(alphabet))))
		if err != nil {
			return "", err
		}
		code[i] = alphabet[index.Int64()]
	}
	return string(code[:]), nil
}

func (s *sessionStore) removeExpired(now time.Time) {
	for id, entry := range s.sessions {
		if !entry.expiresAt.After(now) {
			delete(s.sessions, id)
			delete(s.codes, entry.code)
		}
	}
}

func (s *sessionStore) create(ip string, now time.Time) (invitation, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	s.removeExpired(now)
	if len(s.sessions) >= sessionLimit {
		return invitation{}, errCapacity
	}
	count := 0
	for _, entry := range s.sessions {
		if entry.createdBy == ip {
			count++
		}
	}
	if count >= perIPLimit {
		return invitation{}, errCapacity
	}

	id, err := randomToken(16)
	if err != nil {
		return invitation{}, err
	}
	token, err := randomToken(32)
	if err != nil {
		return invitation{}, err
	}
	code, err := invitationCode()
	for err == nil && s.codes[code] != nil {
		code, err = invitationCode()
	}
	if err != nil {
		return invitation{}, err
	}
	entry := &session{
		id: id, code: code, createdBy: ip, expiresAt: now.Add(sessionLifetime),
		members: [2]member{{token: token}, {}},
	}
	s.sessions[id], s.codes[code] = entry, entry
	return invitation{id, code, token, "host", entry.expiresAt}, nil
}

func (s *sessionStore) join(code string, now time.Time) (invitation, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	entry := s.codes[code]
	if entry == nil || !entry.expiresAt.After(now) {
		return invitation{}, errNotFound
	}
	if entry.closed {
		return invitation{}, errClosed
	}
	if entry.members[1].token != "" {
		return invitation{}, errFull
	}
	token, err := randomToken(32)
	if err != nil {
		return invitation{}, err
	}
	entry.members[1].token = token
	return invitation{entry.id, "", token, "guest", entry.expiresAt}, nil
}

type sessionAction uint8

const (
	viewSession sessionAction = iota
	publishCandidate
	markReady
	closeSession
)

// access performs a single atomic transition and returns the requesting member's view.
func (s *sessionStore) access(id, token string, action sessionAction, candidate string, now time.Time) (snapshot, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	entry := s.sessions[id]
	if entry == nil || token == "" || !entry.expiresAt.After(now) {
		return snapshot{}, errNotFound
	}
	index := 0
	if entry.members[index].token != token {
		index = 1
	}
	if entry.members[index].token != token {
		return snapshot{}, errNotFound
	}
	self, peer := &entry.members[index], &entry.members[1-index]
	if entry.closed && action != viewSession && action != closeSession {
		return snapshot{}, errClosed
	}
	switch action {
	case publishCandidate:
		self.candidate = candidate
	case markReady:
		if self.candidate == "" {
			return snapshot{}, errCandidate
		}
		self.ready = true
		if peer.ready && entry.startAt == nil {
			start := now.Add(3 * time.Second)
			entry.startAt = &start
		}
	case closeSession:
		entry.closed = true
	}
	return snapshot{
		ID: entry.id, ExpiresAt: entry.expiresAt, StartAt: entry.startAt,
		Joined: peer.token != "", PeerCode: peer.candidate, Closed: entry.closed,
	}, nil
}
