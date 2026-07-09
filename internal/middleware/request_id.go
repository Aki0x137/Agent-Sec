package middleware

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"net/http"
)

type requestIdDKey struct{}

// RequestIDFromContext returns the correlation ID attached to the request context.
func RequestIDFromContext(ctx context.Context) string {
	if v, ok := ctx.Value(requestIdDKey{}).(string); ok {
		return v
	}
	return ""
}

// RequestID ensures every request has an X-Request-ID (generated if absent).
func RequestID(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		id := r.Header.Get("X-Request-ID")
		if id == "" {
			id = newRequestId()
		}
		w.Header().Set("X-Request-ID", id)
		ctx := context.WithValue(r.Context(), requestIdDKey{}, id)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func newRequestId() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}
