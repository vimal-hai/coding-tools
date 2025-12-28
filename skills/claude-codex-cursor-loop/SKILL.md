---
name: claude-codex-cursor-loop
description: Orchestrates a triple-AI engineering loop where Claude plans, Codex validates logic and reviews code, and Cursor implements, with continuous feedback for optimal code quality
disable-model-invocation: true
---

# Claude-Codex-Cursor Engineering Loop Skill

## Core Workflow Philosophy
This skill implements a 3-way sequential validation engineering loop:
- **Claude Code**: Architecture and planning, final review
- **Codex**: Plan validation (logic/security), code review (bugs/performance)
- **Cursor Agent**: Code implementation and execution
- **Sequential Validation**: Claude plans → Codex validates → Cursor implements → Test → Style check → Codex reviews → Claude final check → Commit → repeat

## Commit Pattern: Save Everything

**Commit after EVERY output** - plans, code, fixes, logs.

### Setup Files (Once)
Ask user for feature ID, create:
- `PLAN_{FEATURE_ID}.md` - Implementation plan (updated by Claude/Cursor)
- `DIARY_{FEATURE_ID}.md` - Activity log (all agents write here)

### Commit Triggers & Methods

| When | What to Commit | How |
|------|---------------|-----|
| Claude creates plan | PLAN, DIARY | `git commit -m "[plan] Initial plan"` |
| Codex validates | DIARY (with feedback) | `git commit -m "[validation] Codex: pass/fail"` |
| Claude revises plan | PLAN, DIARY | `git commit -m "[plan] Revision N"` |
| Cursor implements (3-5 files) | Code files, DIARY | grok-code-fast model for commit |
| Cursor implements (6+ files) | Code files, DIARY | grok-code-fast model for commit |
| Tests fail | DIARY (with failures) | `git commit -m "[test] Failed: N tests"` |
| Cursor fixes tests | Fixed files, DIARY | grok-code-fast for commit |
| Style violations | DIARY (with violations) | `git commit -m "[style] N violations"` |
| Cursor fixes style | Fixed files, DIARY | grok-code-fast for commit |
| Codex reviews code | DIARY (with review) | `git commit -m "[review] Codex feedback"` |
| Cursor fixes review | Fixed files, DIARY | grok-code-fast for commit |

### Cursor Commits
Use grok-code-fast model for Cursor commits (fast, cheap):
```bash
cursor-agent --resume="$SESSION_ID" --model "grok-code-fast" -p --force << 'EOF'
Review changes, update DIARY, create commit
EOF
```

### Why: Protection against AI corruption, node crashes, history tracking

## Phase 1: Planning with Claude Code
1. Create detailed plan for the task
2. Write to `PLAN_{FEATURE_ID}.md`
3. Log to `DIARY_{FEATURE_ID}.md`
4. **Commit**: `git commit -m "[plan] Initial plan"`

## Phase 2: Plan Validation with Codex
1. Ask user (via `AskUserQuestion`):
   - Model: `gpt-5` or `gpt-5-codex` (Replaces <model> below)
   - Reasoning effort: `low`, `medium`, or `high` (Replaces <effort> below)
2. Send the plan to Codex for validation using heredoc:
```bash
cat << 'EOF' | codex exec -m <model> --config model_reasoning_effort="<effort>" --sandbox read-only
Review this implementation plan and identify any issues:

[Claude's plan here - full detailed plan with all steps]

Check for:
- Logic errors
- Missing edge cases
- Architecture flaws
- Security concerns
- Performance implications
EOF
```
3. Capture Codex feedback
4. Log to DIARY
5. **Commit**: `git commit -m "[validation] Codex: [pass/needs-revision]"`
6. Summarize to user

## Phase 3: Plan Refinement Loop
If Codex finds issues:
1. Refine plan based on feedback
2. Update PLAN.md, log to DIARY
3. **Commit**: `git commit -m "[plan] Revision N"`
4. Repeat Phase 2 until Codex approves

## Phase 4: Implementation with Cursor Agent
Once the plan is validated by Codex:

### Session Management
1. Ask user (via `AskUserQuestion`): "Do you want to start a new Cursor session or resume an existing one?"
   - **New session**: Start fresh
   - **Resume session**: Continue previous work

2. If resuming:
```bash
# List available sessions
cursor-agent ls

# Let user select session ID from output
```

3. Ask user (via `AskUserQuestion`): Which Cursor model to use
   - **claude-4.5-sonnet**: Complex implementation tasks (DEFAULT)
   - **grok-code-fast**: Commits and simple fixes
   - **composer-1**: Quick trivial tasks

### Session ID Tracking (CRITICAL)
After starting/resuming Cursor Agent:
1. **Extract session ID** from cursor-agent output (format: `Session: abc-123-def`)
2. **Store in context**: Set `CURSOR_SESSION_ID="abc-123-def"` mentally for reuse
3. **Reuse consistently**: All subsequent cursor-agent calls MUST use `--resume="$CURSOR_SESSION_ID"`

### Implementation
4. Send the validated plan to Cursor Agent using heredoc:

**For new session:**
```bash
cursor-agent --model "claude-4.5-sonnet" -p --force << 'EOF'
Implement this plan:

[Validated plan here - full plan with all details]

Please implement the code following these specifications exactly.
Use kanzi patterns: UV commands (uv run), follow existing code style.
EOF

# Extract and store session ID from output
# Look for line: "Session: abc-123-def"
```

**For resumed session:**
```bash
cursor-agent --resume="$CURSOR_SESSION_ID" -p --force << 'EOF'
Continue implementation:

[Next steps or continuation from validated plan]
EOF
```

5. **Parse Cursor output** → store `MODIFIED_FILES`
6. **Commit with grok-code-fast**:

```bash
cursor-agent --resume="$CURSOR_SESSION_ID" --model "grok-code-fast" -p --force << 'EOF'
Review changes (git diff), update DIARY, create detailed commit
EOF
```

## Phase 5: Test Execution (Kanzi Pattern)
After Cursor implements, **ALWAYS run tests** using kanzi-ci MCP tool:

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
1. Log to DIARY, **commit**: `git commit -m "[test] Failed: N tests"`
2. Claude creates fix plan
3. Send to Cursor (same session)
4. After fixes, **commit with grok**
5. Repeat until tests pass

## Phase 6: Style Compliance Check (Kanzi Pattern)
After tests pass, **ALWAYS verify style compliance** using kanzi-check MCP tools:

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
2. Claude creates fix plan
3. Send to Cursor (same session)
4. After fixes, **commit with grok**
5. Repeat until compliance passes

## Phase 7: Codex Code Review
After tests and style checks pass, send to Codex for code review:

1. **Prepare review context** with all changes:
```bash
# Codex can read files from current repo with --sandbox read-only
cat << 'EOF' | codex exec -m <model> --sandbox read-only
Review this implementation for:
- Bugs and logic errors
- Performance issues
- Security vulnerabilities
- Best practices violations
- Code quality concerns
- Correctness vs original plan

Files modified: [list all files from MODIFIED_FILES]
Implementation summary: [what Cursor did - key changes]

Review ALL changes across all modified files together.
EOF
```

2. Capture Codex feedback
3. Log to DIARY, **commit**: `git commit -m "[review] Codex feedback"`
4. Summarize to user

**Note**: Codex reviews ALL changes together

## Phase 8: Claude's Final Review
After Codex code review:
1. **Discover modified files** (if not already tracked):
   - Use `git status` or parse Cursor output
   - Build list of all changed files

2. **Read all modified files** using Read tool:
```python
for file_path in MODIFIED_FILES:
    # Read the actual implementation
    Read(file_path=file_path)
```

3. Claude analyzes both:
   - Codex's review findings
   - The actual implementation

4. Claude provides final assessment:
   - Verify if it matches the original plan
   - Confirm Codex's findings are valid
   - Identify any additional concerns
   - Make final architectural decisions

5. Summarize overall quality and readiness

## Phase 9: Fix Loop (When Issues Found)

If issues found by tests, style, Codex, or Claude:

1. Claude creates fix plan
2. Send to Cursor (same session): `cursor-agent --resume="$CURSOR_SESSION_ID" -p --force`
3. After fixes, **commit with grok**
4. **Repeat from Phase 5** (test execution)
5. Continue until all validations pass

**Note**: Always use same Cursor session for context

## Phase 10: Complete

**All work committed throughout workflow** (plan, code, fixes, logs).

Review git log:
```bash
git log --oneline | head -20
```

**Next steps** (ask user):
- Push to remote: `git push`
- Create PR
- Clean up PLAN/DIARY files

## Best Practices
- **Commit after EVERY output** - plan, validation, code, fixes, logs
- **Always validate plans with Codex** before implementation
- **Never skip test execution** after implementation
- **Never skip style compliance check** (kanzi pattern)
- **Never skip Codex code review** after tests pass
- **Never skip Claude's final review** for architectural oversight
- **Use grok-code-fast** for all Cursor commits (fast, cheap)
- **Session Management**:
  - Extract and store session ID after first cursor-agent call
  - Always use `--resume="$CURSOR_SESSION_ID"`
  - Use `cursor-agent ls` to find previous sessions
  - Only start new session for completely new feature
- **Kanzi Patterns**:
  - UV commands: `uv run pytest`, `uv run python`
  - kanzi-check MCP for style
  - kanzi-ci MCP for tests with retry

## Command Reference
| Phase | Who | Command Pattern | Purpose |
|-------|-----|----------------|---------|
| 1. Plan | Claude | TodoWrite, Read, analysis tools | Claude creates detailed plan |
| 2. Validate plan | Codex | `cat << 'EOF' \| codex exec -m <model> --config model_reasoning_effort="<effort>" --sandbox read-only` | Codex validates logic/security |
| 3. Refine | Claude | Analyze Codex feedback, update plan | Claude fixes plan issues |
| 4. Session setup | Claude + User | Ask new/resume, `cursor-agent ls` if needed | Setup or resume Cursor session |
| 5. Implement | Cursor (sonnet) | `cursor-agent --model "claude-4.5-sonnet" -p --force << 'EOF'` OR `cursor-agent --resume="$ID" -p --force << 'EOF'` | Cursor implements validated plan |
| 6. Test | kanzi-ci MCP | `mcp__kanzi-ci__run_tests_with_retry(test_commands=["uv run pytest -q"], max_retries=3)` | Run tests with retry |
| 7. Style check | kanzi-check MCP | `lint_work_style()` + `lint_file_style()` | Verify style compliance |
| 8. Review code | Codex | `cat << 'EOF' \| codex exec -m <model> --sandbox read-only` (in repo dir) | Codex reviews for bugs/performance |
| 9. Final review | Claude | Read tool on all modified files, analysis | Claude final architectural check |
| 10. Commit | Cursor (grok) | `cursor-agent --resume="$ID" --model "grok-code-fast" -p --force << 'EOF'` | Grok creates commit following kanzi patterns |
| 11. Fix plan | Claude | Create detailed fix plan from all feedback | Claude plans fixes |
| 12. Apply fixes | Cursor (sonnet) | `cursor-agent --resume="$ID" -p --force << 'EOF'` | Cursor implements fixes in same session |
| 13. Re-validate | All | Repeat phases 6-9 | Validate fixes until perfect |

## Error Handling
1. Monitor Cursor Agent output for errors
2. **Parse Cursor output** to extract modified files list
3. Summarize Cursor's implementation results and Claude's review
4. Ask for user direction via `AskUserQuestion` if:
   - Significant architectural changes needed
   - Multiple packages will be affected
   - Breaking changes are required
5. When issues appear, Claude creates a detailed fix plan before sending to Cursor

## The Perfect Loop
```
1. Plan (Claude) → commit PLAN, DIARY
   ↓
2. Validate (Codex) → commit DIARY with feedback
   ↓ if issues → refine → commit → repeat
3. Implement (Cursor sonnet) → commit code with grok
   ↓ (extract & store session ID)
4. Tests (kanzi-ci) → commit DIARY if failures → fix → commit → repeat
   ↓
5. Style (kanzi-check) → commit DIARY if violations → fix → commit → repeat
   ↓
6. Review (Codex) → commit DIARY with review
   ↓
7. Review (Claude) → architectural check
   ↓
8. Issues? → fix → commit → back to step 4
   ↓
9. All passed? → Done! (everything already committed) ✅
```

## Session ID Tracking Example
```bash
# Step 1: Start session and CAPTURE ID
output=$(cursor-agent --model "claude-4.5-sonnet" -p --force << 'EOF'
Implement the plan...
EOF
)

# Step 2: EXTRACT session ID from output
# Look for line like: "Session: abc-123-def-456"
CURSOR_SESSION_ID=$(echo "$output" | grep "Session:" | awk '{print $2}')

# Step 3: STORE and REUSE in all subsequent calls
cursor-agent --resume="$CURSOR_SESSION_ID" -p --force << 'EOF'
Continue work...
EOF

# For commit phase, switch model but keep session
cursor-agent --resume="$CURSOR_SESSION_ID" --model "grok-code-fast" -p --force << 'EOF'
Create git commit...
EOF
```

This creates a triple-validation, self-correcting, high-quality engineering system where:
- **Claude**: All planning, architecture, final oversight, and orchestration
- **Codex**: All validation (plan logic + code quality review)
- **Cursor Agent**: All implementation (sonnet) and commits (grok-code-fast)
- **Kanzi Tools**: Test execution and style compliance verification
