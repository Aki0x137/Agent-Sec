package agentsec

import (
	"context"
	"fmt"
	"net/http"
	"time"
)

// Clinet calls AgentSec REST endpoints from agent runtimes and tooling
type Client struct {
	baseURL    string
	httpClient *http.Client
}

// NewClient creates a client for the given AgentSec Gateway base URL.
func NewClient(baseURL string) *Client {
	return &Client{
		baseURL: baseURL,
		httpClient: &http.Client{
			Timeout: 10 * time.Second,
		},
	}
}

// Health checks Gateway availability.
func (c *Client) Health(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.baseURL+"/health", nil)
	if err != nil {
		return err
	}
	resp, err := c.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("agentsec health: unexpected status: %d", resp.StatusCode)
	}
	return nil
}
