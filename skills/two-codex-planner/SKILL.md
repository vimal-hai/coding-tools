---
name: two-codex-planner
description: Orchestrates collaborative planning discussions between multiple codex agents to analyze issues, propose solutions, and iteratively refine architectural plans through debate
disable-model-invocation: true
---

# Two-Codex Planner: Collaborative Architecture Planning

**Use when**: Complex architectural issues need multiple perspectives, iterative refinement through debate, and fully documented decision history.

**Pattern**: User → Agent 1 (Analysis) → Agent 2 (Critique) → User Review → Agent 1 (Response) → Agent 2 (Refinement) → ... (repeat until convergence)

**Critical**: This is **PLANNING ONLY** - no code implementation. Use `coder-codex-verifier` for implementation after planning completes.

---

## Overview

This skill orchestrates two codex agents that debate, analyze, and collaboratively refine architectural plans through iterative critique cycles. Unlike implementation-focused skills, this is purely for architecture discussion and design.

**Key Principles**:
1. **No coding** - Only planning, analysis, proposals, and critiques
2. **Iterative refinement** - Multiple rounds of proposal → critique → response
3. **Complete documentation** - All intermediate outputs preserved in iterations/
4. **Living documents** - DIARY.md and LATEST_PLAN.md continuously updated
5. **Resumable agents** - Use `codex resume <SESSION_ID>` for context continuity

---

## When to Use

✅ **Use when:**
- Complex architectural issue requiring multiple expert perspectives
- Need iterative plan refinement through constructive debate
- Want documented history of how decisions evolved
- Problem requires deep analysis before any implementation
- Multiple valid approaches need evaluation

❌ **Don't use when:**
- Need implementation (use `coder-codex-verifier` instead)
- Problem is straightforward and doesn't benefit from debate
- Just need a single plan (use `step-plan-verify` instead)
- Time-critical decisions (too much iteration overhead)
- Simple refactoring or bug fixes

---

## Architecture

### Two Agent Roles

**Agent 1 (Proposer/Analyst)**:
- Initial problem analysis and architectural proposals
- Responds to critiques with refinements
- Integrates feedback constructively
- Maintains architectural vision

**Agent 2 (Critic/Challenger)**:
- Identifies gaps, risks, and edge cases
- Proposes alternative approaches
- Challenges assumptions constructively
- Validates architectural soundness

### Why Two Agents?

Different perspectives surface:
- Blind spots in initial proposals
- Edge cases and failure modes
- Alternative approaches worth considering
- Hidden complexity or risks
- Architectural trade-offs

---

## Workflow

### Phase 1: Setup

1. **Ask user for context**:
   ```python
   AskUserQuestion(
       questions=[{
           "question": "What is the issue/feature ID for this planning session?",
           "header": "Feature ID",
           "multiSelect": False,
           "options": [
               {"label": "Provide ID", "description": "e.g., 'chantek-ingest-fix', 'auth-refactor'"}
           ]
       }]
   )
   ```

2. **Create directory structure**:
   ```
   <output_dir>/
   ├── DIARY.md              # Summary of key changes each iteration
   ├── LATEST_PLAN.md        # Current state of the plan
   ├── FINAL_PLAN.md         # Created when planning complete
   └── iterations/
       ├── 01_agent1_initial_analysis.md
       ├── 02_agent2_critique.md
       ├── 03_agent1_response.md
       ├── 04_agent2_refinement.md
       └── ...
   ```

3. **Initialize DIARY.md**:
   ```markdown
   # Planning Diary: {FEATURE_ID}

   ## Overview
   - Issue: {Brief description or path to issue doc}
   - Start Date: {YYYY-MM-DD HH:MM}
   - Output Directory: {path}
   - Agents: 2 senior architects (codex)

   ---
   ```

4. **Initialize LATEST_PLAN.md**:
   ```markdown
   # Current Plan: {FEATURE_ID}

   **Status**: In Progress
   **Last Updated**: Iteration 0, {YYYY-MM-DD HH:MM}

   ## Problem Statement
   {From issue document or user description}

   ## Proposed Solution
   {Will be populated as planning progresses}

   ## Open Questions
   {Will be populated during iterations}
   ```

### Phase 2: Iteration 0 - Initial Analysis (Agent 1)

**Launch Agent 1** with analysis prompt:

```bash
# Create prompt file for clarity
cat > /tmp/agent1_initial_prompt.txt <<'AGENT1_PROMPT'
You are a senior software architect brought in to analyze a system issue.

Context:
- Issue document: {path to issue doc or description}
- Codebase: {relevant paths}
- Current architecture: {brief overview if known}

Your Task:
1. Read and fully understand the issue document
2. Analyze the codebase to understand current state
3. Identify root causes and architectural problems
4. Propose initial solutions with detailed rationale
5. Document specific file references and implementation approach

CRITICAL:
- You are in PLANNING phase only - DO NOT propose specific code
- Focus on architecture, patterns, and approach
- Be specific about which files/modules are affected
- Identify potential risks and edge cases
- Consider multiple approaches and evaluate trade-offs

Output Format:
# Initial Analysis

## Problem Summary
{High-level summary}

## Root Causes
{Detailed analysis with file references}

## Current Architecture Issues
{What's wrong with current approach}

## Proposed Solution
{Detailed architectural proposal}

### Approach 1: {Name}
{Description, pros, cons, complexity}

### Approach 2: {Name}
{Description, pros, cons, complexity}

### Recommended Approach
{Which one and why}

## Implementation Roadmap
{High-level phases, not detailed code}

## Risks and Considerations
{What could go wrong}

## Open Questions
{Anything unclear or needs decision}
AGENT1_PROMPT

# Execute codex: stdout (clean response) -> file, stderr (metadata) -> capture
cat /tmp/agent1_initial_prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > iterations/01_agent1_initial_analysis.md \
  2> /tmp/codex_agent1_stderr.txt

# Extract session ID from stderr
AGENT1_SESSION_ID=$(grep "session id:" /tmp/codex_agent1_stderr.txt | awk '{print $NF}')
```

**Post-Analysis Actions**:

1. **Update DIARY.md**:
   ```markdown
   ## Iteration 1 - Initial Analysis
   **Date**: {YYYY-MM-DD HH:MM}
   **Agent**: Agent 1 (Proposer)
   **Session ID**: {AGENT1_SESSION_ID}
   **Output**: iterations/01_agent1_initial_analysis.md

   **Key Points**:
   - {Bullet summary of main findings}
   - {Key architectural issues identified}

   **Proposals**:
   - Approach 1: {Brief summary}
   - Approach 2: {Brief summary}
   - Recommended: {Which approach and why}

   **Open Questions**:
   - {Question 1}
   - {Question 2}

   ---
   ```

2. **Update LATEST_PLAN.md**:
   - Copy Problem Summary section
   - Copy Recommended Approach section
   - Copy Open Questions section

3. **Commit**:
   ```bash
   git add DIARY.md LATEST_PLAN.md iterations/01_agent1_initial_analysis.md
   git commit -m "[plan] Iteration 1: Initial analysis by Agent 1"
   ```

### Phase 3: Iteration Cycle - Critique and Refinement

**For each iteration (starting from iteration 2):**

#### Step A: Agent 2 Critique

```bash
# Create Agent 2 critique prompt
cat > /tmp/agent2_critique_prompt.txt <<'AGENT2_PROMPT'
You are a senior software architect reviewing a colleague's architectural proposal.

Context:
- Issue: {issue doc path}
- Previous analysis: iterations/{latest_agent1_output}.md
- Current plan: LATEST_PLAN.md

Your Task - Be a CONSTRUCTIVE CRITIC:
1. Critically analyze the proposed solution
2. Identify gaps, missing edge cases, or overlooked risks
3. Challenge assumptions - are they valid?
4. Evaluate complexity vs benefit trade-offs
5. Propose alternative approaches where beneficial
6. Build on good ideas, don't just criticize

Focus Areas:
- Architecture soundness
- Scalability and performance implications
- Security considerations
- Maintainability and code complexity
- Edge cases and failure modes
- Integration with existing systems
- Migration/rollout strategy

Output Format:
# Critique: Iteration {N}

## Strengths of Current Proposal
{What's good about Agent 1's proposal}

## Critical Issues
### Issue 1: {Title}
**Severity**: High/Medium/Low
**Description**: {What's the problem}
**Impact**: {Why this matters}
**Recommendation**: {How to address}

### Issue 2: {Title}
...

## Missing Considerations
{Edge cases, risks, or requirements not addressed}

## Alternative Approaches
### Alternative 1: {Name}
{Description and why it might be better}
{Trade-offs compared to current proposal}

## Specific Questions
{Questions that need answers before proceeding}

## Overall Assessment
{Is the plan sound with fixes, or needs major revision?}
AGENT2_PROMPT

# Execute codex: clean output to file, capture session ID from stderr
cat /tmp/agent2_critique_prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > iterations/{iteration_num}_agent2_critique.md \
  2> /tmp/codex_agent2_stderr.txt

# Extract session ID
AGENT2_SESSION_ID=$(grep "session id:" /tmp/codex_agent2_stderr.txt | awk '{print $NF}')
```

**Post-Critique Actions**:

1. **Update DIARY.md** with Agent 2's key critiques
2. **Commit**:
   ```bash
   git add DIARY.md iterations/{iteration_num}_agent2_critique.md
   git commit -m "[plan] Iteration {N}: Agent 2 critique"
   ```

#### Step B: Agent 1 Response

```bash
# Create Agent 1 response prompt
cat > /tmp/agent1_response_prompt.txt <<'AGENT1_RESPONSE'
You are continuing the architectural planning discussion.

Context:
- Your previous proposal: iterations/{your_latest_output}.md
- Colleague's critique: iterations/{agent2_latest_critique}.md
- Current plan: LATEST_PLAN.md

Your Task - RESPOND CONSTRUCTIVELY:
1. Address each critique point-by-point
2. Acknowledge valid concerns and integrate them
3. Defend your approach where critique misunderstands
4. Refine your proposal based on feedback
5. Incorporate good alternative ideas
6. Resolve or escalate open questions

Be humble but confident:
- Accept better ideas gracefully
- Explain your reasoning when you disagree
- Show how you're addressing concerns
- Update the architectural proposal

Output Format:
# Response to Critique: Iteration {N}

## Critiques Addressed

### Critique 1: {Title from Agent 2}
**Response**: {How you're addressing this}
**Changes**: {What you're updating in the plan}
**Status**: ✅ Resolved / ⚠️ Partially resolved / 📍 Needs discussion

### Critique 2: {Title}
...

## Refined Proposal

{Updated architectural proposal incorporating feedback}

### Key Changes from Previous Version
- Change 1: {What changed and why}
- Change 2: {What changed and why}

## Disagreements (if any)
{Where you disagree with critique and why}

## Updated Implementation Roadmap
{Refined phases with more detail}

## Remaining Open Questions
{Questions still unresolved}
AGENT1_RESPONSE

# Resume Agent 1 with context continuity: clean output to file
cat /tmp/agent1_response_prompt.txt | \
  codex resume $AGENT1_SESSION_ID \
  > iterations/{iteration_num}_agent1_response.md \
  2> /tmp/codex_agent1_resume_stderr.txt
```

**Post-Response Actions**:

1. **Update DIARY.md** with key refinements
2. **Update LATEST_PLAN.md** with Agent 1's refined proposal
3. **Commit**:
   ```bash
   git add DIARY.md LATEST_PLAN.md iterations/{iteration_num}_agent1_response.md
   git commit -m "[plan] Iteration {N}: Agent 1 response and refinement"
   ```

#### Step C: User Review Checkpoint

**After each full cycle (Agent 1 → Agent 2 → Agent 1), check in with user**:

```python
# Present current state
print(f"""
{'='*80}
ITERATION {N} COMPLETE
{'='*80}

Key Outcomes:
{summary_from_diary}

Convergence Status:
- Agreements: {count of resolved issues}
- Remaining debates: {count of unresolved}
- Open questions: {count of questions}

Current Plan State:
{brief_summary_from_latest_plan}
""")

# Ask user for direction
AskUserQuestion(
    questions=[{
        "question": "What would you like to do next?",
        "header": "Next Action",
        "multiSelect": False,
        "options": [
            {
                "label": "Continue refinement (Recommended)",
                "description": "Agents will continue debating and refining the plan"
            },
            {
                "label": "Review plan details",
                "description": "Show me LATEST_PLAN.md in full"
            },
            {
                "label": "Provide feedback",
                "description": "I have input/direction for the agents"
            },
            {
                "label": "Plan is ready",
                "description": "Finalize planning and move to implementation"
            },
            {
                "label": "Focus on specific area",
                "description": "Narrow the discussion to a particular aspect"
            }
        ]
    }]
)
```

**Based on user input**:

- **Continue refinement**: Start next iteration cycle (Agent 2 critique)
- **Review plan**: Show LATEST_PLAN.md, then ask again
- **Provide feedback**: Incorporate into next agent prompt, continue
- **Plan is ready**: Go to Phase 4 (Finalization)
- **Focus on area**: Update agent prompts with narrower scope, continue

### Phase 4: Finalization

When planning is complete (user approves or convergence achieved):

1. **Create FINAL_PLAN.md**:

   ```bash
   # Create finalization prompt
   cat > /tmp/finalize_prompt.txt <<'FINALIZE_PROMPT'
   Synthesize the complete planning discussion into a final implementation plan.

   Inputs:
   - All iterations in iterations/ directory
   - LATEST_PLAN.md (current state)
   - DIARY.md (decision history)

   Create a comprehensive final plan suitable for implementation teams.

   Output Format:
   # Final Plan: {FEATURE_ID}

   ## Executive Summary
   {2-3 paragraph overview of solution}

   ## Problem Statement
   {Complete problem description}

   ## Architectural Solution

   ### High-Level Architecture
   {Architectural overview with diagrams if helpful}

   ### Design Decisions
   {Key decisions made and rationale}

   ### Rejected Approaches
   {What was considered but not chosen, and why}

   ## Detailed Implementation Plan

   ### Phase 1: {Name}
   **Goal**: {What this phase achieves}
   **Tasks**:
   1. {Specific task with file paths}
   2. {Specific task with file paths}
   **Success Criteria**: {How to know phase is complete}

   ### Phase 2: {Name}
   ...

   ## Technical Specifications

   ### Files to Modify
   {List with change descriptions}

   ### New Files to Create
   {List with purpose descriptions}

   ### API/Interface Changes
   {Any changes to public interfaces}

   ## Testing Strategy
   {How to verify each phase}

   ## Rollout Plan
   {How to deploy/migrate}

   ## Risk Mitigation
   {Remaining risks and mitigation strategies}

   ## Open Questions
   {Any remaining decisions needed}

   ## References
   {Links to relevant docs, prior art, etc.}
   FINALIZE_PROMPT

   # Execute finalization: clean output to FINAL_PLAN.md
   cat /tmp/finalize_prompt.txt | \
     codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
     > FINAL_PLAN.md \
     2> /tmp/codex_finalize_stderr.txt
   ```

2. **Update DIARY.md** with final entry:
   ```markdown
   ## Final Iteration - Plan Complete
   **Date**: {YYYY-MM-DD HH:MM}
   **Total Iterations**: {N}
   **Status**: COMPLETE ✅

   **Key Decisions**:
   - {Decision 1}
   - {Decision 2}

   **Next Steps**:
   - Proceed to implementation using `coder-codex-verifier`
   - Share FINAL_PLAN.md with implementation team
   ```

3. **Final commit**:
   ```bash
   git add FINAL_PLAN.md DIARY.md
   git commit -m "[plan] Planning complete - FINAL_PLAN.md created"
   ```

---

## Agent Resumption (Critical)

### Codex Output Format (IMPORTANT)

**Codex separates clean output from metadata**:
- **STDOUT**: Clean agent response (markdown, code, text) - THIS goes to your output file
- **STDERR**: Metadata (session ID, token usage, model info) - Extract session ID from here

**Correct pattern**:
```bash
# Initial exec: capture session ID from stderr
cat prompt.txt | codex exec -m gpt-5.2 > output.md 2> stderr.txt
SESSION_ID=$(grep "session id:" stderr.txt | awk '{print $NF}')

# Resume: stdout has clean response
cat next_prompt.txt | codex resume $SESSION_ID > next_output.md
```

**Incorrect pattern** (what NOT to do):
```bash
# ❌ WRONG: Captures thinking/metadata mixed with response
SESSION_ID=$(codex exec ... <<'PROMPT' ... PROMPT | tee output.md)
```

### Why Resume Matters

**Context Continuity**: Resuming agents preserves full conversation history, preventing:
- Repeated explanations
- Lost context from previous iterations
- Inconsistent terminology or approach
- Need to re-read all previous outputs

### Using `codex resume`

**Initial launch**:
```bash
# Create prompt file
cat > /tmp/prompt.txt <<'EOF'
Your detailed prompt here
EOF

# Execute: stdout -> clean output, stderr -> metadata
cat /tmp/prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > output.md \
  2> /tmp/codex_stderr.txt

# Extract session ID from stderr
SESSION_ID=$(grep "session id:" /tmp/codex_stderr.txt | awk '{print $NF}')
```

**Resume later**:
```bash
# Create next prompt
cat > /tmp/next_prompt.txt <<'EOF'
New instructions building on previous context
EOF

# Resume: stdout -> clean output
cat /tmp/next_prompt.txt | \
  codex resume $SESSION_ID \
  > next_output.md \
  2> /tmp/codex_stderr.txt
```

### Agent ID Tracking

Store and track both agent session IDs:

```bash
# In DIARY.md or separate tracking file
AGENT1_SESSION_ID="sess_abc123"
AGENT2_SESSION_ID="sess_def456"
```

**Resume pattern**:
```bash
# Agent 1 response to Agent 2 critique
cat agent1_response_prompt.txt | \
  codex resume $AGENT1_SESSION_ID \
  > iterations/XX_agent1_response.md

# Agent 2 next critique
cat agent2_critique_prompt.txt | \
  codex resume $AGENT2_SESSION_ID \
  > iterations/YY_agent2_critique.md
```

### When to Start Fresh Agent

Only start new agent when:
- Planning session is complete and starting new unrelated feature
- Agent is clearly confused/stuck (rare, try clarifying prompt first)
- Switching to implementation (different workflow entirely)

**Never** start new agent for continued iterations on same plan.

---

## Prompt Evolution Strategy

### Initial Prompts (Iteration 0-1)

**Broad and exploratory**:
- "Analyze the problem comprehensively"
- "Propose multiple approaches"
- "Identify all edge cases"

### Middle Iterations (2-4)

**Focused refinement**:
- "Address specific concerns about X"
- "Deep dive into Y architectural decision"
- "Evaluate trade-offs between approaches A and B"

### Late Iterations (5+)

**Convergence and synthesis**:
- "Integrate the best ideas from both approaches"
- "Resolve remaining open question about Z"
- "Finalize implementation sequence"

### Adapting Prompts

**When agents are stuck in loop**:
- Ask user for direction via `AskUserQuestion`
- Narrow focus to specific contentious point
- Request concrete examples or pseudocode

**When agents agree too easily**:
- Explicitly ask Agent 2 to challenge more deeply
- Request Agent 2 to propose alternatives
- Focus on "what could go wrong" analysis

**When complexity grows**:
- Break problem into sub-components
- Tackle one component per iteration
- Synthesize after components resolved

---

## Exit Criteria

### Plan is Ready When

✅ **Convergence achieved**:
- Agents agree on core architectural approach
- No major unresolved disagreements
- Open questions are minor details only

✅ **User approves**:
- User explicitly says "plan is ready"
- User is comfortable with level of detail

✅ **Clear roadmap exists**:
- Implementation phases well-defined
- Files to modify clearly identified
- Success criteria specified

✅ **Risks identified and mitigated**:
- Known risks documented
- Mitigation strategies defined
- Rollout plan clear

### Do NOT Exit When

❌ **Major disagreements remain**:
- Agents fundamentally disagree on approach
- Critical trade-offs not evaluated
- Security/performance concerns unresolved

❌ **Specification incomplete**:
- "To be determined" in critical areas
- Unclear integration points
- Missing error handling strategy

❌ **User uncertain**:
- User wants more iteration
- Questions about feasibility
- Concerns about risks

### Handling Circular Debates

If agents repeat same arguments for 2+ iterations:

1. **Recognize the pattern**:
   - Same points being made repeatedly
   - No new information being introduced
   - Positions entrenched

2. **Escalate to user**:
   ```python
   AskUserQuestion(
       questions=[{
           "question": "Agents have reached an impasse on {TOPIC}. How should we proceed?",
           "header": "Impasse",
           "multiSelect": False,
           "options": [
               {"label": "Choose Approach A", "description": "{pros/cons}"},
               {"label": "Choose Approach B", "description": "{pros/cons}"},
               {"label": "Prototype both", "description": "Implement small POC of each"},
               {"label": "Third option", "description": "Let me provide alternative"}
           ]
       }]
   )
   ```

3. **Incorporate decision and move forward**

---

## File Structure Reference

```
<output_dir>/
├── DIARY.md                    # Living log of all iterations
│   ├── Overview section
│   ├── Iteration 1 - Initial Analysis
│   ├── Iteration 2 - First Critique
│   ├── Iteration 3 - Response
│   └── ... (chronological log)
│
├── LATEST_PLAN.md              # Current state of the plan
│   ├── Problem Statement
│   ├── Proposed Solution (updated each iteration)
│   ├── Implementation Roadmap (refined over time)
│   └── Open Questions (tracked until resolved)
│
├── FINAL_PLAN.md               # Created only when planning complete
│   ├── Executive Summary
│   ├── Complete solution
│   ├── Detailed implementation plan
│   └── Ready for implementation handoff
│
└── iterations/
    ├── 01_agent1_initial_analysis.md    # Agent 1's first take
    ├── 02_agent2_critique.md            # Agent 2's critique
    ├── 03_agent1_response.md            # Agent 1 responds
    ├── 04_agent2_refinement.md          # Agent 2 refines
    ├── 05_agent1_synthesis.md           # Agent 1 synthesizes
    └── ... (chronological iterations)
```

### DIARY.md Format

```markdown
# Planning Diary: {FEATURE_ID}

## Overview
- Issue: {Brief description or path to issue doc}
- Start Date: {YYYY-MM-DD HH:MM}
- Output Directory: {path}
- Agents: 2 senior architects (codex gpt-5.2)

---

## Iteration 1 - Initial Analysis
**Date**: {YYYY-MM-DD HH:MM}
**Agent**: Agent 1 (Proposer)
**Session ID**: sess_abc123
**Output**: iterations/01_agent1_initial_analysis.md

**Key Points**:
- Identified root cause: {summary}
- Analyzed current architecture: {summary}

**Proposals**:
- Approach 1: {name} - {brief summary}
- Approach 2: {name} - {brief summary}
- Recommended: Approach 1 because {reason}

**Open Questions**:
- How to handle migration from old format?
- Performance implications of new approach?

---

## Iteration 2 - First Critique
**Date**: {YYYY-MM-DD HH:MM}
**Agent**: Agent 2 (Critic)
**Session ID**: sess_def456
**Output**: iterations/02_agent2_critique.md

**Critiques**:
- Security concern: {summary}
- Missing edge case: {summary}
- Performance risk: {summary}

**Counter-proposals**:
- Alternative approach: {summary}

**Questions Raised**:
- What about backward compatibility?

---

## Iteration 3 - Response to Critique
**Date**: {YYYY-MM-DD HH:MM}
**Agent**: Agent 1 (Proposer)
**Session ID**: sess_abc123 (resumed)
**Output**: iterations/03_agent1_response.md

**Changes Made**:
- Added security validation at ingestion boundary
- Handled backward compat with feature flag
- Updated perf strategy

**Remaining Questions**:
- Timeline for deprecating old format?

---

{Continue for all iterations}

---

## Final Iteration - Plan Complete
**Date**: {YYYY-MM-DD HH:MM}
**Total Iterations**: 5
**Status**: COMPLETE ✅

**Key Decisions**:
- Using Approach 1 with security enhancements from Agent 2
- Phased rollout with feature flag
- Performance monitoring during migration

**Convergence Points**:
- Both agents agreed on core architecture by iteration 4
- All security concerns addressed
- Clear implementation roadmap

**Next Steps**:
- Proceed to implementation using `coder-codex-verifier`
- Start with Phase 1 (data model changes)
- FINAL_PLAN.md contains complete specification
```

---

## Anti-Patterns (Don't Do This)

❌ **Letting agents write code**:
- This is planning only
- Code snippets are OK for illustration, not implementation

❌ **Skipping DIARY.md updates**:
- Diary is the decision trail
- Critical for understanding "why" later

❌ **Not resuming agents**:
- Starting fresh agents loses context
- Resume unless clearly needed

❌ **Ignoring user checkpoints**:
- Check in every iteration cycle
- Don't run 10 iterations without user review

❌ **Continuing when stuck**:
- Recognize circular debates
- Escalate to user for direction

❌ **Incomplete documentation**:
- Every iteration must update DIARY.md
- LATEST_PLAN.md must reflect current state

❌ **Rushing to implementation**:
- Don't exit planning prematurely
- Better to over-plan than under-plan

---

## Integration with Other Skills

**Before two-codex-planner**:
- Use `brainstorming` to clarify high-level direction
- Use `systematic-debugging` to understand root causes
- Gather context about the problem space

**After two-codex-planner completes**:
- Use `coder-codex-verifier` for implementation
- Use `executing-plans` to execute FINAL_PLAN.md
- Use `requesting-code-review` before merging

**Not compatible with**:
- Do NOT mix with implementation skills (wrong phase)
- Do NOT use for simple changes (too much overhead)

---

## Model Selection

### Planning Agents (Codex)

**Default: gpt-5.2 with medium reasoning**
- Best for architectural planning
- Strong logical reasoning
- Good at identifying trade-offs

**For extreme complexity: gpt-5.2 with high reasoning**
- Multi-package coordination
- Novel architectural patterns
- Security/performance critical
- >10 files affected

**Reasoning effort**:
- `medium`: Standard (default for 90% of cases)
- `high`: Only when absolutely necessary (expensive, slower)

### When to Use High Reasoning

Ask user explicitly for extreme complexity cases:

```python
AskUserQuestion(
    questions=[{
        "question": "This is an extremely complex architectural problem. Use high reasoning effort for deeper analysis?",
        "header": "Complexity",
        "multiSelect": False,
        "options": [
            {
                "label": "Yes - high reasoning (Recommended)",
                "description": "Thorough analysis with deep reasoning for complex architecture (slower, more expensive)"
            },
            {
                "label": "No - medium reasoning",
                "description": "Standard analysis (faster, sufficient for most cases)"
            }
        ]
    }]
)
```

---

## Example Full Session

### User Request
```
I need help planning the fix for chantek-ingest issues documented in
packages/chantek-ingest/docs/ISSUES_AND_ARCHITECTURE_COMPARISON.md

Use two-codex-planner to create a comprehensive implementation plan.
```

### Orchestrator Actions

**1. Setup**:
```bash
# Ask user
FEATURE_ID="chantek-ingest-fix"
OUTPUT_DIR="packages/chantek-ingest/docs/ingest_implementation/upgrade"

# Create structure
mkdir -p $OUTPUT_DIR/iterations
# Initialize DIARY.md and LATEST_PLAN.md
```

**2. Iteration 1 - Agent 1 Analysis**:
```bash
# Create prompt
cat > /tmp/agent1_prompt.txt <<'PROMPT'
Analyze packages/chantek-ingest/docs/ISSUES_AND_ARCHITECTURE_COMPARISON.md
{full analysis prompt}
PROMPT

# Execute: stdout -> file, stderr -> capture session ID
cat /tmp/agent1_prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > $OUTPUT_DIR/iterations/01_agent1_initial_analysis.md \
  2> /tmp/codex_stderr.txt

AGENT1_SESSION=$(grep "session id:" /tmp/codex_stderr.txt | awk '{print $NF}')
```

**3. Iteration 2 - Agent 2 Critique**:
```bash
# Create critique prompt
cat > /tmp/agent2_prompt.txt <<'PROMPT'
Critique the analysis in iterations/01_agent1_initial_analysis.md
{full critique prompt}
PROMPT

# Execute: stdout -> file, stderr -> capture session ID
cat /tmp/agent2_prompt.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > $OUTPUT_DIR/iterations/02_agent2_critique.md \
  2> /tmp/codex_stderr.txt

AGENT2_SESSION=$(grep "session id:" /tmp/codex_stderr.txt | awk '{print $NF}')
```

**4. Iteration 3 - Agent 1 Response**:
```bash
# Create response prompt
cat > /tmp/agent1_response.txt <<'PROMPT'
Respond to critique in iterations/02_agent2_critique.md
{full response prompt}
PROMPT

# Resume Agent 1: stdout -> file
cat /tmp/agent1_response.txt | \
  codex resume $AGENT1_SESSION \
  > $OUTPUT_DIR/iterations/03_agent1_response.md \
  2> /tmp/codex_stderr.txt
```

**5. User Checkpoint**:
```
=== ITERATION 1 COMPLETE ===

Key Outcomes:
- Agent 1 identified 3 major architectural divergences
- Agent 2 raised concerns about migration strategy
- Agent 1 refined approach to address backward compatibility

Current Plan:
- Unify pipeline pattern
- Fix metadata architecture with SourceInfo discriminated union
- Phased migration strategy

Continue? [Yes/Review/Provide Feedback/Finalize]
```

**6. Continue iterations** until convergence

**7. Finalize**:
```bash
# Create finalization prompt
cat > /tmp/finalize.txt <<'PROMPT'
Create FINAL_PLAN.md synthesizing all discussions
{finalization prompt}
PROMPT

# Execute: stdout -> FINAL_PLAN.md
cat /tmp/finalize.txt | \
  codex exec -m gpt-5.2 --config model_reasoning_effort="medium" \
  > $OUTPUT_DIR/FINAL_PLAN.md \
  2> /tmp/codex_stderr.txt
```

---

## Recovery and Troubleshooting

### If Codex Fails

**Test connectivity first**:
```bash
echo "test" | codex exec -m gpt-5.2 "Echo back: test"
```

**If fails, STOP IMMEDIATELY**:
- Report to user
- Do not attempt workarounds
- User must fix codex before continuing

### If Agent Gets Confused

**Clarify with explicit prompt**:
```bash
codex resume $SESSION_ID <<'CLARIFY'
Your previous output seems unclear on {TOPIC}.

Please focus specifically on:
1. {Specific question}
2. {Specific question}

Be concrete and provide specific recommendations.
CLARIFY
```

### If Planning Takes Too Long

**After 5+ iterations without convergence**:
1. Review DIARY.md for patterns
2. Identify stuck points
3. Present to user for direction
4. Consider breaking into sub-problems

---

## Cost and Performance Notes

**Cost per iteration**:
- Agent 1 analysis: ~$0.10-0.50 (depending on complexity)
- Agent 2 critique: ~$0.10-0.50
- High reasoning: 2-3x cost of medium

**Typical session**:
- 3-5 iterations for standard complexity
- 5-10 iterations for high complexity
- Total cost: $1-5 per planning session

**Time per iteration**:
- Medium reasoning: 30-60 seconds per agent
- High reasoning: 60-120 seconds per agent

**When to optimize**:
- Use medium reasoning by default
- Only escalate to high for genuinely complex cases
- Consider breaking large problems into smaller planning sessions

---

## Success Indicators

Planning is successful when:

✅ **Agents converge on solution**
✅ **All critical concerns addressed**
✅ **Clear implementation roadmap exists**
✅ **User approves and is confident**
✅ **Risks identified and mitigated**
✅ **Complete decision trail in DIARY.md**
✅ **FINAL_PLAN.md ready for implementation handoff**

Use `coder-codex-verifier` next with FINAL_PLAN.md as input.
