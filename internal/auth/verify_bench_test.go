package auth_test

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"testing"
	"time"

	"github.com/Aki0x137/Agent-Sec/internal/auth"
)

func BenchmarkJWTVerifyAndRevokeCheck(b *testing.B) {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		b.Fatalf("generate key: %v", err)
	}

	header, _ := json.Marshal(map[string]string{
		"alg": "RS256",
		"typ": "JWT",
		"kid": "bench-key",
	})
	payload, _ := json.Marshal(map[string]any{
		"sub": "agent-bench",
		"iss": "https://identity",
		"aud": "agentsec-gateway",
		"iat": time.Now().Unix(),
		"exp": time.Now().Add(1 * time.Hour).Unix(),
		"kid": "bench-key",
		"jti": "bench-jti",
	})
	signatureInput := b64url(header) + "." + b64url(payload)
	digest := sha256.Sum256([]byte(signatureInput))
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, digest[:])
	if err != nil {
		b.Fatalf("sign: %v", err)
	}
	signature := b64url(sig)
	token := signatureInput + "." + signature

	cache := auth.NewRevocationCache(1*time.Second, func(ctx context.Context) ([]string, error) {
		return []string{"other-jti"}, nil
	})
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go cache.Run(ctx)
	time.Sleep(15 * time.Millisecond)

	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		if _, err := auth.Verify(token, &key.PublicKey); err != nil {
			b.Fatal(err)
		}
		cache.IsRevoked("bench-jti")
	}
	b.StopTimer()
	cancel()
	time.Sleep(15 * time.Millisecond)
	b.ReportAllocs()
	b.ReportMetric(float64(b.N)/b.Elapsed().Seconds(), "jwt/s")
}

func b64url(data []byte) string {
	return base64.URLEncoding.EncodeToString(data)
}
