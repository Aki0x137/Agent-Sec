package auth

import (
	"context"
	"fmt"
)

// TokenValidator verifies agent JWTs using JWKS + revocation cache(Gateway hot path).
type TokenValidator struct {
	fetcher  *JWKSFetcher
	revoker  RevokeChecker
	issuer   string
	audience string
}

// NewTokenValidator wires JWKS fetch, revocation check, and claim policy.
func NewTokenValidator(fetcher *JWKSFetcher, revoker RevokeChecker, issuer string, audience string) *TokenValidator {
	return &TokenValidator{
		fetcher:  fetcher,
		revoker:  revoker,
		issuer:   issuer,
		audience: audience,
	}
}

// Validate checks signature, expiry, iss/aud, and revocation status.
func (v *TokenValidator) Validate(ctx context.Context, token string) (*AgentClaims, error) {
	if v.revoker != nil && !v.revoker.Healthy() {
		return nil, fmt.Errorf("revocation cache is unavailable")
	}

	kid, err := ParseKid(token)
	if err != nil {
		return nil, fmt.Errorf("parse kid: %w", err)
	}

	pub, err := v.fetcher.PublicKey(ctx, kid)
	if err != nil {
		return nil, err
	}

	claims, err := Verify(token, pub)
	if err != nil {
		return nil, err
	}

	if v.issuer != "" && claims.Iss != v.issuer {
		return nil, fmt.Errorf("%w: iss mismatch", ErrInvalidToken)
	}

	if v.audience != "" && claims.Aud != v.audience {
		return nil, fmt.Errorf("%w: aud mismatch", ErrInvalidToken)
	}

	if v.revoker != nil && v.revoker.IsRevoked(ctx, claims.Jti) {
		return nil, fmt.Errorf("%w: token is revoked", ErrInvalidToken)
	}

	return claims, nil
}
