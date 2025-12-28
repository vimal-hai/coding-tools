---
name: cursor-codex-verifier
description: Cursor adaptation of coder-codex-verifier using DIARY files for context preservation - same triple-validation workflow without Task tool
disable-model-invocation: true
---

# Cursor-Codex-Verifier

**Use when**: Implementing features in Cursor with quality gates (Codex plan validation, tests, style, Codex code review)

**Prerequisite**: Read the full coder-codex-verifier skill for complete workflow. This skill only documents Cursor-specific adaptations.

## Core Adaptation: DIARY for Context

**Problem**: Cursor lacks Task tool with resume capability. Main agent does all work but loses context between phases.

**Solution**: DIARY_{FEATURE_ID}.md serves as persistent memory. Read DIARY before each phase to restore architectural decisions, implementation patterns, and rationale.

## Workflow (Same as coder-codex-verifier)

1. **Plan**: Main agent writes PLAN_{FEATURE_ID}.md
2. **Validate with Codex**: Use `codex exec` to validate plan → PLAN_{FEATURE_ID}_feedback.md
3. **Refine if needed**: Main agent revises plan based on Codex feedback → PLAN_{FEATURE_ID}_v2.md
4. **Implement**: Main agent implements validated plan
5. **Test**: Use kanzi-ci MCP tool
6. **Style**: Use kanzi-check MCP tool  
7. **Review with Codex**: Use `codex exec` to review code → CODE_REVIEW_{FEATURE_ID}_feedback.md
8. **Fix if needed**: Main agent applies fixes
9. **Repeat**: Continue 5-8 until all validations pass

## Critical Pattern: Read DIARY First

**Before refinement phase**: Read DIARY to know what architectural decisions were made in planning and why.

**Before implementation phase**: Read DIARY to know all planning decisions, what patterns to use, what the validated plan version is.

**Before fix phase**: Read DIARY to know what you implemented, what patterns you used (Ray remote functions, mashumaro configs, etc.), which files have what responsibilities, and why those implementation choices were made.

**Without DIARY**: Each phase starts with empty context and makes uninformed decisions.

## What to Log in DIARY

Log specialized architectural and implementation context that explains WHY, not WHAT:

- Why you chose this architecture pattern over alternatives
- What kanzi-specific patterns you used (Ray remote functions, mashumaro DataClassYAMLMixin, fsspec URIs)
- Key non-obvious implementation decisions with rationale (16kHz vs 22kHz and why)
- Which files implement which responsibilities in the architecture
- Edge cases you handled and the reasoning
- Deviations from the plan with justification

Don't log trivial actions (git operations, file creation, test runs) - git history and commit messages capture these.

## Codex Usage (Same as coder-codex-verifier)

### Model Selection by Content Type

**Key principle**: Choose model based on CONTENT being reviewed, not the stage (plan vs code).

**Standard complexity** (default):
- **Logic/plan focused** (algorithms, architecture, complex business logic): `gpt-5.2` + `medium`
- **Code focused** (implementation patterns, code structure, standard features): `gpt-5.1-codex` + `medium`

**Extreme complexity**: `gpt-5.2` + `high` (ask user first for multi-package, security-critical, or >10 files)

**When in doubt**: Use `gpt-5.2` (default recommendation)

### Plan Validation

Assess whether plan is logic-heavy or code-heavy:

**For logic/plan focused plans** (algorithms, complex architecture):
```bash
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for logic errors, missing edge cases, architecture flaws, security concerns, performance implications, compatibility issues, missing error handling, and incomplete specifications. Provide specific feedback." \
  > PLAN_{FEATURE_ID}_feedback.md
```

**For code focused plans** (standard features, CRUD operations):
```bash
codex exec -m gpt-5.1-codex --config model_reasoning_effort="medium" --sandbox read-only \
  "Review PLAN_{FEATURE_ID}.md for logic errors, missing edge cases, architecture flaws, security concerns, performance implications, compatibility issues, missing error handling, and incomplete specifications. Provide specific feedback." \
  > PLAN_{FEATURE_ID}_feedback.md
```

### Code Review

Assess whether implementation is logic-heavy or code-heavy:

**For logic-heavy implementations** (complex algorithms, business logic):
```bash
codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only \
  "Review this implementation for bugs, logic errors, performance issues, security vulnerabilities, best practices violations, code quality concerns, edge cases not handled, and correctness vs original plan in PLAN_{FEATURE_ID}_v2.md. Files modified: [list files]. Review ALL changes together. Verify implementation matches the validated plan. Provide specific feedback with file paths and line numbers." \
  > CODE_REVIEW_{FEATURE_ID}_feedback.md
```

**For code-focused implementations** (standard features, patterns):
```bash
codex exec -m gpt-5.1-codex --config model_reasoning_effort="medium" --sandbox read-only \
  "Review this implementation for bugs, logic errors, performance issues, security vulnerabilities, best practices violations, code quality concerns, edge cases not handled, and correctness vs original plan in PLAN_{FEATURE_ID}_v2.md. Files modified: [list files]. Review ALL changes together. Verify implementation matches the validated plan. Provide specific feedback with file paths and line numbers." \
  > CODE_REVIEW_{FEATURE_ID}_feedback.md
```

**Consistency principle**: Use same model for plan validation and code review (if plan used `gpt-5.2`, code review should also use `gpt-5.2`).

## Codex Troubleshooting (CRITICAL)

**Codex MUST work for this skill. If it fails, STOP IMMEDIATELY.**

### Test Codex Before Starting

Run a simple connectivity test:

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
' | codex exec -m gpt-5.2 --config model_reasoning_effort="medium" --sandbox read-only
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

## Setup Files (Same as coder-codex-verifier)

Ask user for FEATURE_ID, create:
- `PLAN_{FEATURE_ID}.md` - Initial plan
- `PLAN_{FEATURE_ID}_v2.md`, `_v3.md` - Refined plans after Codex feedback
- `PLAN_{FEATURE_ID}_feedback.md` - Codex plan validation feedback
- `PLAN_{FEATURE_ID}_v2_feedback.md` - Codex feedback on refined plans
- `CODE_REVIEW_{FEATURE_ID}_feedback.md` - Codex code review feedback
- `DIARY_{FEATURE_ID}.md` - **Cursor-specific**: Architectural context and decisions

## Testing and Style (Same as coder-codex-verifier)

Use kanzi MCP tools:

**Tests**: `mcp__kanzi-ci__run_tests_with_retry()` with `max_retries=3`

**Style**: `mcp__kanzi-check__lint_work_style()` followed by `mcp__kanzi-check__lint_file_style()` for violations

## Commit Pattern (Same as coder-codex-verifier)

Commit after every phase:
- After planning
- After Codex validation  
- After refinement
- After implementation
- After fixes

Follow kanzi git commit format with co-author attribution.

## Key Difference from Claude

**Claude (with Task)**: Sub-agents preserve context automatically through agent memory. Resume with `resume=AGENT_ID`.

**Cursor (this skill)**: Main agent does all work. Context preserved manually through DIARY files. Read DIARY before each phase.

Both achieve the same triple-validation engineering with Codex plan validation, tests, style checks, and Codex code review.

## When to Use

✅ Same criteria as coder-codex-verifier:
- Implementing new features (especially complex ones)
- Complex bugs requiring architectural understanding
- Significant code changes
- Need quality assurance with upfront validation

❌ Don't use for simple one-line fixes or time-critical hotfixes.

