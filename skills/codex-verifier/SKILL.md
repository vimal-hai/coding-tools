---
name: codex-verifier
description: Streamlined implementation with Codex validation - single-pass plan verification, iterative code refinement with test/style/review validation
---

# Codex-Verifier: Streamlined Implementation Skill

**Use this when**: You need quick implementation with quality validation but don't need heavy planning iteration.

**Use coder-codex-verifier instead when**: Complex multi-package changes requiring extensive planning iteration.

## Core Workflow Philosophy

**Streamlined validation with one-shot planning:**

**Critical Efficiency Rule: Zero stdio Transfer**
- Sub-agents write directly to files using Write tool
- Sub-agents return ONLY status summaries (not content)
- Orchestrator reads files when needed (not from agent responses)
- This prevents 100k+ token transfers that waste time and tokens

- **Planner Sub-Agent** (general-purpose): Quick implementation plan design (≤500 lines)
- **Codex Plan Validator**: Single-pass validation (no iteration on plan)
- **Coder Sub-Agent**: Implementation following plan
- **Codex Code Reviewer**: Iterative code review and refinement
- **Validation Loop**: Plan → Validate once → Implement → Review → Test → Style → Fix → Re-verify (loop until clean)

## Commit Pattern: Save Everything

**Commit after EVERY output** - plans, code, fixes, logs.

### Setup Files (Once)
Ask user for feature ID, create:
- `PLAN_{FEATURE_ID}.md` - Implementation plan (ONE version only, ≤500 lines)
- `PLAN_{FEATURE_ID}_feedback.md` - Codex feedback on plan (single pass)
- `CODE_REVIEW_{FEATURE_ID}_v1_feedback.md`, `_v2_feedback.md`, etc. - Codex code reviews (can iterate)
- `DIARY_{FEATURE_ID}.md` - Activity log (all agents write here)

### Commit Triggers & Methods

| When | What to Commit | How |
|------|---------------|-----|
| Planner creates plan | PLAN, DIARY | `git commit -m "[plan] Initial plan"` |
| Codex validates plan | PLAN_feedback, DIARY | `git commit -m "[validation] Codex: feedback"` |
| Coder implements | Code files, DIARY | Haiku sub-agent for detailed commit |
| Tests fail | DIARY (with failures) | `git commit -m "[test] Failed: N tests"` |
| Coder fixes tests | Fixed files, DIARY | `git commit -m "[fix] Fixed N tests"` |
| Style violations | DIARY (with violations) | `git commit -m "[style] N violations"` |
| Coder fixes style | Fixed files, DIARY | `git commit -m "[style] Fixed"` |
| Codex reviews code | CODE_REVIEW_v1_feedback, DIARY | `git commit -m "[review] Codex v1"` |
| Coder fixes review | Fixed files, DIARY | Haiku if 4+ files, else direct commit |
| Codex re-reviews | CODE_REVIEW_v2_feedback, DIARY | `git commit -m "[review] Codex v2"` |

### When to Use Haiku Sub-Agent
For commits with 3+ code files, use haiku to write detailed message:
```python
Task(subagent_type="general-purpose", model="haiku",
     prompt="Review git diff, update DIARY, commit with detailed message")
```

## Codex Troubleshooting (CRITICAL)

**Codex MUST work for this skill. If it fails, STOP IMMEDIATELY.**

### Test Codex Before Starting

```bash
echo "test" | codex exec -m gpt-5.1-codex --sandbox read-only "Echo back: test"
```

If this fails, Codex is not working. DO NOT proceed with the workflow.

### Fallback Command for Codex Failures

```bash
/usr/bin/env -i HOME="$HOME" PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" no_proxy='*' bash -c 'cat << '\''VALIDATION_EOF'\''
[your prompt here]
VALIDATION_EOF
' | codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only > output_file.md
```

### If Both Fail

**STOP IMMEDIATELY** and report to user - Codex MUST work for this skill to function.

### Codex Output Format

**Codex separates clean output from metadata**:
- **STDOUT**: Clean response (markdown, analysis) → redirect to file with `> output.md`
- **STDERR**: Metadata (session ID, token usage, model info) → extract session ID from here

**Patterns used in this skill**:

1. **Plan validation** (single-pass, no session tracking needed):
```bash
codex exec -m gpt-5.2 --config model_reasoning_effort="high" --sandbox read-only \
  "Your prompt here" \
  > PLAN_{FEATURE_ID}_feedback.md
```

2. **Code review v1** (capture session ID for future iterations):
```bash
# Create prompt file
cat > /tmp/code_review_prompt.txt <<'EOF'
Review this implementation for bugs, logic errors, performance issues...
EOF

# Execute: stdout -> file, stderr -> capture session ID
codex exec -m gpt-5.2 --config model_reasoning_effort="high" --sandbox read-only \
  < /tmp/code_review_prompt.txt \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt

# Extract and store session ID for v2, v3 iterations
CODEX_REVIEW_SESSION=$(grep "session id:" /tmp/codex_review_stderr.txt | awk '{print $NF}')
```

3. **Code review v2, v3** (resume session for efficiency):
```bash
# Create next review prompt
cat > /tmp/code_review_v2_prompt.txt <<'EOF'
Review the UPDATED implementation. Previous issues should be fixed. Check:
1. Were previous issues addressed correctly?
2. Are there any new issues introduced?
3. Any remaining concerns?
EOF

# Resume session: stdout -> file
codex resume $CODEX_REVIEW_SESSION \
  < /tmp/code_review_v2_prompt.txt \
  > CODE_REVIEW_{FEATURE_ID}_v2_feedback.md
```

**Why session resumption for code reviews**:
- Codex remembers what it said in v1
- Can efficiently verify if fixes addressed the issues
- No need to re-explain full context
- Faster iterations through the verification loop

## Phase 0: Pre-Planning Checks (CRITICAL)

**Before launching the planner, STOP and verify:**

### Do you already have a detailed specification?

If you have existing specifications (from previous analysis, upstream patches, design docs, etc.), **DO NOT** launch a planner to recreate it.

**Critical steps when you have an existing spec:**

1. **Copy spec INTO repo root** (e.g., `DESIGN_{FEATURE_ID}.md`)
   - Sub-agents can ONLY access files in the repo
   - ✅ Repo files: `DESIGN_r2.md`, `packages/*/src/*.py`
   - ❌ Outside repo: `/Users/username/.claude/plans/`, `~/Documents/`

2. **Choose your path:**
   - **Option A (BEST)**: Skip planner entirely, implement directly from spec
   - **Option B**: Planner reformats spec (give EXPLICIT read instruction)

3. **If using planner to reformat:**
   - Sub-agents will NOT automatically read files you mention
   - You MUST give explicit "READ file X using Read tool" instructions

**Examples:**

```python
# BAD - Planner will recreate from scratch and likely misunderstand
Task(prompt="Create plan for R2 storage. Reference: /path/to/existing/spec.md")

# BAD - Planner won't read file you mention
Task(prompt="Use the design in DESIGN_r2.md as reference")

# GOOD - Explicit read instruction after copying spec to repo
# 1. First copy spec to repo
Write(file_path="DESIGN_r2.md", content=existing_spec_content)

# 2. Then tell planner to READ it explicitly
Task(prompt="""
STEP 1: Use Read tool to read DESIGN_r2.md in repo root
STEP 2: Extract sections 1-3 which specify exact code changes
STEP 3: Create brief implementation checklist following those changes
STEP 4: DO NOT invent new architecture - this is applying existing design
Write to PLAN_{FEATURE_ID}.md
""")

# BEST - Skip planner entirely, implement directly
Task(prompt="""
Use Read tool to read DESIGN_r2.md in repo root.
Implement the exact changes specified in sections 1-3.
""")
```

### Is planning even necessary?

**Skip the planner entirely if:**
- Applying an existing patch/spec (just implement it)
- Requirements are crystal clear with exact file paths and changes
- Task is <3 files with obvious changes
- You already analyzed the changes and know exactly what to do

**Use the planner only when:**
- Requirements are vague and need architectural design
- Novel feature requiring exploration of trade-offs
- Complex multi-step changes needing structured breakdown
- No existing specification available

## Phase 1: Quick Planning

### Starting the Planner
Launch a general-purpose sub-agent to create **concise** implementation plan:

```python
Task(
    subagent_type="general-purpose",
    description="Plan feature implementation",
    prompt=f"""
    Create a CONCISE implementation plan for:

    [Task description here]

    CRITICAL CONSTRAINTS:
    - Maximum 500 lines total
    - Focus on WHAT to do, not exhaustive HOW
    - High-level architecture + key implementation steps
    - Critical edge cases only (not exhaustive)

    CRITICAL OUTPUT PROTOCOL:
    1. Write the complete plan to: PLAN_{FEATURE_ID}.md using Write tool
    2. DO NOT echo the plan content in your response
    3. Return ONLY this summary:
       - Status: Complete
       - File: PLAN_{FEATURE_ID}.md
       - Line count: <actual count>
       - Summary: <2-3 sentence overview>

    Your plan should include:
    1. Architecture overview (brief)
    2. Files to create/modify
    3. Implementation steps in order
    4. Critical edge cases only
    5. Testing approach (brief)

    Be specific but concise:
    - Exact file paths
    - Function/class signatures
    - Key data structures
    - Error handling approach

    Follow kanzi patterns (UV commands, design patterns from CLAUDE.md).
    
    KEEP IT UNDER 500 LINES. If it gets longer, you're being too detailed.
    """,
    model="sonnet"
)
```

### Extract Plan and Commit
After planner completes:
1. Verify plan written to `PLAN_{FEATURE_ID}.md` (planner returns only summary - efficient!)
2. **Verify line count** - if >500 lines, warn user and ask to simplify
3. Log to `DIARY_{FEATURE_ID}.md`: "Planner created plan"
4. Store: `PLANNER_AGENT_ID = "task_123abc"`
5. **Commit**: `git add PLAN_* DIARY_*; git commit -m "[plan] Initial plan"`

## Phase 2: Single-Pass Plan Validation

### Select Codex Model

**Standard complexity** (default):
- **Logic/plan focused**: `gpt-5.2` + `high`
- **Code focused**: `gpt-5.1-codex` + `high`
- **Default when in doubt**: `gpt-5.2`

### Run Plan Validation (ONE TIME ONLY)

```bash
codex exec -m gpt-5.2 --config model_reasoning_effort="high" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for critical logic errors, missing edge cases, architecture flaws, security concerns. Provide specific feedback on what needs to be fixed. Focus on HIGH-IMPACT issues only." \
  > PLAN_{FEATURE_ID}_feedback.md
```

### Analyze Feedback

After validation:
1. Review feedback from `PLAN_{FEATURE_ID}_feedback.md`
2. Log to DIARY: Codex validation status
3. **Commit**: `git add PLAN_*_feedback.md DIARY_*; git commit -m "[validation] Codex: feedback"`
4. **Decision Point**:
   - **If critical issues found**: Ask user to review feedback and decide:
     - Option A: Proceed anyway (accept risk)
     - Option B: Manually fix plan (user edits file)
     - Option C: Cancel and use coder-codex-verifier instead
   - **If only minor issues**: Note in DIARY and proceed to implementation

**NO AUTOMATIC PLAN REFINEMENT** - Keep it simple, move to implementation.

## Phase 3: Implementation with Coder Sub-Agent

Once ready to implement:

### Starting the Coder
Launch a **NEW** general-purpose sub-agent:

```python
Task(
    subagent_type="general-purpose",
    description="Implement feature",
    prompt=f"""
    Implement the plan from: PLAN_{FEATURE_ID}.md
    
    Read the full plan from that file.
    
    Note: Codex found these concerns in the plan (see PLAN_{FEATURE_ID}_feedback.md).
    Address them during implementation if feasible.

    Requirements:
    - Follow the plan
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
    model="sonnet"
)
```

### Extract Files and Commit
After coder completes:
1. Extract modified files from summary → `MODIFIED_FILES = [file1.py, ...]`
2. Store agent ID: `CODER_AGENT_ID = "task_456def"`
3. **Commit with haiku**: Launch haiku sub-agent to review diff, update DIARY, create detailed commit

## Phase 4: Codex Code Review (Iterative)

After coder implements, **IMMEDIATELY send to Codex for code review** (before tests).

**Why review before tests?** If the logic is fundamentally flawed, there's no point running tests that will fail. Codex catches architectural and logic issues first.

**Unlike plan validation, code review CAN iterate multiple times.**

### Select Codex Model for Code Review

**Use SAME model as plan validation** (consistency principle).

### Run Code Review (Version 1)

```bash
# Create review prompt
cat > /tmp/code_review_v1_prompt.txt <<EOF
Review this implementation for bugs, logic errors, performance issues, security vulnerabilities, best practices violations, correctness vs plan in PLAN_{FEATURE_ID}.md.

Files modified: [list files from MODIFIED_FILES]

Provide specific feedback with file paths and line numbers.
EOF

# Execute: stdout -> file, stderr -> capture session ID for future iterations
codex exec -m gpt-5.2-codex --config model_reasoning_effort="high" --sandbox read-only \
  < /tmp/code_review_v1_prompt.txt \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt

# Extract and store session ID for potential v2, v3 reviews
CODEX_REVIEW_SESSION=$(grep "session id:" /tmp/codex_review_stderr.txt | awk '{print $NF}')
```

### Analyze Feedback and Decide

1. Review feedback from `CODE_REVIEW_{FEATURE_ID}_v1_feedback.md`
2. Log to DIARY with session ID: `CODEX_REVIEW_SESSION={session_id}`
3. **Commit**: `git add CODE_REVIEW_*_v1_feedback.md DIARY_*; git commit -m "[review] Codex v1"`
3. Main Claude (you) analyzes:
   - Are issues valid?
   - Are they critical or minor?
   - Should we fix them?

4. **Decision Point:**
   - **If no issues or only trivial issues**: Continue to Phase 5 (Tests)
   - **If critical issues found**: Go to Phase 7 (Fix Loop)

## Phase 5: Test Execution (Kanzi Pattern)

After Codex code review passes, **run tests** using kanzi-ci MCP tool:

```python
# Use the mcp__kanzi-ci__run_tests_with_retry tool
mcp__kanzi-ci__run_tests_with_retry(
    test_commands=["uv run pytest -q"],
    max_retries=3
)
```

**If tests fail:**
1. Log failures to DIARY, **commit**: `git commit -m "[test] Failed: N tests"`
2. Main Claude creates fix plan
3. Resume coder with fix instructions
4. After fixes, **commit**: `git commit -m "[fix] Fixed N tests"`
5. Repeat until tests pass

## Phase 6: Style Compliance Check (Kanzi Pattern)

After tests pass, **verify style compliance** using kanzi-check MCP tools:

```python
# Check all modified files in current work
mcp__kanzi-check__lint_work_style(
    include_staged=True,
    include_modified=True,
    include_untracked=True
)
```

**If style violations found:**
1. Log to DIARY, **commit**: `git commit -m "[style] N violations"`
2. Main Claude creates fix plan
3. Resume coder with fix instructions
4. After fixes, **commit**: `git commit -m "[style] Fixed"`
5. Repeat until compliance passes

## Phase 7: Fix Loop (Iterative Code Refinement)

If issues are found in code review:

### Fix Iteration Pattern

```python
# Read code review feedback
code_review_feedback_file = f"CODE_REVIEW_{FEATURE_ID}_v1_feedback.md"

Task(
    subagent_type="general-purpose",
    description="Fix issues from code review",
    resume=CODER_AGENT_ID,  # Resume the same coder agent!
    prompt=f"""
    Fix issues identified in code review: {code_review_feedback_file}

    Read the feedback from that file.

    Requirements:
    - Address all critical issues
    - Consider minor issues (fix if reasonable)
    - Maintain test and style compliance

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

### After Fixes

1. **Commit**: Use haiku if 4+ files, else direct commit
2. **Re-run Codex review (v2)** using session resumption:

```bash
# Create v2 review prompt
cat > /tmp/code_review_v2_prompt.txt <<EOF
Review the UPDATED implementation. I've fixed the issues from your previous review.

Please check:
1. Were the previous issues addressed correctly?
2. Are there any new issues introduced by the fixes?
3. Any remaining concerns?

Files modified: [list files]
EOF

# Resume session: stdout -> file (Codex remembers v1 context)
codex resume $CODEX_REVIEW_SESSION \
  < /tmp/code_review_v2_prompt.txt \
  > CODE_REVIEW_{FEATURE_ID}_v2_feedback.md
```

3. **Commit**: `git add CODE_REVIEW_*_v2_feedback.md DIARY_*; git commit -m "[review] Codex v2"`
4. **Repeat Phase 5** (test execution) - ensure tests still pass
5. **Repeat Phase 6** (style compliance) - ensure style still clean

### Iteration Limit

- Continue fix → review → test → style loop
- **Maximum 3 review iterations** (v1, v2, v3)
- After 3 iterations, if still has issues, ask user:
  - Accept current state?
  - Continue manual fixes?
  - Escalate to coder-codex-verifier for deeper planning?

## Phase 8: Complete

**All work committed throughout workflow** (plan, code, fixes, logs).

Review git log:
```bash
git log --oneline | head -20
```

**Next steps** (ask user):
- Push to remote: `git push`
- Create PR: Use GitHub CLI or web interface
- Clean up: Keep or delete PLAN/DIARY files

## The Streamlined Loop

```
0. PRE-CHECK (CRITICAL)
   - Have existing spec? → Copy to repo → Skip to step 3
   - Need planner? → Verify no existing spec first
   - Give explicit READ instructions if using spec
   ↓
1. Plan (general-purpose) → write PLAN_{FEATURE_ID}.md → commit
   ↓
2. Validate once (Codex) → PLAN_{FEATURE_ID}_feedback.md → commit
   ↓ (note issues but proceed)
3. Implement (Coder) → commit code with haiku
   ↓
4. Review v1 (Codex) → CODE_REVIEW_{FEATURE_ID}_v1_feedback.md → commit
   ↓                   (verify logic BEFORE running tests)
5. Tests (kanzi-ci) → commit if failures → fix → commit → repeat until pass
   ↓
6. Style (kanzi-check) → commit if violations → fix → commit → repeat until clean
   ↓
7. Issues? → fix → commit → back to step 4 (Codex review v2) → tests → style
   ↓
8. Clean? → Done! ✅
```

## Agent Management

### Two Agents Only

1. **PLANNER_AGENT_ID**: For planning only (one-shot, not resumed)
2. **CODER_AGENT_ID**: For implementation and ALL fixes (resume for fixes)

### Why One-Shot Planning?

- **Fast**: No plan refinement loop
- **Simple**: Clear expectations (≤500 lines)
- **Practical**: Codex feedback is advisory, not blocking
- **Flexible**: User can manually fix plan if needed

### Why Resume Coder?

- **Context preservation**: Agent remembers all previous work
- **Efficient fixes**: Agent understands what it did
- **Consistent style**: Same agent maintains patterns

## Model Selection Guide

### Planner Sub-Agent
- **sonnet** (default): Standard planning

### Coder Sub-Agent
- **sonnet** (default): Standard implementation
- **haiku**: Commits, trivial fixes

### Codex Validator (Plan + Code Review)
- **Logic/plan focused**: `gpt-5.2`
- **Code focused**: `gpt-5.1-codex`
- **Default**: `gpt-5.2`
- **Reasoning effort**: `medium` (always)

## Best Practices

- **ALWAYS do Phase 0 checks first** - prevent wasting time on unnecessary planning
- **Copy external specs INTO repo** before referencing them to sub-agents
- **Give explicit read instructions** - sub-agents won't automatically read files you mention
- **Skip planning when you have detailed specs** - implement directly instead
- **Keep plans short** (≤500 lines) - this is a FAST workflow
- **Single-pass plan validation** - note issues but proceed
- **Iterate on code, not plan** - fix during implementation
- **Always run Codex code review FIRST** after implementation (before tests)
- **Never run tests before Codex review** - catch logic flaws before wasting time on tests
- **Always test + style** after Codex review passes
- **Always validate with tests** after implementation
- **Never skip style compliance check** (kanzi pattern)
- **Resume coder for all fixes** (context preservation)
- **Use file-based approach** for plans and feedback (not heredoc)
- **Version code review feedback** (v1, v2, v3) for iteration tracking
- **Kanzi Patterns**:
  - Always use UV commands: `uv run pytest`, `uv run python`, etc.
  - Use kanzi-check MCP tools for style compliance
  - Use kanzi-ci MCP tools for test execution with retry
  - Follow kanzi git commit format with co-author

## Command Reference

| Phase | Who | Tool/Command | Purpose |
|-------|-----|--------------|---------|
| 0. Pre-check | Main (you) | Manual verification | Have spec? Copy to repo. Skip planner if clear. |
| 1. Plan | Planner Sub-Agent | `Task(subagent_type="general-purpose", model="sonnet")` | Create concise plan (≤500 lines) → file |
| 2. Validate plan | Codex | `codex exec ... > PLAN_*_feedback.md` | Single-pass validation (advisory) → file |
| 3. Implement | Coder Sub-Agent | `Task(subagent_type="general-purpose", model="sonnet")` | Implement plan |
| 4. Review code v1 | Codex | `codex exec ... > CODE_REVIEW_*_v1_feedback.md` | First code review → file (BEFORE tests) |
| 5. Test | Main (you) | `mcp__kanzi-ci__run_tests_with_retry()` | Run tests with retry |
| 6. Style | Main (you) | `lint_work_style()` + `lint_file_style()` | Verify style compliance |
| 7. Fix | Coder Sub-Agent | `Task(resume=CODER_AGENT_ID)` | Apply fixes in same context |
| 8. Review code v2 | Codex | `codex exec ... > CODE_REVIEW_*_v2_feedback.md` | Re-review after fixes → file |
| 9. Commit | Coder or Main | Task with haiku OR Bash directly | Create commit (kanzi format) |

## Error Handling

1. Monitor sub-agent output for errors
2. Extract plan filename from planner summary (content is in file, not response)
3. Extract modified files list from coder summary (content is in files, not response)
4. Summarize results after each phase
5. Ask for user direction via `AskUserQuestion` if:
   - Plan is >500 lines (too detailed)
   - Critical issues found in plan (decide: proceed/fix/cancel)
   - More than 3 code review iterations needed
   - Breaking changes are required

## When to Use This Skill

✅ **Use codex-verifier when:**
- Standard feature implementation (not complex architecture)
- Clear requirements (don't need extensive planning)
- Single package changes
- Want fast iteration with quality checks
- <5 files affected
- Time-sensitive work

❌ **Use coder-codex-verifier instead when:**
- Complex multi-package changes
- Novel architectural patterns
- >10 files affected
- Need extensive planning iteration
- Security/performance critical
- Breaking API changes

❌ **Don't use either when:**
- Simple one-line fixes
- Just reading/exploring code
- User wants to write code themselves
- Pure research/analysis tasks

## Example Usage

```python
FEATURE_ID = "auth_jwt"  # Ask user for this

# 1. Launch planner (one-shot, ≤500 lines)
planner_response = Task(
    subagent_type="general-purpose",
    description="Plan authentication system",
    prompt=f"""Create CONCISE plan for JWT authentication (≤500 lines).
    
    Write to PLAN_{FEATURE_ID}.md and return ONLY a brief summary.""",
    model="sonnet"
)

# 2. Extract agent ID
PLANNER_AGENT_ID = planner_response.agent_id

# 3. Validate plan with Codex (single pass)
Shell(f"""
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for critical issues. Focus on HIGH-IMPACT concerns only." \
  > PLAN_{FEATURE_ID}_feedback.md
""")

# 4. Review feedback and decide (note issues but proceed)
feedback = Read(path=f"PLAN_{FEATURE_ID}_feedback.md")
# ... analyze feedback, log to DIARY, commit ...

# 5. Launch coder with plan
coder_response = Task(
    subagent_type="general-purpose",
    description="Implement authentication",
    prompt=f"""Implement plan from PLAN_{FEATURE_ID}.md
    
    Return ONLY: status, modified files list, summary. No file contents.""",
    model="sonnet"
)

# 6. Extract info
CODER_AGENT_ID = coder_response.agent_id
MODIFIED_FILES = [...extracted from response...]

# 7. Codex code review v1 FIRST (before tests)
Shell(f"""
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review implementation against PLAN_{FEATURE_ID}.md. Files: {' '.join(MODIFIED_FILES)}." \
  > CODE_REVIEW_{FEATURE_ID}_v1_feedback.md \
  2> /tmp/codex_review_stderr.txt
""")

# Store session ID for v2, v3 reviews
CODEX_REVIEW_SESSION = extract_session_id_from("/tmp/codex_review_stderr.txt")

# 8. Run tests (only after Codex approves logic)
mcp__kanzi-ci__run_tests_with_retry(
    test_commands=["uv run pytest -q"],
    max_retries=3
)

# 9. Check style
mcp__kanzi-check__lint_work_style()

# 10. If issues found, fix and iterate:
Task(
    subagent_type="general-purpose",
    resume=CODER_AGENT_ID,
    description="Fix issues",
    prompt=f"""Fix issues from CODE_REVIEW_{FEATURE_ID}_v1_feedback.md
    
    Return ONLY: status, files fixed, summary. No file contents.""",
    model="sonnet"
)
# Then: review v2 → test → style → repeat if needed
```

## Streamlined Philosophy

**This skill optimizes for speed while maintaining quality:**
- **Fast planning**: One-shot, concise (≤500 lines)
- **Advisory validation**: Codex checks plan but doesn't block
- **Iterative refinement**: Focus on code quality, not plan perfection
- **Quality gates**: Tests + style + review must pass
- **Practical**: Balance thoroughness with velocity

**Result**: 2-3x faster than coder-codex-verifier for standard features, with comparable quality.

This creates a streamlined validation system where:
- **Planner Sub-Agent**: Quick planning (writes to files)
- **Codex Plan Validator**: Single-pass advisory feedback (reads from files, writes feedback to files)
- **Coder Sub-Agent**: Implementation and iterative fixes (launch once, resume for fixes)
- **Codex Code Reviewer**: Iterative code review (v1, v2, v3...) (reads from files, writes feedback to files)
- **Main Claude (you)**: Orchestration, analysis, and decision-making
- **Kanzi Tools**: Test execution and style compliance verification





