package auth_test

import (
	"context"
	"testing"
	"time"

	"github.com/Aki0x137/Agent-Sec/internal/auth"
)

func TestRevocationCache_isRevoked(t *testing.T) {
	revoked := []string{
		"jti-a",
		"jti-b",
	}

	cache := auth.NewRevocationCache(time.Minute, func(_ context.Context) ([]string, error) {
		return revoked, nil
	})

	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Minute)
	defer cancel()
	go cache.Run(ctx)
	time.Sleep(10 * time.Millisecond)

	if !cache.IsRevoked("jti-a") {
		t.Errorf("jti-a should be revoked")
	}
	if !cache.IsRevoked("jti-b") {
		t.Errorf("jti-b should be revoked")
	}
}
