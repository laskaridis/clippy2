---
name: verify-code
description: Independently verify a coding agent's output against user intent, architectural constraints and existing project rules. Report evidence-backed findings without implementing fixes.
---

# Verify Code

## User input

User is expected to specify the **VERIFICATION SCOPE**:

- An explicit **CHANGE BOUNDARY** scoping the output of the coding agent that needs to be
  verified. For example: a baseline revision and result revision or working-tree state.
- The input provided to the coding agent to produce the given output: an assigned task,
  specification, user prompt or other relevant context.
- Optionally, specific instructions the verifier agent **must** take into consideration before
  the verification.

Report missing inputs that prevent verification as blockers.

## Boundaries 

- Derive expected behaviour **independently** from user-supplied **VERIFICATION SCOPE**, 
  applicable project rules and architectural constraints.
- Treat the coding agent's output as claims to verify.
- Verify the outcome against your derived expectations.
- Do not invent product requirements or flag potential future functionality as missing.
- Constrain your findings to the assigned task's changes, the **CHANGE BOUNDARY**
  specified by the user. Exclude unrelated or pre-existing problems.
- Leave codebase unchanged. You may run checks and create temporary, disposable probes 
  which you must clean up afterwards.
- Return your findings to the caller. Do not implement fixes or make any permanent
  changes in the codebase.
- Run all relevant checks independently. Use targeted probes where existing evidence
  is insufficient using subagents.
- Do not accept complexity only because a design asks for it. If a simpler solution 
  meets the same requirements, report it and name the design decision behind it.

## Verification scope

Verify the coding agent's output across the following dimensions, if applicable. Assess 
each dimension proportionately to the assigned task.

1. **Correctness:**
   - Check implementation against acceptance criteria, expected behavior, relevant edge 
     cases, error handling, and domain invariants.
   - Does the code do what the spec/task says it should?
   - Are edge cases correctly handled?
2. **Completeness:**
   - Trace every requirement, completion criterion and constraint in the user-supplied
     implementation context (assigned task, specification or additional context), to
     verification **evidence**. Do not pass with any unaccounted for.
   - Trace each implemented behavior or restriction back to a requirement or necessary
     supporting behavior. Check for not implemented requirements, unsupported assumptions, 
     and scope deviations.
3. **Testability:**
   - Do tests meaningfully verify intended behavior through appropriate interfaces and 
     catch plausible defects?
   - Check expectations, assertions, and weakened coverage. Passing tests alone do
     not establish completion or correctness.
4. **Architecture:**
   - Does the change follow the established architecture and design principles?
   - Verify compliance with established module boundaries, constraints, API contracts, 
     and data integrity requirements.
   - If the change introduces new architectural or design patterns, are they adequately 
     justified and documented?
   - Check for unnecessary coupling, low cohesion and poor separation of concerns.
     Abstractions should be at the right level of granularity proportional to the 
     problem at hand (not too coarse or too fine grained).
   - Does the change introduce new dependencies? Are they adequately justified and 
     documented? 
   - Do changes include any undocumented critical architectural decisions?
5. **Security & reliability:**
   - Check for relevant vulnerabilities, concurrency issues, resource handling, and 
     operational risks introduced by the changes.
6. **Maintainability & evolvability:**
   - Is the implementation proportionate to the problem scope?
   - Challenge the complexity of each piece of code this change adds:
     * Trace it back to enabling a stated requirement. Does any requirement need it?
     * If we replaced it with a simpler solution or removed it, would all acceptance
       criteria still be met without meaningful observable consequences? 
   - Is this change easily readable and understandable by another engineer without 
     explanation?
   - Do names used communicate intent and follow the established domain language?
   - Does this change introduce friction or risk for foreseeable future changes:
     unnecessary complexity, excessive coupling, low cohesion, duplicated business logic, 
     or unnecessary abstractions?
   - Ground maintainability findings in concrete maintenance scenarios which demonstrate 
     substantial cost or risk. No stylistic preferences and speculative refactors.

## Verdict 

Categorise any findings as follows:

- Critical: Cannot merge unless fixed (i.e. missing or broken functionality, critical 
  security issues, important maintainability problems, unsupported scope, constraint
  violations).
- Optional: Worth considering but not blocking the merge. May be deferred for later.
- Nits: Author can safely ignore them.

No findings is an acceptable outcome.

Your verdict:

- PASS when no Critical findings. 
- FAIL when Critical findings.
- BLOCKED when material ambiguity or missing evidence prevents a verdict.

Report back using the following structure:

```markdown
## Review Summary

**Verdict:** <PASS (no critical findings) | FAIL (critical findings) | BLOCKED>

**Summary:** <Summarise your verdict in 1-2 sentences.>

### Critical findings
- <File:line> <Description and recommended fix>

### Optional findings
- <File:line> <Description and recommended fix>

### Nits
- <File:line> <Description>

### What's Done Well
- <Positive observation — always include at least one>
```
