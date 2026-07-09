package auth_test

import (
	"testing"
	"time"

	"github.com/Aki0x137/Agent-Sec/internal/auth"
)

func TestAgentClaimsValidate_allPresent(t *testing.T) {
	c := auth.AgentClaims{
		Sub: "agent-1", Iss: "https://identity", Aud: "gw",
		Iat: 1000, Exp: 2000, Kid: "key-1", Jti: "jti-1",
	}
	if err := c.Validate(); err != nil {
		t.Fatalf("Validate() failed: %v", err)
	}
}

func TestAgentClaimsValidate_missingField(t *testing.T) {
	base := auth.AgentClaims{
		Sub: "agent-1", Iss: "https://identity", Aud: "gw",
		Iat: 1000, Exp: 2000, Kid: "key-1", Jti: "jti-1",
	}
	cases := []struct {
		name string
		mod  func(*auth.AgentClaims)
	}{
		{name: "sub", mod: func(c *auth.AgentClaims) { c.Sub = "" }},
		{name: "iss", mod: func(c *auth.AgentClaims) { c.Iss = "" }},
		{name: "aud", mod: func(c *auth.AgentClaims) { c.Aud = "" }},
		{name: "kid", mod: func(c *auth.AgentClaims) { c.Kid = "" }},
		{name: "jti", mod: func(c *auth.AgentClaims) { c.Jti = "" }},
		{name: "iat", mod: func(c *auth.AgentClaims) { c.Iat = 0 }},
		{name: "exp", mod: func(c *auth.AgentClaims) { c.Exp = 0 }},
	}

	for _, tc := range cases {
		c := base
		tc.mod(&c)
		if err := c.Validate(); err == nil {
			t.Fatalf("missing %s: expected error", tc.name)
		}
	}
}

func TestNeedsRotation(t *testing.T) {
	now := time.Unix(1000, 0)
	c := auth.AgentClaims{}
	const thresholdSec int64 = 3600 // 1 hour

	// Exp in 30 min -> needs rotation (threshold 1h)
	if !c.NeedsRotation(1000+1800, now, thresholdSec) {
		t.Errorf("expected rotation needed")
	}
	// Exp in 2h -> no rotation
	if c.NeedsRotation(1000+7200, now, thresholdSec) {
		t.Errorf("expected no rotation needed")
	}
}
