### Skill: /riddler-tdd
tdd
**Description**: Prepares a worktree phase by building structural skeletons and comprehensive tests. Enforces Red-phase TDD.
**Triggers**: Run immediately after `/speckit.tasks` or when initializing an implementation phase.

#### Protocol:
1. **Analyze Requirements**: Read the current phase specification, user PRD, or task list. Identify core types, interfaces, structural layouts, and invariants.
2. **Scaffold Structure**: Create all necessary directories, module trees, packages, and files. 
   - Define all structs, types, interfaces, or traits with complete documentation.
   - **CRITICAL**: Do not write inner functional or business logic. Use `todo!()` for Rust, `panic("not implemented")` for Go, or appropriate zero-value returns with explicit comments. Keep modules fully compilable.
3. **Write the Test Suite**: Write comprehensive tests (focusing on integration and behavioral boundaries rather than fragile unit-level mocks) to map out all success states, error conditions, and edge cases specified in the phase.
4. **Verify the Red Phase**: Execute the local test runner (e.g., `cargo test`, `go test ./...`). Verify that the codebase compiles but the new tests **fail definitively** due to the missing implementations.
5. **Handoff**: Print out a summary of the scaffolded files, the failing test cases, and explicitly prompt the user to take over the worktree.

#### Output Template on Completion:
"🛑 **RED PHASE COMPLETE** 
The skeleton and test suites have been constructed. 

**Scaffolded:**
- `path/to/file` (Interfaces & Types)
- `path/to/test_file` (Tests verification)

**Failing Behaviors:**
[List of tests currently hitting todo/panic]

The board is set. Please implement the inner functional logic to turn these tests green. Run `/validate-phase` when you are ready for verification."