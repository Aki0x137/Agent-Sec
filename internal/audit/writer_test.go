package audit

import (
	"context"
	"log/slog"
	"testing"
	"time"

	"github.com/Aki0x137/Agent-Sec/internal/types"
)

func TestWriter(t *testing.T) {
	w := NewWriter(1, slog.Default())
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go w.Run(ctx)

	w.Enqueue(&Entry{
		TenantID:      types.TenantID("test-tenant"),
		AgentID:       types.AgentID("test-agent"),
		EventTime:     time.Now(),
		Decision:      DecisionAllow,
		EventType:     "test-event",
		ResourceID:    "test-resource",
		Reason:        "test-reason",
		PreviousHash:  "test-previous-hash",
		RowHash:       "test-row-hash",
		Target:        "test-target",
		PipelineStage: "test-pipeline-stage",
	})

	time.Sleep(10 * time.Millisecond)
}
