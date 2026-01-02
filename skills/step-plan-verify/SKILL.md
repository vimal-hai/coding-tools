---
name: step-plan-verify
description: Orchestrates multi-step strategic planning workflows with Codex verification at each step - launches planner for STEP design, validates with Codex, supports refinement cycles and resumption from any step
disable-model-invocation: true
---

# STEP Plan-Verify Orchestrator Skill

## ⚠️ CRITICAL REQUIREMENTS - READ BEFORE USING

**This skill has STRICT enforcement. Violations are EXTREMELY BAD and will cause immediate failure.**

### 1. Codex MUST Work (NON-NEGOTIABLE)
- **Codex must execute successfully**. If it fails, **STOP IMMEDIATELY**.
- **DO NOT proceed** without working Codex verification.
- **If standard codex fails**, use this fallback command and run codex outside sandbox:
  ```bash
  /usr/bin/env -i HOME="$HOME" PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" no_proxy='*' bash -c 'cat << '\''VALIDATION_EOF'\''
  [your prompt here]
  VALIDATION_EOF
  ' | codex exec -m $model --config model_reasoning_effort="$effort" --sandbox read-only
  ```

### 2. coder_prompt.md and verifier_prompt.md are REQUIRED
- **BEFORE starting**, verify both files exist:
  ```python
  if not os.path.exists("coder_prompt.md"):
      STOP_IMMEDIATELY("coder_prompt.md not found. Ask user for location.")
  if not os.path.exists("verifier_prompt.md"):
      STOP_IMMEDIATELY("verifier_prompt.md not found. Ask user for location.")
  ```
- **If either is missing**: **STOP and ask the user** for the correct paths.
- **NO substitutes allowed**. These files define the contract.

### 3. Complete Verification is MANDATORY
- **Read coder_prompt.md completely** - extract ALL requirements for the STEP
- **Read verifier_prompt.md completely** - extract ALL verification criteria
- **Give Codex the COMPLETE requirements** from both files
- **Explicitly asking Codex to verify something and ignoring everything else is CHEATING**
- Codex must verify:
  1. ALL requirements from coder_prompt.md for this STEP
  2. ALL criteria from verifier_prompt.md
  3. Consistency with prior STEPs
  4. Strategy-level compliance (no concrete implementation)

### 4. Skill Failure Handling
- **If skill execution fails at ANY point**: **STOP IMMEDIATELY**
- **DO NOT continue** or try workarounds
- Report failure to user with:
  - What phase failed
  - Exact error message
  - What was being attempted
- User must decide whether to retry or abort

### 5. This Skill Only
- **Use step-plan-verify ONLY** - not coder-codex-verifier or any other skill
- This is for strategic PLANNING, not code implementation
- For code implementation, user will explicitly switch to coder-codex-verifier

## Core Workflow Philosophy
This skill implements a systematic multi-step planning workflow with verification at each step:
- **Planner Sub-Agent**: Creates detailed STEP documents following strategic planning patterns
- **Codex Verifier**: Reviews each STEP for completeness, consistency, and strategy-level clarity
- **Versioned Refinement**: Supports iterative improvement (v0, v1, v2, etc.) based on verifier feedback
- **Resumable**: Can resume from any step and any phase (coder/verifier/approved)
- **Sequential Validation**: STEP → Verify → Refine (if needed) → Approve → Next STEP

## When to Use
✅ **Use when:**
- Multi-step strategic planning (STEP 0-7 migration workflows)
- Large refactors or migrations requiring phased approach
- Architectural planning that requires iterative refinement
- Need coder-verifier validation at strategy level (not code implementation)
- Planning phase before implementation (use coder-codex-verifier for actual coding)

❌ **Don't use when:**
- Writing actual code (use coder-codex-verifier instead)
- Single-step planning (too much overhead)
- Implementation details (this is strategy-level only)
- Quick iterations (commit overhead too high)

## Core Workflow
1. **Coder Agent** (Claude/Cursor sub-agent): Creates STEP_{N}_v{K}.md
2. **Commit**: Save after coder output
3. **Verifier** (Codex): Reviews STEP_{N}_v{K}.md → creates STEP_{N}_v{K}_analysis.md
4. **Commit**: Save verifier analysis
5. **Decision**: If needs revision → coder refines → increment K → repeat
6. **Next STEP**: When approved, move to STEP_{N+1}

## File Structure

All files live in `{feature_dir}/`:
- `STEP_{N}_v{K}.md` - Main step output (version K)
- `STEP_{N}_v{K}_analysis.md` - Codex verification analysis
- `STEP_{N}_v{K}_refined.md` - Refined version after feedback (if needed)
- `DIARY.md` - Activity log tracking all steps

**Version increment pattern:**
- v0 → Initial coder output
- v1 → First revision after verifier feedback
- v2 → Second revision, etc.

## Pre-Flight Checks (MANDATORY)

Before starting any workflow, verify these requirements:

### 1. Check for Required Files

Look for `coder_prompt.md` and `verifier_prompt.md` in the working directory:
- If either is missing, STOP immediately and ask the user for their location
- These files define the contract - NO substitutes allowed
- If user cannot provide them, abort the workflow

### 2. Test Codex Connectivity

Run a simple test to verify Codex works:

```bash
echo "test" | codex exec -m gpt-5.1-codex --sandbox read-only "Echo back: test"
```

- If this fails, STOP immediately - Codex MUST work for this skill
- Try the fallback command (see requirement #1 above) if needed
- If both fail, report to user and abort

### Codex Output Format

**Codex separates clean output from metadata**:
- **STDOUT**: Clean response (markdown, analysis) → redirect to file with `> output.md`
- **STDERR**: Metadata (session ID, token usage, model info) → displays on terminal

**Correct patterns used in this skill**:
```bash
# Simple pattern with echo (used in this skill)
echo "{verification_prompt}" | \
  codex exec -m {model} --config model_reasoning_effort="{effort}" --sandbox read-only \
  > {feature_dir}/STEP_{N}_v{K}_analysis.md

# Fallback with heredoc (also correct - stdout redirected)
cat << 'VALIDATION_EOF'
{verification_prompt}
VALIDATION_EOF
 | codex exec -m {model} --sandbox read-only > output.md
```

Both patterns correctly capture clean output in the file. No session resumption needed in this skill (each STEP validated independently).

### 3. Ask User for Feature Information

Confirm with user:
- Feature directory (where STEP files will be written)
- Feature ID (for file naming)
- Which STEP to work on (0-7)
- Whether resuming from an existing STEP

## Setup (Once Per Feature)

Create the tracking infrastructure:

1. Ask user for feature directory and feature ID
2. Create the feature directory if it doesn't exist
3. Create `DIARY.md` in that directory with header:
   ```markdown
   # DIARY: {feature_id}
   
   **Created**: {current_timestamp}
   ```
4. Commit the DIARY file: `git commit -m "[setup] Initialize {feature_id} tracking files"`

## Step Execution Pattern

### Phase 1: Determine Context

```python
# Check what exists
step_num = int(input("Which STEP (0-7)? "))
feature_dir = input("Feature directory: ")

# Find highest version for this step
existing_versions = glob.glob(f"{feature_dir}/STEP_{step_num}_v*.md")
if existing_versions:
    latest_k = max([int(f.split('_v')[1].split('.')[0]) for f in existing_versions])
    print(f"Found STEP_{step_num}_v{latest_k}.md")
    resume_from = input("Resume from: (coder/verifier/done) ")
else:
    latest_k = -1
    resume_from = "coder"
```

### Phase 2: Planner Creates/Refines STEP

**Select appropriate model based on complexity:**

| STEP | Complexity | Model |
|------|-----------|-------|
| 0-1  | Architecture design | sonnet |
| 2-3  | Strategy/contracts | sonnet |
| 4    | Test strategy | sonnet |
| 5-6  | Implementation tasks | sonnet |
| 7    | Verification | haiku |

**Read COMPLETE requirements from coder_prompt.md:**

1. Open and read the entire `coder_prompt.md` file
2. Extract ALL requirements specific to this STEP number
3. Verify extraction is complete (should be substantial, not a 1-line summary)
4. If extraction looks incomplete (< 100 chars), re-read and extract more

**Build the planner prompt:**

For initial creation (v0):
```
Create STEP {N} following coder_prompt.md requirements.

Context from prior steps:
- {feature_dir}/STEP_0_v{latest}.md
- {feature_dir}/STEP_1_v{latest}.md
...

COMPLETE STEP {N} Requirements from coder_prompt.md:
{paste ALL extracted requirements here}

CRITICAL:
- Follow EXACT output format from coder_prompt.md
- Address ALL requirements (not a subset)
- Stay at STRATEGY level (no concrete datasets/paths/code)
- Be thorough and complete
```

For refinement (v1, v2, etc.):
```
Refine STEP {N} based on verifier feedback.

Previous version: {feature_dir}/STEP_{N}_v{K}.md
Verifier analysis: {feature_dir}/STEP_{N}_v{K}_analysis.md

Context from prior steps:
[same as above]

COMPLETE STEP {N} Requirements:
{paste ALL requirements}

CRITICAL:
- Address ALL issues from verifier
- Meet ALL requirements from coder_prompt.md
- Maintain consistency with prior STEPs
- Stay at STRATEGY level
```

**Launch planner sub-agent:**

- Use `Task(subagent_type="Plan", model={selected_model}, prompt={built_prompt})`
- Wait for completion
- If Task fails, STOP IMMEDIATELY and report error to user

**Save and commit:**

1. Verify planner wrote output to `STEP_{N}_v{K}.md`
2. Update DIARY with entry: "STEP {N} v{K} created by planner ({model})"
3. Commit both files: `git commit -m "[step{N}] Create STEP_{N}_v{K}.md"`

### Phase 3: Codex Verifies STEP

**Select Codex model and reasoning effort:**

| STEP Type | Codex Model | Reasoning Effort |
|-----------|-------------|------------------|
| 0-3 (High complexity) | gpt-5.2 | medium |
| 4-6 (Standard) | gpt-5.1-codex | medium |
| 7 (Verification) | gpt-5.1-codex | medium |
| Extreme complexity | gpt-5.2 | high (ask user first) |

**Read COMPLETE verification requirements:**

1. Open and read entire `verifier_prompt.md` file
2. Extract ALL verification criteria for this STEP
3. Re-read `coder_prompt.md` to get complete STEP requirements again
4. Verify both extractions are substantial (>100 chars each)
5. If either looks incomplete, STOP and report - incomplete verification is CHEATING

**Build comprehensive Codex prompt:**

The prompt MUST include:
- Complete verification criteria from verifier_prompt.md
- Complete STEP requirements from coder_prompt.md
- Explicit instruction to check EVERY requirement
- Warning that selective verification is cheating

Example structure:
```
You are the VERIFICATION AGENT reviewing STEP {N} from the CODING AGENT.

Context files to read:
- {feature_dir}/STEP_{N}_v{K}.md (output to verify)
- coder_prompt.md (READ COMPLETELY for requirements)
- verifier_prompt.md (READ COMPLETELY for criteria)

COMPLETE Verification Criteria from verifier_prompt.md:
{paste ENTIRE verifier_prompt content here}

COMPLETE STEP {N} Requirements from coder_prompt.md:
{paste ALL requirements for this STEP}

MANDATORY Checks (ALL must be verified):
1. Consistency with prior STEPs (0 to {N-1})
2. Completeness per coder_prompt.md requirements (EVERY requirement)
3. Meets ALL criteria from verifier_prompt.md
4. Strategy-level (no concrete datasets, paths, code)
5. Clarity and actionability
6. No missing sections or incomplete analysis

CRITICAL:
- Verify EVERY requirement from coder_prompt.md (not a subset)
- Apply EVERY criterion from verifier_prompt.md (not a subset)
- Do NOT skip any checks
- Explicitly asking to verify something and ignoring everything else is CHEATING

Provide:
1) Analysis: Overall verdict (APPROVED or NEEDS-REVISION)
2) Strengths: What was done well
3) Issues: SPECIFIC problems with section references
4) Suggestions: How to fix each issue
5) Revised Output: Improved version if changes needed

Be thorough and critical.
```

**Execute Codex with fallback:**

Try standard execution first:
```bash
echo "{verification_prompt}" | codex exec -m {model} --config model_reasoning_effort="{effort}" --sandbox read-only > {feature_dir}/STEP_{N}_v{K}_analysis.md
```

If that fails, use fallback command:
```bash
/usr/bin/env -i HOME="$HOME" PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" no_proxy='*' bash -c 'cat << '\''VALIDATION_EOF'\''
{verification_prompt}
VALIDATION_EOF
' | codex exec -m {model} --config model_reasoning_effort="{effort}" --sandbox read-only > {feature_dir}/STEP_{N}_v{K}_analysis.md
```

If both fail, STOP IMMEDIATELY - Codex MUST work for this skill.

**Verify analysis quality:**

1. Check that analysis file was created and is not empty
2. Read the analysis file
3. Verify it's substantial (>200 characters minimum)
4. If suspiciously short, STOP - Codex did not complete full verification

**Save and commit:**

1. Prepend metadata to analysis file:
   ```markdown
   # STEP {N} v{K} - Codex Analysis
   
   **Model**: {model}
   **Reasoning**: {effort}
   **Date**: {timestamp}
   
   {original analysis content}
   ```
2. Update DIARY: "STEP {N} v{K} verified by Codex ({model}/{effort})"
3. Commit: `git commit -m "[verify] Codex analysis of STEP_{N}_v{K}"`

### Phase 4: Decision & Next Action

```python
# Parse Codex verdict
verdict = parse_verdict(analysis)  # "approved" or "needs-revision"

if verdict == "needs-revision":
    print(f"\n❌ STEP {step_num} needs revision")
    print("\nCodex Issues:")
    print_issues(analysis)
    
    # Ask user
    action = input("\nAction: (refine/skip/abort) ")
    if action == "refine":
        # Go back to Phase 2 (coder refines, increment K)
        print(f"→ Will create STEP_{step_num}_v{new_k+1}.md")
    elif action == "skip":
        print(f"→ Moving to STEP {step_num+1} despite issues")
    else:
        print("→ Aborting workflow")
        return
else:
    print(f"\n✅ STEP {step_num} APPROVED")
    
    # Update DIARY with approval
    update_diary(feature_dir, feature_id,
        f"STEP {step_num} v{new_k} APPROVED - ready for next step")
    
    git_commit(f"[approved] STEP {step_num} complete",
        [f"{feature_dir}/DIARY_{feature_id}.md"])
    
    # Ask about next step
    next_action = input(f"\nProceed to STEP {step_num+1}? (yes/no) ")
    if next_action == "yes":
        step_num += 1
        # Loop back to Phase 1
    else:
        print("→ Workflow paused")
```

## Resume Capability

The skill can resume from any state:

**Resume from Coder:**
- Latest STEP_{N}_v{K}.md exists
- Need to run verifier
- Action: Run Phase 3 (Codex verification)

**Resume from Verifier:**
- Latest STEP_{N}_v{K}_analysis.md exists
- Verifier said "needs-revision"
- Action: Run Phase 2 (coder refines with K+1)

**Resume after Approval:**
- Latest STEP_{N}_v{K}.md approved
- Ready for next step
- Action: Run Phase 1-4 for STEP_{N+1}

## Git Commit Pattern

**Commit after EVERY phase:**
- Coder output: `[step{N}] Create STEP_{N}_v{K}.md`
- Verifier analysis: `[verify] Codex analysis of STEP_{N}_v{K}`
- Approval: `[approved] STEP {N} complete`
- Setup: `[setup] Initialize {feature_id} tracking files`

**Always include DIARY in commits** to track workflow history.

## Model Selection Matrix

| STEP | Type | Coder Model | Codex Model | Codex Effort |
|------|------|-------------|-------------|--------------|
| 0 | Normalized Inputs | sonnet | gpt-5.2 | medium |
| 1 | Target Architecture | sonnet | gpt-5.2 | medium |
| 2 | Migration Strategy | sonnet | gpt-5.2 | medium |
| 3 | Contracts & Interfaces | sonnet | gpt-5.2 | medium |
| 4 | Test Strategy | sonnet | gpt-5.1-codex | medium |
| 5 | Implementation Tasks | sonnet | gpt-5.1-codex | medium |
| 6 | Per-Task Coding | sonnet | gpt-5.1-codex | medium |
| 7 | Final Verification | haiku | gpt-5.1-codex | low |

**Override for extreme complexity**: Ask user to use gpt-5 high for any step.

## Error Handling

**CRITICAL: All errors cause IMMEDIATE STOP**

### Codex Failure
```python
if codex_failed:
    print("\n❌ CRITICAL: Codex execution FAILED")
    print("Attempted: Standard codex and fallback")
    print("Codex MUST work for this skill")
    print("\nTroubleshooting:")
    print("1. Check codex is installed: which codex")
    print("2. Check API credentials: codex auth status")
    print("3. Try manual execution: echo 'test' | codex exec -m gpt-5.1-codex 'echo test'")
    print("\nSTOPPING IMMEDIATELY - cannot proceed")
    sys.exit("ABORTED: Codex not working")
```

### Missing Prompt Files
```python
if not os.path.exists("coder_prompt.md"):
    print("\n❌ CRITICAL: coder_prompt.md NOT FOUND")
    print("This file MUST exist. It defines STEP requirements.")
    print("Current directory:", os.getcwd())
    print("\nSTOPPING IMMEDIATELY")
    sys.exit("ABORTED: coder_prompt.md missing")

if not os.path.exists("verifier_prompt.md"):
    print("\n❌ CRITICAL: verifier_prompt.md NOT FOUND")
    print("This file MUST exist. It defines verification criteria.")
    print("Current directory:", os.getcwd())
    print("\nSTOPPING IMMEDIATELY")
    sys.exit("ABORTED: verifier_prompt.md missing")
```

### Sub-agent Failure
```python
try:
    coder_agent = Task(...)
except Exception as e:
    print(f"\n❌ SKILL FAILURE: Coder sub-agent failed")
    print(f"Phase: Creating STEP {step_num} v{new_k}")
    print(f"Error: {str(e)}")
    print("\nSTOPPING IMMEDIATELY")
    sys.exit(f"ABORTED: Sub-agent failed")
```

### Incomplete Verification
```python
if verification_looks_incomplete(analysis):
    print("\n❌ SKILL FAILURE: Verification appears incomplete")
    print("Analysis is suspiciously short or missing key sections")
    print("This suggests Codex did not complete full verification")
    print("Explicitly asking Codex to verify something and ignoring everything else is CHEATING")
    print("\nSTOPPING IMMEDIATELY")
    sys.exit("ABORTED: Incomplete verification")
```

### File Not Found
```python
if not os.path.exists(step_file):
    print(f"\n❌ SKILL FAILURE: Expected file not found")
    print(f"Missing: {step_file}")
    print(f"Directory: {feature_dir}")
    print(f"Contents:", os.listdir(feature_dir))
    print("\nSTOPPING IMMEDIATELY")
    sys.exit("ABORTED: File missing")
```

**NO WORKAROUNDS**: When skill fails, STOP and report to user.

## Complete Example

```python
# User wants to do STEP 4 for consumption_v1 migration

# Phase 1: Check context
feature_dir = "packages/chantek-data/docs/consumption_implementation"
feature_id = "consumption_v1"
step_num = 4

# Find what exists
# STEP_4_v0.md exists (from initial coder)
# Need to verify

# Phase 2: Skip (coder already ran)

# Phase 3: Codex verification
run_codex_verification(
    step_num=4,
    version=0,
    feature_dir=feature_dir,
    context_files=[
        f"{feature_dir}/STEP_0_v3.md",
        f"{feature_dir}/STEP_1_v1.md",
        f"{feature_dir}/STEP_2_v3.md",
        f"{feature_dir}/STEP_3_v2.md"
    ],
    model="gpt-5.1-codex",
    effort="medium"
)

# Result: needs-revision (concrete datasets violated strategy-level)

# Phase 4: Decision
# User chooses: refine

# Back to Phase 2: Coder refines
run_coder_refinement(
    step_num=4,
    prev_version=0,
    new_version=1,
    verifier_feedback=f"{feature_dir}/STEP_4_v0_analysis.md",
    model="sonnet"
)

# Output: STEP_4_v1.md (generic, no concrete datasets)
# Commit: [step4] Create STEP_4_v1.md

# Back to Phase 3: Re-verify
run_codex_verification(
    step_num=4,
    version=1,
    ...
)

# Result: approved ✅

# Phase 4: Next step
# Proceed to STEP 5
```

## Key Differences from coder-codex-verifier

| Aspect | coder-codex-verifier | step-plan-verify |
|--------|---------------------|------------------|
| **Scope** | Code implementation | Strategic planning |
| **Output** | Working code + tests | STEP documents |
| **Validation** | Tests, style, Codex review | Codex verifier only |
| **Versioning** | PLAN_v1, PLAN_v2 | STEP_{N}_v{K}.md |
| **Resumability** | Phase-based | Step + version based |
| **File suffix** | _analysis, _review | _analysis, _refined |
| **Commit pattern** | Per phase | Per output/analysis |

## When NOT to Use

❌ **Don't use when:**
- Writing actual code (use coder-codex-verifier)
- Single-step planning (too much overhead)
- Implementation details (this is strategy-level only)
- Quick iterations (commit overhead too high)

## Best Practices

1. **MANDATORY: Run pre-flight checks** before ANY work
2. **MANDATORY: Verify coder_prompt.md and verifier_prompt.md exist**
3. **MANDATORY: Test Codex before starting workflow**
4. **MANDATORY: Use complete requirements** from both prompt files
5. **MANDATORY: Stop immediately on ANY failure**
6. **Always commit** after coder output and verifier analysis
7. **Read context files** before each step (STEPs 0 to N-1)
8. **Stay strategy-level** - no concrete datasets, paths, or code
9. **Version increment** for each refinement cycle
10. **Use DIARY** to track what happened when
11. **Resume correctly** - check existing files first
12. **Codex model consistency** - use same model/effort through refinement cycles
13. **Complete verification only** - no shortcuts or "verify this one thing" cheating

## Verification Checklist

**Before marking STEP as complete, verify:**

- [ ] coder_prompt.md was read COMPLETELY
- [ ] verifier_prompt.md was read COMPLETELY  
- [ ] ALL requirements from coder_prompt.md were given to Codex
- [ ] ALL criteria from verifier_prompt.md were given to Codex
- [ ] Codex executed successfully (not error/timeout)
- [ ] Codex output is substantial (>200 chars minimum)
- [ ] Codex explicitly checked EVERY requirement
- [ ] Codex verdict is clear (APPROVED or NEEDS-REVISION)
- [ ] If NEEDS-REVISION, specific issues are listed with locations
- [ ] Analysis file committed to git
- [ ] DIARY updated with verification outcome

**If ANY checkbox is unchecked: STOP, you cheated or failed.**

This skill creates a systematic, resumable workflow for strategic planning with STRICT verification at each step.









