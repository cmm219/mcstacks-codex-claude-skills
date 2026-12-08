---
project: <project-name>
type: codex-guardrails
updated: <YYYY-MM-DD>
---
# Guardrails

Durable traps for any assistant (Claude or Codex). Not current state: that is `STATE.md` / `TASKS.md`. Add a line only when something actually bit you and would bite again. Keep each line actionable.

## Testing
- Which machine or environment tests must run on, and which they must never run on.
- "Test the commit, not the tree": commit first, then run the ship check.

## External services
- Rate limits you hit, modes that expire (for example a Google app left in Testing mode), quirks of the API you are talking to.

## Process
- Classify risk first (money, other people's data, deploys, auth = HIGH: own PR, full checks, Codex review).
- Claim versions with the script; never hand-edit `VERSION`.
- Record a deploy only after it actually happened.
