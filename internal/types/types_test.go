package types

import "testing"

func TestRiskTierConstants(t *testing.T) {
	if RiskLow != "LOW" || RiskCritical != "CRITICAL" {
		t.Fatal("RiskTier constants are not correct")
	}
}
