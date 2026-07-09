package auth

import (
	"context"
	"crypto/rsa"
	"crypto/x509"
	"encoding/base64"
	"fmt"
	"math/big"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/kms"
)

// JSK represents a single JSON Web Key(RSA public key).
type JWK struct {
	Kty string `json:"kty"`
	Kid string `json:"kid"`
	Use string `json:"use"`
	Alg string `json:"alg"`
	N   string `json:"n"`
	E   string `json:"e"`
}

// JWKSDocument is the full JWKS response body.
type JWKSDocument struct {
	Keys []JWK `json:"keys"`
}

// BuildJWKS fetches the RSA public key from KMS and returns a JWKSDocument.
func BuildJWKS(ctx context.Context, client *kms.Client, keyID string) (*JWKSDocument, error) {
	resp, err := client.GetPublicKey(ctx, &kms.GetPublicKeyInput{
		KeyId: aws.String(keyID),
	})
	if err != nil {
		return nil, fmt.Errorf("kms GetPublicKey: %w", err)
	}

	pub, err := x509.ParsePKIXPublicKey(resp.PublicKey)
	if err != nil {
		return nil, fmt.Errorf("parse public key: %w", err)
	}
	rsaPub, ok := pub.(*rsa.PublicKey)
	if !ok {
		return nil, fmt.Errorf("public key is not an RSA key")
	}

	nBytes := rsaPub.N.Bytes()
	eBytes := big.NewInt(int64(rsaPub.E)).Bytes()

	jwk := JWK{
		Kty: "RSA",
		Kid: keyID,
		Use: "sig",
		Alg: "RS256",
		N:   base64.RawURLEncoding.EncodeToString(nBytes),
		E:   base64.RawURLEncoding.EncodeToString(eBytes),
	}
	return &JWKSDocument{Keys: []JWK{jwk}}, nil
}
