package audit

import (
	"time"

	"github.com/Aki0x137/Agent-Sec/internal/types"
)

// Decision records the outcome of an authorization or guardrail check.
type Decision string

const (
	DecisionAllow Decision = "ALLOW"
	DecisionDeny  Decision = "DENY"
)

// Entry is one append-only ledger row. Payload fields are metadata-only per DPDP scope.
type Entry struct {
	TenantID      types.TenantID
	AgentID       types.AgentID
	EventTime     time.Time
	Decision      Decision
	EventType     string
	ResourceID    string
	Target        string
	PipelineStage string
	Reason        string
	PreviousHash  string
	RowHash       string
}
