---
name: claude-readonly-review
version: 1.3.2
description: Use when Codex should call the user's local Claude Code CLI as a read-only second reviewer, planner, or oracle for repo diffs, scoped files, risk analysis, code review, or implementation planning while Codex remains the only agent editing, committing, pushing, or deploying.
---

# Claude Read-Only Review

## Purpose

Use the local Claude Code CLI for a second-model review or planning pass while keeping Codex in control of the repository.

Use `claude` from `PATH` first. On the author's Windows machine, Claude is also available at:

```powershell
$env:APPDATA\npm\claude.ps1
```

On macOS, install/auth Claude Code so this works from the repo checkout:

```bash
claude --version
```

The command templates below assume Claude Code supports `--model`, `--effort`,
`--tools`, and `--no-session-persistence` (verified on Claude Code 2.1.170). If an older
machine rejects one of these flags, run `claude --help` and fall back to the
same prompt without the unsupported option.

## macOS: Keychain + Codex sandbox (2026-09-26)

**Symptom (Codex only):** `claude auth status` → `loggedIn:false`,
`authMethod:none`, and reviews fail with `Not logged in · Please run /login`,
while Terminal shows `claude.ai` / `max`. Do NOT re-login, switch to an API key,
use `claude setup-token`, or run Codex with `danger-full-access` to "fix" this.

**Root cause (observed on this Mac: Claude Code 2.1.251, Codex app codex-cli
0.155.0-alpha, workspace-write thread with network off; re-verified unchanged on
Claude Code 2.1.283, 2026-09-27):** Claude Code stored its
Max OAuth login only in the login Keychain (no `~/.claude/.credentials.json`).
Codex's Seatbelt profile allowed the Keychain IPC
(`mach-lookup com.apple.SecurityServer`) only in its network-enabled block, so
with network off Claude could not read the credential (or reach the API). In an
approval-`never` thread Codex also cannot ask to escalate, so nothing can grant
it. Re-check this if Claude Code or Codex versions change. The Windows PC stores
the credential in a file, so it never hit this.

**Fix (owner-approved 2026-09-26): one fixed-shape wrapper, escalated.**
`$HOME/.local/bin/claude-readonly-review` accepts **no arguments** (exit 2
otherwise) and always runs, from the empty `/var/empty` with a stripped
environment:
`claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json --safe-mode --strict-mcp-config`.
Because the escalated process runs outside Seatbelt, the wrapper, not the
prompt, holds the boundary: appended flags are refused, and `--safe-mode` +
the neutral cwd stop workspace hooks, `.mcp.json`, and CLAUDE.md that the
sandboxed caller could write from being loaded. (A plain `claude -p` run in a
workspace with a `.claude/settings.json` hook DID fire the hook; the wrapper did
not.) The wrapper lives outside every Codex writable root. Verify it is
unchanged before approving.

Persisted rules in `~/.codex/rules/default.rules`, added only through Codex's
"always allow" approval prompt, never hand-written:

```text
prefix_rule(pattern=["/Users/<your-username>/.local/bin/claude-readonly-review"], decision="allow")
prefix_rule(pattern=["claude", "auth", "status"], decision="allow")
```

Mac invocation (Codex caller):

```bash
cat /tmp/claude-review-context.md | "$HOME/.local/bin/claude-readonly-review"
```

Operating rules on the Mac:

1. Pick the path from the thread's actual sandbox + approval settings:
   - **Full access (`danger-full-access`)**, any approval policy: there is no
     sandbox, so Keychain and network are reachable. Run the preflight and the
     wrapper directly, with no escalation parameter.
   - **Sandboxed (workspace-write/read-only) + approvals on-request**: run both
     with `sandbox_permissions: "require_escalated"` (rules below).
   - **Sandboxed + approvals `never`** (e.g. heartbeat/automation threads):
     report "Claude review blocked: sandbox cannot reach Keychain/network" and
     stop. Do not work around it.
2. Preflight: `claude auth status`. Expect `loggedIn:true`,
   `authMethod:claude.ai`, `subscriptionType:max`.
3. Always use the wrapper, in every mode, including Full access. Never run or
   escalate a raw `claude -p`, never add arguments, and never edit the wrapper
   from Codex.
4. **PROVISIONAL (pending first in-Codex verification):** whether the persisted
   rule auto-approves the `cat … |` pipeline form at runtime is not yet proven.
   If Codex still prompts every time, approve per run and report it. Do not
   widen the rule (e.g. to bare `claude`).
5. If Claude reports an expired/refresh auth error from Codex, report it. The
   owner re-runs `claude` in Terminal. Never extract or move credentials.

Rollback: delete the two prefix_rule lines above from
`~/.codex/rules/default.rules`, and delete
`$HOME/.local/bin/claude-readonly-review`.

## Release Evidence Cadence transport (2026-08-01)

This skill is the designated review transport whenever **Codex drives** a
change batch under the Release Evidence Cadence
(`~/.codex/release-evidence-policy.md`; a repo-local
`docs/process/release-evidence-policy.md` replaces it). Hard rules that bind
every review run here: one consolidated correction batch per round; delta-only
re-reviews (changed hunks + finding IDs, never the full diff again); evidence
binds to a frozen fingerprint; cleared surfaces stay frozen.

**Transport mechanics (from the 2026-07-19 timeout gotcha):** a synchronous
`claude --output-format json -p` pipe buffers output until the model finishes,
so long reviews look idle and get killed by caller timeouts. The PC solves
this with an async file-backed runner (`scripts/invoke-review.ps1`,
`-Mode Start` then poll `-Mode Status`; always finalize via Status — reading
`response.json` directly skips session registration and breaks resume). That
runner is PowerShell and has NO Mac port yet: on this Mac keep packets
bounded, prefer short synchronous runs, and split packets only for genuine
context-size errors — not to dodge a shell timeout. Do not use
`--permission-mode plan` as a read-only boundary (it can still write under the
plans directory); combine a read-only prompt with an empty tool list and a
text-only reviewer system prompt.

(Mac reconstruction of the PC's 2026-08-01 update; the PC copy of this skill
is canonical if they ever disagree.)

## Review efficiency contracts (2026-07-25, Claude-reviewed)

Binding rules from the PC's efficiency pass (Mac reconstruction from the
agent-tooling hub; PC copy canonical):

- **Session-per-slice reviewer isolation** — each review slice gets its own
  reviewer session; never let one session's context bleed across slices.
- **Convergence checkpoint after three calls** — a checkpoint, never a cap:
  keep looping while rounds surface new fixable findings; stop and surface to
  the owner when rounds re-litigate unchanged content.
- **Batched changed-hunks-only corrections** — apply all of a round's findings,
  then one delta re-review of only the changed hunks.
- **Review fingerprint** — base SHA + sorted path/status/mode/content hashes,
  re-enumerated at comparison time; a clean Gate 2 at an unchanged fingerprint
  satisfies Gate 3 (Owner pause retained).
- **Pre-code size preflight** — estimate packet/diff size before implementing.
- **Frozen cleared chunks** — clean chunks stay frozen unless later changes
  touch their content.
- **No sleep/polling loops** — wait on files/notifications, not timed sleeps.

## Content-type policy (A1, 2026-08-02)

Packets never truncate inside a changed hunk. Lockfiles/generated/snapshots →
stat lines only. Long logs → head+tail with an explicit
`…[truncated — N chars]…` marker; tiny logs included whole. Credentials always
redacted. Every packet carries an omissions manifest (what was summarized /
stat-lined / redacted / excluded, and why); security-sensitive or
finding-dependent content must be included in full or explicitly offered.

## Control Boundary

Keep this division of responsibility:

1. Codex owns repo state and all file edits.
2. Codex sends Claude diffs, scoped files, logs, or questions through the terminal.
3. Claude returns text findings or plans.
4. Codex evaluates those findings and decides what to change.
5. Claude does not edit files, run mutating commands, commit, push, deploy, or operate services unless the user explicitly asks for that boundary to change.

This uses the user's Claude/Anthropic account, not OpenAI tokens.

## Preferred Review Command

Use Opus at medium effort for routine reviews. The `opus` alias resolves to the
Opus model that the installed Claude Code version maps it to (observed:
2.1.251 → `claude-opus-5`, 2.1.283 → `claude-opus-5-5`, Mac, 2026-09-27) without
pinning a brittle model ID. Future CLI updates may change the mapping. The alias is capped by the CLI version: 2.1.251 resolved `opus` to Opus 5 and
rejected `claude-opus-5-5` ("version 2.1.280 or newer is required"). To get a
newer Opus, run `claude update`; don't pin a model ID. **On the Mac, when Codex is
the caller, use the fixed wrapper in the macOS section instead of these raw
templates.**
Put instructions and the diff in a Markdown context file, then pass it over
standard input. Recent Claude Code releases do not reliably accept a positional
prompt after `--tools ""`.

```bash
cat /tmp/claude-review-context.md | claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

If `claude` is not on PATH on Windows, use the explicit script:

```powershell
Get-Content -Raw C:\temp\claude-review-context.md | & "$env:APPDATA\npm\claude.ps1" -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

For a focused review, narrow the diff first:

```bash
cat /tmp/claude-review-context.md | claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

## High-Risk Opus Review

Use Opus for architecture, security, money movement, authorization, migrations, concurrency, production deploy plans, or any review where judgment quality matters more than speed/cost:

```bash
cat /tmp/claude-review-context.md | claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

Use the `opus` alias instead of pinning an internal version such as `claude-opus-4-8`; Claude Code resolves it to the best available Opus model for the user's account.

## Planning Prompt

For planning before implementation, send enough context without granting write authority:

```bash
cat /tmp/claude-review-context.md | claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

Prefer precise context: relevant snippets, file paths, failing test output, or a narrowed diff. Avoid dumping unrelated repo content.

For large context, use stdin instead of one huge shell argument:

```bash
{
  cat /tmp/claude-review-context.md
} | claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json
```

If a review hangs, stop the single `claude -p` process and retry once with less context. On systems with GNU coreutils, wrap long reviews with `timeout 120s` or `gtimeout 120s`; otherwise monitor the process and kill only that review command if it stalls.

## Handling Results

Treat Claude output as advisory, not authoritative.

- Verify any concrete claim against the code before editing.
- Ignore suggestions that conflict with repo patterns, user instructions, or current task scope.
- Convert valid findings into Codex-owned edits.
- Run relevant tests or checks after applying changes when feasible.
- Mention Claude read-only review in the final response if its findings materially influenced the work.

## High-Risk Plan Approval Loop

For high-risk work such as money movement, authorization, schema migrations, concurrency, data imports, or production deploys:

Use this as a batch-level safety gate, not a per-PR ritual. When the user has approved a broad PRD/task list, one Claude plan review can cover the whole batch if it names the intended slices/PRs and stop gates. Do not re-run planning after every branch or PR unless the next slice introduces materially new risk, changes the approved product/data behavior, or hits a real blocker.

1. If Claude returns required changes, APPROVED WITH CHANGES, blocking concerns, or material implementation cautions, Codex must update the plan before editing code.
2. If the required changes stay within the user-approved scope, rerun Claude read-only review on the revised plan.
3. Repeat until Claude returns APPROVED with no required changes, or until Codex explicitly rejects a finding with code-backed reasoning.
4. If Claude identifies a scope expansion, product decision, unclear requirement, or high-risk behavior change, stop and show the user the issue before rerunning review or implementing.
5. Keep the loop bounded: do not chase minor wording preferences forever. Treat only required changes, blockers, safety issues, and implementation-risk findings as loop blockers.

During a multi-PR approved batch:

- Prefer one initial Claude plan review for the batch plus focused diff reviews for risky slices.
- Do not stop after each Claude review if findings are fixable inside scope. Fix them, verify, and continue to the next batch item.
- Do not perform end-of-work control/session/archive updates after each Claude review or PR. Save those for the end of the approved batch or a real handoff.
- If Claude only reports low-severity or out-of-scope suggestions, record them as follow-ups and keep moving.

## Safety Notes

- Use read-only prompts by default.
- Pipe text into Claude; do not ask it to operate directly in the repo.
- Do not pass secrets, private tokens, `.env` contents, or unrelated personal data.
- If Claude output suggests commands, inspect them before deciding whether Codex should run them.

## Changelog

- **1.3.2 (2026-09-27, Mac)** — Claude Code updated 2.1.251 → 2.1.283, so `opus`
  now resolves to `claude-opus-5-5`, with no wrapper or command change. Documented
  that the alias is capped by CLI version (update the CLI, don't pin). Re-verified
  on 2.1.283: sandbox Keychain behavior, wrapper arg rejection, and wrapper hook
  isolation are unchanged.

- **1.3.1 (2026-09-26, Mac)** — Mac Codex auth fix: documented the observed
  Keychain + Seatbelt root cause, and added the fixed-shape escalated wrapper
  (`~/.local/bin/claude-readonly-review`: no args, tool-less, `--safe-mode`,
  neutral cwd, stripped env) plus its two owner-approved prefix rules and the
  on-request-thread requirement. Runtime rule matching for the pipe form is
  PROVISIONAL until the first in-Codex verification. Updated the `opus` alias
  note. The Claude process stays tool-less, but when escalated it runs outside
  Codex's sandbox; the wrapper is the boundary. Codex-reviewed (gpt-6-astra).

- **1.3.0 (2026-08-04, Mac)** — Caught up to the PC lineage from brain records:
  Release Evidence Cadence transport section (PC 2026-08-01); Jul 25 review
  efficiency contracts (session-per-slice, convergence checkpoint, fingerprint,
  batched corrections, preflight, frozen chunks, no polling); A1 content-type
  policy (PC 2026-08-02). Mac reconstruction — PC copy canonical; the PC's
  async runner (invoke-review.ps1) has no Mac port yet.
- **1.2.0 (2026-07-25, PC)** — Efficiency pass, Claude-reviewed (not synced to
  Mac at the time).
- **1.0.0 (2026-07-14, Mac)** — Mac copy created.
