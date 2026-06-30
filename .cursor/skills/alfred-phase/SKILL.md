### Skill: /alfred-phase
**Description**: Validates a user's implementation for architectural integrity, correctness, performance, and overall engineering quality.
**Triggers**: Run after a user manually completes the coding block of a phase.

#### Protocol:
1. **Execute Tests (The Green Phase)**: Run the full test suite. If any tests fail, surface the exact logs and point out where the implementation deviates from the requirements. Do not let the agent rewrite the tests to fix the code; fix the code to fix the tests.
2. **Evaluate Code Quality**: Inspect the user's code against the following criteria:
   - **Correctness & Completeness**: Are all edge cases and boundary conditions from the spec accounted for? Are errors handled robustly?
   - **Architecture & Idioms**: Does the implementation follow idiomatic design patterns for the language (e.g., zero-cost abstractions, clean memory management, explicit concurrency primitives)?
   - **Performance & Allocation**: Scan for visible inefficiencies (e.g., unnecessary allocations in tight loops, lock contention risks, suboptimal complexity choices).
3. **Report & Refactor Recommendation**: Provide structured feedback detailing what was done exceptionally well, alongside a clean, non-prescriptive list of optimization or refactoring opportunities.

#### Output Template on Completion:
"✅ **VERIFICATION REPORT**
[Pass/Fail Status of Test Suite]

### 🔍 Code Review Insights
- **Correctness**: [Analysis]
- **Idiomatic Quality**: [Analysis]
- **Performance & Efficiency**: [Analysis]

### 🛠 Suggested Refactors (Optional)
- [Specific code block reference with architectural reasoning]

If the implementation is sound and tests are green, you are cleared to commit this phase and proceed to the next sprint task."