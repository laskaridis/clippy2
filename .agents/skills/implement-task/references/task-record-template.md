## <task id> <one line task objective>

- **Outcome:** completed | blocked. If blocked, why and what is needed to unblock.
- **Date:** <YYYY-MM-DD>
- **Branch:** <branch name>
- **Pull request:** <link>
- **Commits:** <short hashes with subjects>

### Test cases

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| <behavior under test> | <requirement or acceptance criterion id> | <file and test name> | pass / fail / not run |

### Files changed

| Path | Reason |
| --- | --- |
| <repository relative path> | <why it changed> |

### Assumptions

- <assumption or decision made without the user>. Rationale: <why this option>.

### Issues found

- **<exploration | review | CI | other>:** <issue>. Resolution: <how it was fixed, or why it was skipped or left open>.

### Verification

- `<command run>`: <result>, with a short excerpt of the relevant output.
- CI: <run link>, <status>.
- <acceptance criterion or completion criterion>: <evidence that it holds>.
