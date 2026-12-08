---
type: concept
title: A read-only Codex review cannot run pytest and probes the wrong interpreter
validate: false
ingested_at: '2026-08-31T14:04:23.638Z'
source_kind: put_page
ingested_via: put_page
tags:
  - agent-tooling
  - code-review
  - codex
  - gotcha
  - pytest
---

# A read-only Codex review cannot run the suite, and probes the wrong interpreter

Two limits of the `codex-readonly-review` transport, both hit during a Python project's review gates (August 2026). Neither is a reason to stop using it - the reviews found real blocking defects both times - but both change what its output is allowed to certify.

## 1. It cannot run the suite, so it never corroborates a green

Codex's managed read-only sandbox has **no writable temp dir**, and pytest's `tmp_path` and fixture machinery need one. In one gate it collected and ran the 52 tests that touch no temp storage; the remaining 14 plus the full suite **failed to initialize** - an environment failure, not a code failure.

Consequence: the pass count in the evidence record is always **mine, not independently reproduced**. Write that sentence into the commit message rather than letting "reviewed + green" read as though the reviewer saw the green. A review that cannot execute is a reading of the code, and its verdict should be cited that way.

## 2. It probes bare `python`, not the interpreter the suite uses

Codex reported (K-103) that `alpaca-py` was installed for *neither* locally available interpreter, therefore the exhaustiveness test could not run. False, and worth disputing:

```
<project>\.venv\Scripts\python.exe -c "import alpaca"  -> 0.44.0 (pytest 9.1.1 here too)
python -c "import alpaca"                                                     -> ModuleNotFoundError
```

It had probed bare `python`. The worktree has no `.venv` of its own; the suite runs from the repo-root venv one level up. **A worktree makes this failure mode likely** - relative venv paths that hold in the main checkout do not hold in `.claude/worktrees/<name>/`.

The dispute was sustained on re-verification in a later round. The *recommendation* buried in the wrong finding was still right and was adopted: name the exact interpreter in the prompt, preflight the import, and make the test **fail rather than skip** when the SDK is absent - a skip here would have been another silent green.

**Practice:** state the absolute interpreter path in the review prompt, and treat any Codex claim about installed packages or environment as a finding to verify before accepting, at the same standard as a claim about the code. See also [[gotchas/pytest-marker-lane-can-pass-vacuously]] on skips that read as passes.

Agent-tooling hub: [[tools/agent-tooling]].
