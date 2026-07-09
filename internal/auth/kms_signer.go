package auth

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/kms"
	"github.com/aws/aws-sdk-go-v2/service/kms/types"
)

// ErrKMSUnavailable is returned when the KMS client is unreachable or returns an error.
var ErrKMSUnavailable = errors.New("kms unavailable")

// KMSSigner signs JWT header+payload via AWS KMS.
type KMSSigner interface {
	// SignJWT assembles and signs a compact JWT. Returns the full token string.
	SignJWT(ctx context.Context, claims AgentClaims) (tokenString string, err error)
	KeyID() string
}

type kmsSigner struct {
	client *kms.Client
	keyID  string
}

// NewKMSSigner creates a new KMSSigner backed by the given KMS client and key.
func NewKMSSigner(client *kms.Client, keyID string) KMSSigner {
	return &kmsSigner{client: client, keyID: keyID}
}

func (s *kmsSigner) KeyID() string {
	return s.keyID
}

func (s *kmsSigner) SignJWT(ctx context.Context, claims AgentClaims) (tokenString string, err error) {
	if err := claims.Validate(); err != nil {
		return "", fmt.Errorf("invalid claims: %w", err)
	}

	header := map[string]interface{}{
		"alg": "RS256",
		"typ": "JWT",
		"kid": s.keyID,
	}
	headerJSON, err := json.Marshal(header)
	if err != nil {
		return "", fmt.Errorf("marshal header: %w", err)
	}
	payloadJSON, err := json.Marshal(claims)
	if err != nil {
		return "", fmt.Errorf("marshal claims: %w", err)
	}

	signingInput := base64URLEncode(headerJSON) + "." + base64URLEncode(payloadJSON)

	resp, err := s.client.Sign(ctx, &kms.SignInput{
		KeyId:            aws.String(s.keyID),
		Message:          []byte(signingInput),
		MessageType:      types.MessageType("JWT"),
		SigningAlgorithm: types.SigningAlgorithmSpecRsassaPkcs1V15Sha256,
	})
	if err != nil {
		return "", fmt.Errorf("%w: kms Sign: %w", ErrKMSUnavailable, err)
	}

	return signingInput + "." + base64URLEncode(resp.Signature), nil
}

func marshalClaims(c AgentClaims) ([]byte, error) {
	return json.Marshal(map[string]any{
		"sub": c.Sub,
		"iss": c.Iss,
		"aud": c.Aud,
		"iat": c.Iat,
		"exp": c.Exp,
		"kid": c.Kid,
		"jti": c.Jti,
	})
}

func base64URLEncode(data []byte) string {
	encoded := base64.RawURLEncoding.EncodeToString(data)
	return strings.TrimRight(encoded, "=")
}
