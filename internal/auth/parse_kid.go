package auth

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"strings"
)

// Parsekid extracts the KID claim from a JWT header without verifying the signature.
func ParseKid(tokenString string) (string, error) {
	parts := strings.Split(tokenString, ".")
	if len(parts) < 2 {
		return "", fmt.Errorf("%w: malformed token", ErrInvalidToken)
	}

	headerJSON, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return "", fmt.Errorf("%w: decode header: %w", ErrInvalidToken, err)
	}

	var header struct {
		Kid string `json:"kid"`
	}
	if err := json.Unmarshal(headerJSON, &header); err != nil {
		return "", fmt.Errorf("%w: unmarshal header: %w", ErrInvalidToken, err)
	}

	if header.Kid == "" {
		return "", fmt.Errorf("%w: missing kid", ErrInvalidToken)
	}

	return header.Kid, nil
}
