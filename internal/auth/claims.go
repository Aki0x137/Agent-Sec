package auth

import (
	"errors"
	"fmt"
	"time"
)

type AgentClaims struct {
	Sub string // agent_id
	Iss string // issuer URI
	Aud string // "agentsec-gateway"
	Iat int64  // issued at Unix seconds
	Exp int64  // expiry Unix seconds
	Kid string // KMS key id for JWKS lookup
	Jti string // unique token id (UUID v4)
}

var (
	ErrMissingClaims = errors.New("missing required JWT claims")
	ErrTokenExpired  = errors.New("token expired")
)

// Validate returns ErrMissingClaims if any required claims is empty or 0.
func (c *AgentClaims) Validate() error {
	switch {
	case c.Sub == "":
		return fmt.Errorf("%w: sub", ErrMissingClaims)
	case c.Iss == "":
		return fmt.Errorf("%w: iss", ErrMissingClaims)
	case c.Aud == "":
		return fmt.Errorf("%w: aud", ErrMissingClaims)
	case c.Kid == "":
		return fmt.Errorf("%w: kid", ErrMissingClaims)
	case c.Jti == "":
		return fmt.Errorf("%w: jti", ErrMissingClaims)
	case c.Iat == 0:
		return fmt.Errorf("%w: iat", ErrMissingClaims)
	case c.Exp == 0:
		return fmt.Errorf("%w: exp", ErrMissingClaims)
	}
	return nil
}

// NeedsRotation returns true when the token should be re-issued because its
// remaining lifetime is less than the configured threshold.
func (c *AgentClaims) NeedsRotation(expUnix int64, now time.Time, thresholdSec int64) bool {
	return expUnix < now.Unix()+thresholdSec
}
