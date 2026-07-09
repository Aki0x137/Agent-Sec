package auth

import (
	"context"
	"crypto/rsa"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"math/big"
	"net/http"
	"sync"
	"time"
)

type JWKSFetcher struct {
	url       string
	client    *http.Client
	mu        sync.RWMutex
	keys      map[string]*rsa.PublicKey
	expiresAt time.Time
}

// NewJWKSFetcher creates a fetcher for given JWKS URL.
func NewJWKSFetcher(url string) *JWKSFetcher {
	return &JWKSFetcher{
		url: url,
		client: &http.Client{
			Timeout: 5 * time.Second,
		},
		keys: make(map[string]*rsa.PublicKey),
	}
}

// PublicKey returns the RSA key for kid, refereshing the cache when stale.
func (f *JWKSFetcher) PublicKey(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	f.mu.RLock()
	if time.Now().Before(f.expiresAt) {
		if k, ok := f.keys[kid]; ok {
			f.mu.RUnlock()
			return k, nil
		}
	}
	f.mu.RUnlock()

	if err := f.refresh(ctx); err != nil {
		return nil, err
	}
	f.mu.RLock()
	defer f.mu.RUnlock()
	if k, ok := f.keys[kid]; ok {
		return k, nil
	}
	return nil, fmt.Errorf("key %q not found in JWKS", kid)
}

func (f *JWKSFetcher) refresh(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, f.url, nil)
	if err != nil {
		return err
	}
	resp, err := f.client.Do(req)
	if err != nil {
		return fmt.Errorf("Fetch JWKS: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("Fetch JWKS: Status %d", resp.StatusCode)
	}

	var doc JWKSDocument
	if err := json.NewDecoder(resp.Body).Decode(&doc); err != nil {
		return fmt.Errorf("Decode JWKS: %w", err)
	}

	keys := make(map[string]*rsa.PublicKey)
	for _, jwk := range doc.Keys {
		pub, err := jskToRSA(jwk)
		if err != nil {
			return err
		}
		keys[jwk.Kid] = pub
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	f.keys = keys
	f.expiresAt = time.Now().Add(time.Minute * 10)
	return nil
}

func jskToRSA(jwk JWK) (*rsa.PublicKey, error) {
	nBytes, err := decodeBase64URL(jwk.N)
	if err != nil {
		return nil, err
	}
	eBytes, err := decodeBase64URL(jwk.E)
	if err != nil {
		return nil, err
	}
	n := new(big.Int).SetBytes(nBytes)
	e := int(new(big.Int).SetBytes(eBytes).Int64())
	return &rsa.PublicKey{N: n, E: e}, nil
}

func decodeBase64URL(s string) ([]byte, error) {
	return base64.RawURLEncoding.DecodeString(s)
}
