---
name: coder-codex-verifier
description: Use when implementing features with quality gates - launches planner sub-agent for design, validates plan with Codex, then coder sub-agent for implementation, with test/style/review validation throughout
---

# Coder-Codex-Verifier Engineering Loop Skill

**Note for Cursor users**: If you don't have the Task tool available, use the **cursor-codex-verifier** skill instead, which adapts this workflow using DIARY files for context preservation.

## Core Workflow Philosophy
This skill implements a 3-stage validation engineering loop with separate planning and implementation:

**Critical Efficiency Rule: Zero stdio Transfer**
- Sub-agents write directly to files using Write tool
- Sub-agents return ONLY status summaries (not content)
- Orchestrator reads files when needed (not from agent responses)
- This prevents 100k+ token transfers that waste time and tokens

- **Planner Sub-Agent** (general-purpose): Architecture and implementation plan design
- **Codex Plan Validator**: Logic, security, and architecture validation of plan
- **Coder Sub-Agent**: Implementation following validated plan
- **Codex Code Reviewer**: Bug, performance, and security review of implementation
- **Sequential Validation**: Plan → Validate → Implement → Review → Test → Style → Fix → Commit

## Commit Pattern: Save Everything

**Commit after EVERY output** - plans, code, fixes, logs.

### Setup Files (Once)
Ask user for feature ID, create:
- `PLAN_{FEATURE_ID}.md` - Initial implementation plan
- `PLAN_{FEATURE_ID}_v2.md`, `_v3.md`, etc. - Refined plans after Codex feedback
- `PLAN_{FEATURE_ID}_feedback.md` - Codex feedback on initial plan
- `PLAN_{FEATURE_ID}_v2_feedback.md`, etc. - Codex feedback on refined plans
- `CODE_REVIEW_{FEATURE_ID}_v1_feedback.md`, `_v2_feedback.md`, etc. - Codex code reviews (can iterate)
- `DIARY_{FEATURE_ID}.md` - Activity log (all agents write here)

**File naming convention:**
- Initial plan: `PLAN_{FEATURE_ID}.md`
- Refined plans: `PLAN_{FEATURE_ID}_v2.md`, `PLAN_{FEATURE_ID}_v3.md`, etc.
- Plan feedback: `PLAN_{FEATURE_ID}_feedback.md`, `PLAN_{FEATURE_ID}_v2_feedback.md`, etc.
- Code review feedback: `CODE_REVIEW_{FEATURE_ID}_v1_feedback.md`, `CODE_REVIEW_{FEATURE_ID}_v2_feedback.md`, etc.

### Commit Triggers & Methods

| When | What to Commit | How |
|------|---------------|-----|
| Planner creates plan | PLAN, DIARY | `git commit -m "[plan] Initial plan"` |
| Codex validates | PLAN_*_feedback, DIARY | `git commit -m "[validation] Codex: pass/fail"` |
| Planner revises | PLAN_v2, DIARY | `git commit -m "[plan] Revision 2"` |
| Coder implements (3-5 files) | Code files, DIARY | Haiku sub-agent for detailed commit |
| Coder implements (6+ files) | Code files, DIARY | Haiku sub-agent for detailed commit |
| Tests fail | DIARY (with failures) | `git commit -m "[test] Failed: N tests"` |
| Coder fixes tests | Fixed files, DIARY | `git commit -m "[fix] Fixed N tests"` |
| Style violations | DIARY (with violations) | `git commit -m "[style] N violations"` |
| Coder fixes style | Fixed files, DIARY | `git commit -m "[style] Fixed"` |
| Codex reviews code v1 | CODE_REVIEW_*_v1_feedback, DIARY | `git commit -m "[review] Codex v1"` |
| Coder fixes review issues | Fixed files, DIARY | Haiku if 4+ files, else direct commit |
| Codex re-reviews v2 | CODE_REVIEW_*_v2_feedback, DIARY | `git commit -m "[review] Codex v2"` |

### When to Use Haiku Sub-Agent
For commits with 3+ code files, use haiku to write detailed message:
```python
Task(subagent_type="general-purpose", model="haiku",
     prompt="Review git diff, update DIARY, commit with detailed message")
```

### Why: Protection against AI corruption, node crashes, history tracking

## Phase 1: Planning with Planner Sub-Agent

### When to Use Planning Phase
- Complex features requiring architectural decisions
- Multi-file changes affecting system design
- Unclear requirements needing exploration
- Significant code modifications

### Starting the Planner
Launch a general-purpose sub-agent (with write permissions) to create detailed implementation plan:

```python
# Use Task tool to launch planner sub-agent
Task(
    subagent_type="general-purpose",
    description="Plan feature implementation",
    prompt=f"""
    Create a detailed implementation plan for:

    [Task description here]

    CRITICAL OUTPUT PROTOCOL:
    1. Write the complete plan to: PLAN_{FEATURE_ID}.md using Write tool
    2. DO NOT echo the plan content in your response
    3. Return ONLY this summary:
       - Status: Complete
       - File: PLAN_{FEATURE_ID}.md
       - Summary: <2-3 sentence overview>
       - Key sections: <bullet list of major sections>

    Your plan should include:
    1. Architecture overview
    2. Files to create/modify with specific changes
    3. Implementation steps in order
    4. Potential issues and edge cases
    5. Testing strategy
    6. Dependencies and prerequisites

    Be specific about:
    - Exact file paths
    - Function/class signatures
    - Data structures
    - Error handling approach
    - Integration points

    Follow kanzi patterns (UV commands, design patterns from CLAUDE.md).
    """,
    model="sonnet"  # Use sonnet for complex planning
)
```

### Extract Plan and Commit
After planner completes:
1. Verify plan written to `PLAN_{FEATURE_ID}.md` (planner returns only summary - efficient!)
2. Log to `DIARY_{FEATURE_ID}.md`: "Planner created initial plan"
3. Store: `PLANNER_AGENT_ID = "task_123abc"`
4. **Commit**: `git add PLAN_* DIARY_*; git commit -m "[plan] Initial plan"`

## Codex Troubleshooting (CRITICAL)

**Codex MUST work for this skill. If it fails, STOP IMMEDIATELY.**

### Test Codex Before Starting

Before beginning any workflow, test Codex connectivity:

```bash
echo "test" | codex exec -m gpt-5.1-codex --sandbox read-only "Echo back: test"
```

If this fails, Codex is not working. DO NOT proceed with the workflow.

### Fallback Command for Codex Failures

If standard `codex exec` fails with proxy/network errors, use this fallback:

```bash
/usr/bin/env -i HOME="$HOME" PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" no_proxy='*' bash -c 'cat << '\''VALIDATION_EOF'\''
[your prompt here]
VALIDATION_EOF
' | codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only > output_file.md
```

This bypasses environment variables that may interfere with Codex connectivity.

### If Both Fail

**STOP IMMEDIATELY** and report to user:

```
❌ CRITICAL: Codex execution FAILED

Attempted:
1. Standard codex exec
2. Fallback command with clean environment

Codex MUST work for this skill to function.

Troubleshooting steps:
1. Check codex installed: which codex
2. Check API credentials: codex auth status
3. Try manual test: echo 'test' | codex exec -m gpt-5.1-codex 'echo test'
4. Check network connectivity to OpenAI

STOPPING - cannot proceed without working Codex.
```

Do NOT attempt workarounds. User must fix Codex connectivity before continuing.

### Codex Output Format

**Codex separates clean output from metadata**:
- **STDOUT**: Clean response (markdown, analysis) → redirect to file with `> output.md`
- **STDERR**: Metadata (session ID, token usage, model info) → extract session ID from here

**Patterns used in this skill**:

1. **Plan validation** (single-pass per version, no session tracking between versions):
```bash
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for logic errors..." \
  > PLAN_{FEATURE_ID}_feedback.md
```

2. **Code review with session tracking** (for potential v2, v3 iterations):
```bash
# Initial review: capture session ID
cat > /tmp/code_review_prompt.txt <<'EOF'
Review implementation for bugs, logic errors...
EOF

cat /tmp/code_review_prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt

# Store session ID for potential v2, v3
CODEX_REVIEW_SESSION=$(grep "session id:" /tmp/codex_review_stderr.txt | awk '{print $NF}')
```

3. **Code re-review** (resume session if fixes needed):
```bash
# Resume for v2 review
cat > /tmp/code_review_v2_prompt.txt <<'EOF'
Review UPDATED implementation. Were previous issues fixed?
EOF

cat /tmp/code_review_v2_prompt.txt | \
  codex resume $CODEX_REVIEW_SESSION \
  > CODE_REVIEW_{FEATURE_ID}_v2_feedback.md
```

**Why session resumption matters**:
- Codex remembers its previous feedback
- Can efficiently verify fixes
- No need to re-explain context
- Natural conversation: "I fixed X, is it better?"

## Phase 2: Plan Validation with Codex

### Determine Complexity Level
Before validation, assess plan complexity:

**Standard Complexity** (most cases):
- Single package modifications
- Clear architectural pattern
- <5 files affected
- Well-defined requirements

**Extreme Complexity** (rare):
- Multi-package changes
- Novel architectural patterns
- >10 files affected
- Complex security/performance requirements
- Distributed system coordination

### Select Codex Model by Content Type

**Key principle**: Choose model based on CONTENT being reviewed, not the stage (plan vs code).

**For code-heavy validation** (DEFAULT - most plans):
Use `gpt-5.1-codex-max` + `high` reasoning when plan involves:
- >5 files affected
- Understanding existing codebase patterns (discriminated unions, factory patterns, etc.)
- Multi-package coordination
- Dataset-specific implementations
- Reference implementations exist (kanzi-mentat, kanzi-ingest, etc.)

**For logic-only validation** (rare):
Use `gpt-5.2` + `medium` reasoning when plan is:
- Pure algorithmic problems
- Self-contained logic with no codebase dependencies
- New greenfield code with no existing patterns

**When in doubt**: Use `gpt-5.1-codex-max` + `high` (default for most kanzi work)

### Run Plan Validation

**CRITICAL for code-heavy plans**: When validation requires understanding existing codebase patterns, provide context to Codex. Without context, Codex may give confused or harmful feedback claiming valid patterns are wrong.

**Context guidance**:
- For code-heavy plans: Include references to relevant files (issue docs, reference implementations, current broken code)
- Clarify what patterns are VALID vs WRONG in the codebase
- Point Codex to specific file paths and line numbers
- Example: fisher_metadata_fix used CODEX_CONTEXT_fisher_metadata_fix.md explaining kanzi-mentat patterns

**Validation command**:

```bash
# Code-heavy plan (with context)
codex exec -m gpt-5.1-codex-max --config model_reasoning_effort="high" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md with context from CODEX_CONTEXT_{FEATURE_ID}.md (if it exists).

   Check for: logic errors, missing edge cases, architecture flaws, security concerns,
   performance implications, compatibility issues, missing error handling, incomplete specs.

   Provide specific feedback with file paths and line numbers." \
  > PLAN_{FEATURE_ID}_feedback.md

# Logic-only plan (minimal context needed)
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for logic errors, missing edge cases, architecture flaws..." \
  > PLAN_{FEATURE_ID}_feedback.md

# For subsequent revisions (v2, v3, etc.)
codex exec -m gpt-5.1-codex-max --config model_reasoning_effort="high" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}_v2.md with context from CODEX_CONTEXT_{FEATURE_ID}.md..." \
  > PLAN_{FEATURE_ID}_v2_feedback.md
```

3. Review feedback from `PLAN_{FEATURE_ID}_feedback.md` (or `_v2_feedback.md`, etc.)
4. Log to DIARY: Codex validation status, issues found, feedback summary
5. **Commit**: `git add PLAN_*_feedback.md DIARY_*; git commit -m "[validation] Codex: [pass/needs-revision]"`
6. Summarize findings to user

## Phase 3: Plan Refinement Loop

If Codex finds issues in the plan:

1. **Main Claude analyzes** Codex's concerns from feedback file
2. **Summarize to user** what needs to be fixed
3. **Resume Planner** with refinement instructions:

```python
# Read feedback from file first
feedback_content = Read(path=f"PLAN_{FEATURE_ID}_feedback.md")

Task(
    subagent_type="general-purpose",
    description="Refine implementation plan",
    resume=PLANNER_AGENT_ID,  # Resume same planner!
    prompt=f"""
    Codex identified issues in PLAN_{FEATURE_ID}.md
    
    Review the feedback from: PLAN_{FEATURE_ID}_feedback.md
    
    Create a refined plan addressing all concerns.
    
    CRITICAL OUTPUT PROTOCOL:
    1. Write the complete refined plan to: PLAN_{FEATURE_ID}_v2.md using Write tool
    2. DO NOT echo the plan content in your response
    3. Return ONLY this summary:
       - Status: Complete
       - File: PLAN_{FEATURE_ID}_v2.md
       - Summary: <2-3 sentence overview of changes>
       - Issues addressed: <count>
    
    Include:
    - Fixes for all identified issues
    - More detail on unclear areas
    - Additional edge case handling
    """,
    model="sonnet"
)
```

4. After refinement: New versioned plan file created (e.g., `PLAN_{FEATURE_ID}_v2.md`), log to DIARY
5. **Commit**: `git add PLAN_{FEATURE_ID}_v2.md DIARY_*; git commit -m "[plan] Revision 2"`
6. **Repeat Phase 2** with new version (validate `PLAN_{FEATURE_ID}_v2.md` → `PLAN_{FEATURE_ID}_v2_feedback.md`)
7. Continue until Codex approves

## Phase 4: Implementation with Coder Sub-Agent

Once plan is validated by Codex:

### Starting the Coder
Launch a **NEW** general-purpose sub-agent with validated plan:

```python
# Determine latest validated plan version (e.g., v2 if there were revisions)
# If no revisions: PLAN_{FEATURE_ID}.md
# If 1 revision: PLAN_{FEATURE_ID}_v2.md
# If 2 revisions: PLAN_{FEATURE_ID}_v3.md
latest_plan_file = f"PLAN_{FEATURE_ID}_v2.md"  # Adjust based on actual version

# Launch NEW coder sub-agent (separate from planner)
Task(
    subagent_type="general-purpose",
    description="Implement feature",
    prompt=f"""
    Implement the VALIDATED implementation plan from: {latest_plan_file}
    
    Read the full plan from that file.

    Requirements:
    - Follow the plan exactly
    - Follow kanzi patterns (UV commands: uv run)
    - Follow existing code style
    - Write tests for new functionality
    - Update documentation if needed

    CRITICAL OUTPUT PROTOCOL:
    After implementation, return ONLY:
    1. Status: Complete
    2. Modified files: [list paths only, no content]
    3. Summary: <2-3 sentences>
    4. Deviations: <if any, with justification>
    
    DO NOT include file contents in your response. Files are already written.
    """,
    model="sonnet"  # Use sonnet for complex implementation
)
```

### Extract Files and Commit
After coder completes:
1. Extract modified files from summary → `MODIFIED_FILES = [file1.py, ...]`
   (Coder returns only file paths, not contents - efficient!)
2. Store agent ID: `CODER_AGENT_ID = "task_456def"`
3. **Commit with haiku**: Launch haiku sub-agent to review diff, update DIARY, create detailed commit

## Phase 5: Codex Code Review (Verifier)

After coder implements, **IMMEDIATELY send to Codex for code review** (before tests):

**Why review before tests?** If the logic is fundamentally flawed, there's no point running tests that will fail. Codex catches architectural and logic issues first.

### Select Codex Model for Code Review

**Use SAME model and reasoning effort as plan validation** (consistency principle).

**For code-heavy implementation** (DEFAULT - most implementations):
Use `gpt-5.1-codex-max` + `high` reasoning (same as plan validation)

**For logic-only implementation** (rare):
Use `gpt-5.2` + `medium` reasoning (pure algorithms, no codebase patterns)

**Default**: Use `gpt-5.1-codex-max` + `high` (matches code-heavy plan validation)

### Run Code Review

**Use direct prompt with file reference (plan already in file):**

```bash
# Determine latest plan version (the one that was validated and implemented)
# e.g., if final validated plan was v2: PLAN_{FEATURE_ID}_v2.md

# Create review prompt
cat > /tmp/code_review_v1_prompt.txt <<EOF
Review this implementation for bugs, logic errors, performance issues, security vulnerabilities, best practices violations, code quality concerns, edge cases not handled, and correctness vs original plan in PLAN_{FEATURE_ID}_v2.md.

Files modified: [list files from MODIFIED_FILES]

Review ALL changes across all modified files together. Verify implementation matches the validated plan. Provide specific feedback with file paths and line numbers where possible.
EOF

# Code-heavy (DEFAULT): gpt-5.1-codex-max + high
# Execute: stdout -> file, stderr -> capture session ID for potential v2, v3
cat /tmp/code_review_v1_prompt.txt | \
  codex exec -m gpt-5.1-codex-max --config model_reasoning_effort="high" --sandbox read-only \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt

# Store session ID for potential re-reviews after fixes
CODEX_REVIEW_SESSION=$(grep "session id:" /tmp/codex_review_stderr.txt | awk '{print $NF}')
```

2. Review feedback from `CODE_REVIEW_{FEATURE_ID}_v1_feedback.md`
3. Log to DIARY with session ID: `CODEX_REVIEW_SESSION={session_id}`
4. **Commit**: `git add CODE_REVIEW_*_v1_feedback.md DIARY_*; git commit -m "[review] Codex v1"`
5. Summarize findings to user

**Note**: Codex reviews ALL changes together against original plan

## Phase 6: Test Execution (Kanzi Pattern)

After Codex code review passes, **run tests** using kanzi-ci MCP tool:

```python
# Use the mcp__kanzi-ci__run_tests_with_retry tool
# This automatically retries flaky tests and provides detailed failure info

# For repo-wide tests
mcp__kanzi-ci__run_tests_with_retry(
    test_commands=["uv run pytest -q"],
    max_retries=3
)

# For package-specific tests (if working on specific package)
mcp__kanzi-ci__run_tests_with_retry(
    test_commands=["uv run --package kanzi-utils pytest -q"],
    max_retries=3
)
```

**If tests fail:**
1. Log failures to DIARY, **commit**: `git commit -m "[test] Failed: N tests"`
2. Main Claude creates fix plan
3. Resume coder with fix instructions
4. After fixes, **commit**: `git commit -m "[fix] Fixed N tests"`
5. Repeat until tests pass

## Phase 7: Style Compliance Check (Kanzi Pattern)

After tests pass, **verify style compliance** using kanzi-check MCP tools:

```python
# Check all modified files in current work
mcp__kanzi-check__lint_work_style(
    include_staged=True,
    include_modified=True,
    include_untracked=True
)

# For each modified file with violations, get detailed info
for file_path in MODIFIED_FILES:
    mcp__kanzi-check__lint_file_style(file_path=file_path)
```

**If style violations found:**
1. Log to DIARY, **commit**: `git commit -m "[style] N violations"`
2. Main Claude creates fix plan
3. Resume coder with fix instructions
4. After fixes, **commit**: `git commit -m "[style] Fixed"`
5. Repeat until compliance passes

## Phase 8: Main Review & Decision

After Codex review, tests, and style checks all pass:

1. **Read all modified files** using Read tool:
```python
for file_path in MODIFIED_FILES:
    Read(file_path=file_path)
```

2. Main Claude (you) analyzes:
   - Codex's review findings from `CODE_REVIEW_{FEATURE_ID}_feedback.md`
   - Test results (all passing)
   - Style compliance (all clean)
   - The actual implementation
   - Conformance to original plan
   - Architectural soundness

3. Provide assessment:
   - Verify if it matches validated plan
   - Confirm Codex's findings are valid
   - Identify any additional concerns
   - Make final decisions

4. **Decision Point:**
   - **If issues found:** Go to Phase 9 (Fix Loop)
   - **If all good:** Go to Phase 10 (Complete)

## Phase 9: Fix Loop (When Issues Found)

If issues are found (by Codex, tests, or style):

1. **Main Claude creates** a detailed fix plan based on:
   - Codex's code review findings from `CODE_REVIEW_{FEATURE_ID}_feedback.md`
   - Test failures
   - Style violations
   - Your own review insights

2. **Resume the coder sub-agent** with fixes:
```python
# Read code review feedback if it exists
code_review_feedback_file = f"CODE_REVIEW_{FEATURE_ID}_feedback.md"

Task(
    subagent_type="general-purpose",
    description="Fix issues",
    resume=CODER_AGENT_ID,  # Resume the same coder agent!
    prompt=f"""
    Fix these issues:

    Issues from Codex code review: Read from {code_review_feedback_file}
    Issues from tests: [list with file:line]
    Issues from style check: [list with file:line]
    Issues from main review: [list]

    CRITICAL OUTPUT PROTOCOL:
    After fixing, return ONLY:
    1. Status: Complete
    2. Files fixed: [list paths only, no content]
    3. Issues addressed: <count>
    4. Summary: <1-2 sentences per issue>

    DO NOT include file contents or diffs in your response.
    """,
    model="sonnet"
)
```

3. After fixes, **commit**: Use haiku if 4+ files, else direct commit
4. **Re-run Codex review (v2)** using session resumption:

```bash
# Create v2 review prompt
cat > /tmp/code_review_v2_prompt.txt <<EOF
Review the UPDATED implementation. I've addressed the issues from your previous review.

Please check:
1. Were the previous issues fixed correctly?
2. Are there any new issues introduced?
3. Any remaining concerns?

Files modified: [list files from MODIFIED_FILES]
EOF

# Resume session: Codex remembers v1 context
cat /tmp/code_review_v2_prompt.txt | \
  codex resume $CODEX_REVIEW_SESSION \
  > CODE_REVIEW_{FEATURE_ID}_v2_feedback.md
```

5. **Commit v2 review**: `git add CODE_REVIEW_*_v2_feedback.md DIARY_*; git commit -m "[review] Codex v2"`
6. **Repeat Phase 6** (test execution) - ensure tests still pass
7. **Repeat Phase 7** (style compliance) - ensure style still clean
8. Continue fix → review → test → style loop until all validations pass

**Note**: Always resume same coder agent for context!

## Phase 10: Complete

**All work committed throughout workflow** (plan, code, fixes, logs).

Review git log to see commit history:
```bash
git log --oneline | head -20
```

**Next steps** (ask user):
- Push to remote: `git push`
- Create PR: Use GitHub CLI or web interface
- Clean up: Keep or delete PLAN/DIARY files

## The Perfect Loop

```
1. Plan (Planner) → write PLAN_{FEATURE_ID}.md → commit
   ↓
2. Validate (Codex) → PLAN_{FEATURE_ID}_feedback.md → commit
   ↓ if issues → refine → PLAN_{FEATURE_ID}_v2.md → commit → repeat
3. Implement (Coder) → commit code with haiku
   ↓
4. Review v1 (Codex) → CODE_REVIEW_{FEATURE_ID}_v1_feedback.md → commit
   ↓                   (capture CODEX_REVIEW_SESSION for v2, v3)
   ↓                   (verify logic BEFORE running tests)
5. Tests (kanzi-ci) → commit DIARY if failures → fix → commit → repeat
   ↓
6. Style (kanzi-check) → commit DIARY if violations → fix → commit → repeat
   ↓
7. Review (Main Claude) → architectural check
   ↓
8. Issues? → fix → commit → back to step 4 (Codex review v2) → tests → style
   ↓                                                      ↓
   ↓                          Review v2 (Codex resume) → CODE_REVIEW_v2_feedback.md → commit
   ↓                                                      ↓
   ↓                          Still issues? → fix → v3 (max 3 iterations)
   ↓
9. All passed? → Done! (everything already committed) ✅
```

## Agent Management Best Practices

### Critical: Agent ID Tracking

**Two separate agents - DO NOT confuse them:**

1. **PLANNER_AGENT_ID**: For planning and plan refinement
   - Launch once at start for plan creation
   - Resume only for plan refinement (Phase 3)
   - NOT used for implementation or fixes

2. **CODER_AGENT_ID**: For implementation and fixes
   - Launch once after plan validated
   - Resume for all implementation fixes (Phase 9)
   - NOT used for planning

### Why Separate Agents?

- **Planning context** vs **implementation context** are different
- Planner focuses on architecture, coder focuses on code
- Prevents context confusion between design and implementation
- Cleaner agent history and better responses

### Why Resume the Same Agent?

- **Context preservation**: Agent remembers all previous work
- **Efficient fixes**: Agent understands what it did wrong
- **Consistent style**: Same agent maintains consistent patterns
- **Faster iteration**: No need to re-explain the task

### When to Start New Agent?

- **Planner**: Only when beginning completely new, unrelated feature
- **Coder**: Only when starting implementation (after plan validated)
- **Never** for fixes or iterations on current work

## Recovery Patterns

### When Codex finds plan issues (Phase 2):
1. Main Claude analyzes Codex's concerns from feedback file
2. Summarize issues to user
3. Resume planner sub-agent with refinement instructions (write to `PLAN_{FEATURE_ID}_v2.md`)
4. After refinement, re-validate with Codex (write to `PLAN_{FEATURE_ID}_v2_feedback.md`)
5. Repeat until Codex approves

### When Codex finds code issues (Phase 5):
1. Review Codex's findings from `CODE_REVIEW_{FEATURE_ID}_feedback.md` (main Claude)
2. Create detailed fix plan (main Claude)
3. Resume coder with fixes
4. After fixes, back to Phase 5 (Codex re-review)
5. Repeat until Codex approves

### When tests fail (Phase 6):
1. Analyze test failures (main Claude)
2. Create detailed fix plan (main Claude)
3. Resume coder with fixes
4. After fixes, back to Phase 5 (Codex re-review first)
5. Then re-run tests
6. Repeat until tests pass

### When style violations found (Phase 7):
1. Analyze violations (main Claude)
2. Create fix plan with specific line numbers (main Claude)
3. Resume coder with fixes
4. After fixes, back to Phase 5 (Codex re-review first)
5. Then re-run tests and style checks
6. Repeat until compliance passes

## Model Selection Guide

### Planner Sub-Agent
- **sonnet** (default): Complex architectural planning
- **opus**: Extremely complex multi-package designs

### Coder Sub-Agent
- **sonnet** (default): Complex implementation tasks
- **opus**: Very complex architectural changes
- **haiku**: Simple fixes, trivial tasks, commits

### Codex Validator (Plan + Code Review)

**Model selection by content type** (not by stage):
- **Code-heavy** (>5 files, codebase patterns, multi-package): `gpt-5.1-codex-max` + `high` (DEFAULT)
- **Logic-only** (pure algorithms, no codebase patterns): `gpt-5.2` + `medium` (rare)
- **Default when in doubt**: `gpt-5.1-codex-max` + `high`

**Consistency principle**: Use same model for plan validation and code review

## Best Practices

- **Always validate plans with Codex** before implementation
- **Use high reasoning** for extremely complex plans (ask user first)
- **Always run Codex code review FIRST** after implementation (before tests)
- **Never run tests before Codex review** - catch logic flaws before wasting time on tests
- **Always validate with tests** after Codex approves the logic
- **Never skip style compliance check** (kanzi pattern)
- **Always resume correct agent** (planner for plan, coder for code)
- **Maintain clear separation** between planning and implementation
- **Document who did what** for context
- **Use same Codex model** throughout (consistency)
- **Use file-based approach** for plans and feedback (not heredoc)
- **Version plan files** (v2, v3, etc.) for each refinement iteration
- **Kanzi Patterns**:
  - Always use UV commands: `uv run pytest`, `uv run python`, etc.
  - Use kanzi-check MCP tools for style compliance
  - Use kanzi-ci MCP tools for test execution with retry
  - Follow kanzi git commit format with co-author

## Command Reference

| Phase | Who | Tool/Command | Purpose |
|-------|-----|--------------|---------|
| 1. Plan | Planner Sub-Agent | `Task(subagent_type="general-purpose", model="sonnet")` | Create implementation plan → file |
| 2. Validate plan | Codex | `codex exec ... > PLAN_*_feedback.md` | Validate logic/architecture → file |
| 3. Refine plan | Planner Sub-Agent | `Task(resume=PLANNER_AGENT_ID)` | Fix plan issues → versioned file |
| 4. Implement | Coder Sub-Agent | `Task(subagent_type="general-purpose", model="sonnet")` | Implement validated plan |
| 5. Review code v1 | Codex | `codex exec ... > CODE_REVIEW_*_v1_feedback.md` (capture session ID) | Review for bugs/quality → file (BEFORE tests) |
| 6. Test | Main (you) | `mcp__kanzi-ci__run_tests_with_retry()` | Run tests with retry |
| 7. Style | Main (you) | `lint_work_style()` + `lint_file_style()` | Verify style compliance |
| 8. Final review | Main (you) | Read tool + analysis | Final assessment |
| 9. Fix | Coder Sub-Agent | `Task(resume=CODER_AGENT_ID)` | Apply fixes in same context |
| 10. Re-review v2 | Codex | `codex resume $SESSION > CODE_REVIEW_*_v2_feedback.md` | Verify fixes → file |
| 11. Commit | Coder or Main | Task with haiku OR Bash directly | Create commit (kanzi format) |

## Error Handling

1. Monitor sub-agent output for errors
2. Extract plan filename from planner summary (content is in file, not response)
3. Extract modified files list from coder summary (content is in files, not response)
4. Summarize results after each phase
5. Ask for user direction via `AskUserQuestion` if:
   - Significant architectural changes needed beyond plan
   - Multiple packages will be affected
   - Breaking changes are required
6. Always create detailed fix plan before resuming coder

## When to Use This Skill

✅ **Use when:**
- Implementing new features (especially complex ones)
- Fixing complex bugs requiring architectural understanding
- Making significant code changes
- Need quality assurance (plan validation + tests + style + review)
- Want automated verification loop with upfront validation

❌ **Don't use when:**
- Simple one-line fixes (too much overhead)
- Just reading/exploring code
- User wants to write code themselves
- Pure research/analysis tasks
- Time-critical hotfixes (use simpler workflow)

## Example Usage

```python
FEATURE_ID = "auth_jwt"  # Ask user for this

# 1. Launch planner to create PLAN_auth_jwt.md
planner_response = Task(
    subagent_type="general-purpose",
    description="Plan authentication system",
    prompt=f"""Create detailed plan for JWT authentication.
    
    Write to PLAN_{FEATURE_ID}.md and return ONLY a brief summary (not the full plan content).""",
    model="sonnet"
)

# 2. Extract agent ID
PLANNER_AGENT_ID = planner_response.agent_id

# 3. Validate plan with Codex
# Use gpt-5.1-codex-max + high for code-heavy (DEFAULT), gpt-5.2 + medium for logic-only
Shell(f"""
codex exec -m gpt-5.1-codex-max --config model_reasoning_effort="high" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md with context from CODEX_CONTEXT_{FEATURE_ID}.md (if exists).
   Check for logic errors, architecture flaws, security concerns, incomplete specifications.
   Provide specific feedback with file paths and line numbers." \
  > PLAN_{FEATURE_ID}_feedback.md
""")

# 4. If issues found in feedback file, refine plan
feedback = Read(path=f"PLAN_{FEATURE_ID}_feedback.md")
Task(
    resume=PLANNER_AGENT_ID,
    prompt=f"""Review feedback from PLAN_{FEATURE_ID}_feedback.md and write refined plan to PLAN_{FEATURE_ID}_v2.md
    
    Return ONLY a brief summary, not the full plan content.""",
    model="sonnet"
)
# Then re-validate: PLAN_{FEATURE_ID}_v2.md → PLAN_{FEATURE_ID}_v2_feedback.md

# 5. Launch coder with validated plan (file reference)
latest_plan = f"PLAN_{FEATURE_ID}_v2.md"  # Or v1 if no revisions
coder_response = Task(
    subagent_type="general-purpose",
    description="Implement authentication",
    prompt=f"""Implement the validated plan from {latest_plan}
    
    Return ONLY: status, modified files list, and brief summary. Do not echo file contents.""",
    model="sonnet"
)

# 6. Extract info
CODER_AGENT_ID = coder_response.agent_id
MODIFIED_FILES = [...extracted from response...]

# 7. Codex code review FIRST (use SAME model as plan validation for consistency)
# This example uses gpt-5.1-codex-max + high (matching plan validation above)
Shell(f"""
codex exec -m gpt-5.1-codex-max --config model_reasoning_effort="high" --sandbox read-only \
  "Review implementation against {latest_plan}. Files modified: {' '.join(MODIFIED_FILES)}.
   Check for bugs, security issues, performance problems, correctness vs plan." \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt
""")

# Store session ID for potential v2, v3 reviews
CODEX_REVIEW_SESSION = extract_session_id_from("/tmp/codex_review_stderr.txt")

# 8. Run tests (only after Codex approves logic)
mcp__kanzi-ci__run_tests_with_retry(
    test_commands=["uv run pytest -q"],
    max_retries=3
)

# 9. Check style
mcp__kanzi-check__lint_work_style()

# 10. If issues found, resume coder:
Task(
    subagent_type="general-purpose",
    resume=CODER_AGENT_ID,
    description="Fix issues",
    prompt=f"""Fix issues from CODE_REVIEW_{FEATURE_ID}_feedback.md
    
    Return ONLY: status, files fixed, and brief summary. Do not echo file contents.""",
    model="sonnet"
)
```

## Complexity Assessment Guide

### Use Standard Validation (gpt-5.2 medium)
- Single package changes
- Clear requirements
- <5 files affected
- Well-understood patterns
- Incremental feature additions

### Use Extreme Validation (gpt-5.2 high)
- Multi-package coordination
- Novel architectural patterns
- >10 files affected
- Security-critical changes
- Performance-critical paths
- Distributed system coordination
- Breaking API changes
- Complex state management

**When in doubt, ask user via AskUserQuestion!**

This creates a triple-validation, self-correcting engineering system where:
- **Planner Sub-Agent**: All architectural and implementation planning (writes to files)
- **Codex Plan Validator**: Logic and architecture validation before coding (reads from files, writes feedback to files)
- **Coder Sub-Agent**: All implementation work (launch once, resume for fixes)
- **Codex Code Reviewer**: Code quality verification against plan (reads from files, writes feedback to files)
- **Main Claude (you)**: Orchestration, analysis, and final decision-making
- **Kanzi Tools**: Test execution and style compliance verification
