---
name: qa-<project>
description: |
  Project-scoped QA wrapper for <project>. Loads the project's URLs, test account, safe-action
  allowlist and known quirks, then delegates the browser run to gstack's /qa-only. Use for any QA
  of <project>.
allowed-tools:
  - Bash
  - Read
  - Grep
  - Glob
  - Skill
  - AskUserQuestion
---

# /qa-<project>: QA wrapper

This skill loads project context and then invokes `/qa-only` (report-only) or, when the user explicitly asks for fixes, `/qa`. Do NOT duplicate their logic here. Keep this file small.

## Step 1: target gate (hard stop if violated)

- Target: <https://staging.example.com or http://localhost:PORT>. If the user names any other host, stop and ask.
- Production rule: <"never run against production" or "production only, read-only">. State it back to the user before the first click.
- Credentials: read from `~/.qa/<project>.env` (a file the user created, outside the repo, never committed). If the file is missing, stop and tell the user which two lines to put in it (`QA_USER=` and `QA_PASS=`). Never print the values; never ask for them in chat.

## Step 2: context to carry into the run

- Routes to cover, in priority order: <list>.
- Flows that touch money or other people's data (read-only unless the user opts in per action): <list>.
- Known quirks that are not bugs: <list>.
- Allowlisted state-changing actions (only with explicit per-run opt-in): <list or "none">.

## Step 3: delegate

Default (report only): invoke `/qa-only` with the target, the credentials file path and the lists above. Report findings by severity with a reproduction step each.

Fix mode (only when the user typed `/qa-<project> fix`): never on a production target. Invoke `/qa` with the same target, credentials path, lists and allowlist, and add two rules it must follow: every fix is reviewed with `/codex-readonly-review` before it is committed, and no state-changing action outside the allowlist is taken to reproduce or verify a bug. A bare `/qa` without this wrapper skips the target gate; tell the user to use the wrapper instead.

Note for whoever installs this: skills that another skill delegates to via the Skill tool must stay visible (not `user-invocable-only` in `skillOverrides`), or the delegation is refused.
