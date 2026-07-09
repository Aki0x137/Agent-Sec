package cli

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"
)

func main() {
	if err := rootCmd.Execute(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

var rootCmd = &cobra.Command{
	Use:   "agentsec",
	Short: "AgentSec Platform CLI",
	Long:  "Register agents, inspect permissions, review audit logs, and manage HITL approvals.",
}

func init() {
	rootCmd.AddCommand(
		agentRegisterCmd,
		auditCmd,
		hitlApproveCmd,
	)
}

var agentRegisterCmd = &cobra.Command{
	Use:   "agent register",
	Short: "Register an agent from a manifest file",
	RunE: func(_ *cobra.Command, _ []string) error {
		return fmt.Errorf("not implemented")
	},
}

var auditCmd = &cobra.Command{
	Use:   "audit",
	Short: "View audit trail for an agent",
	RunE: func(_ *cobra.Command, _ []string) error {
		return fmt.Errorf("not implemented")
	},
}

var hitlApproveCmd = &cobra.Command{
	Use:   "hitl approve",
	Short: "Approve a pending HITL request",
	RunE: func(_ *cobra.Command, _ []string) error {
		return fmt.Errorf("not implemented")
	},
}
