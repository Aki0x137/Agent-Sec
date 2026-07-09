package auth

import (
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

var (
	ErrInvalidToken    = errors.New("invalid token")
	ErrTokenExpiredKMS = errors.New("token expired")
)

// Verify performs local RS256 verification and parses claims.
// Designed for < 1ms hot-path use (no network calls).
func Verify(tokenString string, pubKey *rsa.PublicKey) (*AgentClaims, error) {
	parts := strings.Split(tokenString, ".")
	if len(parts) != 3 {
		return nil, fmt.Errorf("%w: expected 3 parts, got %d", ErrInvalidToken, len(parts))
	}

	sigingInput := parts[0] + "." + parts[1]
	digest := sha256.Sum256([]byte(sigingInput))

	sigBytes, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return nil, fmt.Errorf("%w: decode signature: %w", ErrInvalidToken, err)
	}

	if err := rsa.VerifyPKCS1v15(pubKey, crypto.SHA256, digest[:], sigBytes); err != nil {
		return nil, fmt.Errorf("%w: signature mismatch", ErrInvalidToken)
	}

	payloadJSON, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return nil, fmt.Errorf("%w: decode payload: %w", ErrInvalidToken, err)
	}

	var raw map[string]any
	if err := json.Unmarshal(payloadJSON, &raw); err != nil {
		return nil, fmt.Errorf("%w: unmarshal payload: %w", ErrInvalidToken, err)
	}

	claims := &AgentClaims{
		Sub: stringField(raw, "sub"),
		Iss: stringField(raw, "iss"),
		Aud: stringField(raw, "aud"),
		Kid: stringField(raw, "kid"),
		Jti: stringField(raw, "jti"),
		Iat: intField(raw, "iat"),
		Exp: intField(raw, "exp"),
	}

	if err := claims.Validate(); err != nil {
		return nil, fmt.Errorf("%w: invalid claims: %w", ErrInvalidToken, err)
	}

	if time.Now().Unix() > claims.Exp {
		return nil, ErrTokenExpiredKMS
	}

	return claims, nil
}

func stringField(m map[string]any, key string) string {
	if v, ok := m[key]; ok {
		if s, ok := v.(string); ok {
			return s
		}
	}
	return ""
}

func intField(m map[string]any, key string) int64 {
	if v, ok := m[key]; ok {
		if i, ok := v.(int64); ok {
			return i
		}
	}
	return 0
}
