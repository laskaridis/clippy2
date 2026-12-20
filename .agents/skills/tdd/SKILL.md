---
name: tdd
description: "Guide coding agents through test-driven development for code changes. Use when implementing a coding task that comes with acceptance criteria and test scenarios, or when the user asks for TDD."
---

# TDD

Use this skill to write verifiable, clean production code.

## Input

This skill expects at minimum the following to be provided by the user:

- A task to implement with clear acceptance criteria, and constraints.
- A list of test scenarios collectively cover the provided acceptance criteria.

Treat the information provided to you as a starting point. Explore the codebase as needed.

## Workflow

1. **Write a failing test.**

- Pick one, next highest priority test scenario to implement from that list.
- When practically possible, prioritize test scenarios that may incurr the highest technical or product risk first. 
- Follow closely the instructions in `references/testing-guidelines.md`. 
- Don't assume it fails, run the narrowest relevant test command and capture the failure. Make sure it demonstrates 
  the missing behavior, not an unrelated failure.

2. **Make the test pass.**

- Write code to make he test pass.
- Follow closely the instructions in `references/coding-guidelines.md`.
- Avoid broad rewrites, speculative abstractions, unrelated cleanup, or extra behavior not covered by the test.
- Don't assume it passes, verify by running the narrowest relevant verification command.

3. **Repeat.**

- Continue to step 1 with the next test scenario, reassessing the scenario list if new or edge cases emerge.
- Stop if there are no more test scenarios in the list.
- At completion, run the broader relevant test suite and investigate any failures before reporting success.

## Reporting

When summarizing your work, include:

- A summary of your change made to satisfy the test scenarios.
- Any additional test scenarios added during implementation, traced back to the corresponding acceptance criterion.
- Evidence that the requested task has been implemented successfully and that works.
