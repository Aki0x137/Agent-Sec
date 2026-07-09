package auth

import (
	"context"
	"sync"
	"time"
)

// RevokeChecker answers "is this JTI revoked?" without a DB roundtrip.
type RevokeChecker interface {
	IsRevoked(ctx context.Context, jti string) bool
	Healthy() bool
}

// RevocationCache loads revoked JTIs from Postgres every ttl and serves O(1) lookups.
type RevocationCache struct {
	mu                  sync.RWMutex
	revoked             map[string]struct{}
	ttl                 time.Duration
	loadFn              func(ctx context.Context) ([]string, error)
	loaded              bool
	consecutiveFailures int
}

// NewRevocationCache creates a cache that refreshes every ttl(typically 30s).
func NewRevocationCache(ttl time.Duration, loadFn func(ctx context.Context) ([]string, error)) *RevocationCache {
	return &RevocationCache{
		revoked: make(map[string]struct{}),
		ttl:     ttl,
		loadFn:  loadFn,
	}
}

func (c *RevocationCache) IsRevoked(jti string) bool {
	c.mu.RLock()
	defer c.mu.RUnlock()
	_, ok := c.revoked[jti]
	return ok
}

func (c *RevocationCache) Healthy() bool {
	c.mu.RLock()
	defer c.mu.RUnlock()
	return c.loaded && c.consecutiveFailures < 3
}

func (c *RevocationCache) Run(ctx context.Context) {
	c.refresh(ctx)
	ticker := time.NewTicker(c.ttl)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			c.refresh(ctx)
		}
	}
}

func (c *RevocationCache) refresh(ctx context.Context) {
	jtis, err := c.loadFn(ctx)
	c.mu.Lock()
	defer c.mu.Unlock()
	if err != nil {
		c.consecutiveFailures++
		return
	}
	m := make(map[string]struct{})
	for _, jti := range jtis {
		c.revoked[jti] = struct{}{}
	}
	c.revoked = m
	c.loaded = true
	c.consecutiveFailures = 0
}
