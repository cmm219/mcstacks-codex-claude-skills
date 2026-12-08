---
name: claude-readonly-review
description: Use when Codex should call the user's local Claude Code CLI as a read-only second reviewer, planner, or oracle for repo diffs, scoped files, risk analysis, code review, or implementation planning; by default for implementation work, run owner-held read-only gates after plan/before code, after final diff/QA/before commit, and before PR/merge/ship, while Codex remains the only agent editing, committing, pushing, or deploying.
---

# Claude Read-Only Review

## Purpose

Use the local Claude Code CLI for a second-model review or planning pass while keeping Codex in control of the repository.

For the inline commands below, resolve the Claude CLI in this order:
`CLAUDE_CLI_PATH` if set, then `claude` on `PATH`. With an npm install on
Windows the script is also available at:

```powershell
& "$env:APPDATA\npm\claude.ps1"
```

The bundled asynchronous runner never searches `PATH`: it launches the native
executable given by `-ClaudePath` (default: the npm install's
`$env:APPDATA\npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe`).

Platform support: the runner and safety-receipt scripts in `scripts\` are
written for Windows and tested with PowerShell 7 (`pwsh`). Windows PowerShell 5.1
runs them too, but one self-test (`test-error-diagnostics.ps1`) needs `pwsh` 7.
On macOS or Linux, use the inline
commands in this skill with `claude` on `PATH`; the runner is untested there.

Default to the concrete model `claude-opus-5`; follow Model Selection for the
limited Sonnet 5 fallback and fast-mode rules.

## Model Selection

Use `claude-opus-5` by default for planning, focused reviews, diff reviews,
QA review, final approval, writing critique, and advisory loops.

Never choose a fast-mode model for this skill unless the user explicitly
overrides this rule in the same turn. If Claude Code defaults to a fast variant,
pin either `claude-opus-5` or the fallback `claude-sonnet-5`.

Do not downgrade from Opus 5 merely because a review appears routine. Review
quality is the value of this skill, and seemingly small changes can hide
important context or behavioral risk.

Use `claude-sonnet-5` only when the owner explicitly asks for it, or when Opus
5 is unavailable or rate-limited. Retry explicitly with
`--model claude-sonnet-5` (never `--fallback-model`) and record the reason in
the review notes. A Sonnet-reviewed gate is provisional: rerun final approval
on Opus 5 once available. If a Sonnet review seems underpowered or surfaces
material risk, do not treat the gate as passed.

## Session Strategy
For substantive or potentially slow reviews, use the bundled asynchronous runner instead of
holding one shell call open:

```powershell
$skill = "$env:USERPROFILE\.codex\skills\claude-readonly-review"
$run = '.\artifacts\claude-packets\2026-07-19-example\run-01'
& "$skill\scripts\invoke-review.ps1" -Mode Start `
  -Packet '.\artifacts\claude-packets\2026-07-19-example\prompt.md' `
  -RunDirectory $run `
  -SurfaceId 'plan-gate-1'

# Poll in later short tool calls. Do not wrap polling in a Start-Sleep loop.
& "$skill\scripts\invoke-review.ps1" -Mode Status -RunDirectory $run
```

`Start` launches a hidden worker and returns immediately. The worker reads the Markdown packet from
stdin, captures JSON/stdout and stderr to the run directory, and writes an exit-code marker.
`Status` returns `running`, `complete`, or `failed`; on completion it validates the session ID and
requested model before returning the result and usage. The runner pins
`--effort high`, a $1.00 per-call maximum-budget guard, and a 16,000-character
absolute result ceiling by default. Effort or budget overrides require a packet
record explaining why; the result ceiling cannot be raised. Every `Start`
requires `-SurfaceId <stable-id>`. To reuse a review session, pass
`-ResumeSessionId <id>` with the same surface ID.

`Start` also fails closed unless the explicitly configured native Claude
executable exists, its SHA-256 matches
`references/claude-cli-safety-receipt.json`, its current help states that an
empty `--tools` value disables all tools, and it rejects both an unknown tools
flag and an invalid permission mode. There is no PATH or `.cmd` fallback. A
Claude Code upgrade or relocation requires a new live zero-tool denial probe
and receipt before the runner may launch it.

Receipt refresh is manual and fail-closed. `Start` never invokes it. After an
intentional Claude Code upgrade, obtain the old hash from the current receipt
and independently compute the expected hash of the exact configured native
executable. Then run the only sanctioned refresh path with deliberate values:

```powershell
& "$env:USERPROFILE\.codex\skills\claude-readonly-review\scripts\refresh-safety-receipt.ps1" `
  -ConfirmSafetyReceiptRefresh `
  -FromSha256 '<hash pinned by the current receipt>' `
  -ExpectedSha256 '<independently verified current executable hash>'
```

The refresh refuses PATH fallback, runs bounded version and live hidden-marker
denial probes, validates the candidate through the normal runner preflight, and
atomically replaces the receipt with backup restoration on failure. Do not edit
the receipt by hand or copy a receipt from another executable.

**First run on a new machine.** The receipt shipped with this skill is a
placeholder: its pinned hash is 64 zeros and its probe fields are false, so
`Start` fails closed until you create a receipt for your own executable.
Compute the SHA-256 of the exact native `claude.exe` the runner will launch
(pass the same `-ClaudePath` to both scripts if yours is not at the npm
default), check it independently, then run the refresh with the placeholder as
the prior hash:

```powershell
$exe = Join-Path $env:APPDATA 'npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe'
(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
& "$env:USERPROFILE\.codex\skills\claude-readonly-review\scripts\refresh-safety-receipt.ps1" `
  -ConfirmSafetyReceiptRefresh `
  -FromSha256 ('0' * 64) `
  -ExpectedSha256 '<the hash printed above>'
```

The refresh makes one small live Claude call on your account (the hidden-marker
denial probe). Repeat it, with the then-current receipt hash as
`-FromSha256`, after every intentional Claude Code upgrade.

This is the default transport for Opus reviews, packet-backed reviews, and any call that may exceed
the command runner's synchronous timeout. A Markdown packet fixes input transport and quoting; it
does not shorten model generation time. Do not mistake buffered `--output-format json` silence for
a stalled model.

Treat one implementation slice or PR as one reviewer topic, but do not make its
entire gate one ever-growing conversation. A small or coherent single-surface
gate gets one authoritative Claude review. A large gate gets exactly one review
per preflight-defined disjoint chunk, each in a fresh self-contained session,
followed by one fresh bounded synthesis over compact findings, dispositions,
coverage, and QA. This is partitioned coverage, not duplicate review: passing
one chunk never triggers a second review of that same unchanged surface. A
correction may resume only the exact affected chunk session; never resume one
chunk for another chunk or for synthesis. The runner registers every validated
session to its surface ID and fails closed on an unregistered, cross-surface,
or non-reusable resume. A resume is marked non-reusable before launch and is
re-enabled only after a validated, under-threshold completion. Errors, crashes,
aborts, malformed envelopes, and cache-heavy responses therefore leave it
blocked.

Start a fresh reviewer session after the slice merges; do not carry one session
across a multi-PR phase merely because the user authorized the phase as one
batch. A batch-level plan review may have its own session, while each
implementation slice gets fresh reviewer context.

Use JSON capture for every gate. The runner fails closed on a nonzero exit, malformed JSON, missing
session ID, or wrong model. After each gate, record `usage.input_tokens`, `usage.output_tokens`,
cache tokens, and `total_cost_usd`; maintain cumulative batch totals in `STATUS.md`.

If a session ID was not captured, `--continue` may be used to resume the most
recent conversation in the current directory, but a stored `session_id` is more
reliable for long-running or multi-thread work. Do not use `--fork-session`
unless Codex intentionally wants a fresh branch of the Claude review context.

Use a fresh Claude session when:

- The user starts an unrelated topic or project.
- The prior implementation slice or PR has merged.
- The prior Claude session is cluttered, stale, confused, or anchored on a bad
  assumption.
- Beginning another disjoint large-diff chunk or the final synthesis.
- Cache-read usage has grown unusually large (80k tokens is a machine-enforced
  reset signal that makes the session non-reusable),
  especially when the retained context spans earlier surfaces rather than the
  exact correction being reviewed.
- Codex explicitly wants an independent second review that is not influenced by
  prior Claude findings.
- The user asks for a fresh reviewer.

When reusing a session, still pass a file-backed review packet for each gate.
Do not rely on Claude's memory alone; the current plan, diff, tests, and
approval question should be present in the packet.

Before every diff gate, run the size preflight in
[`references/large-diff-chunking.md`](references/large-diff-chunking.md). If any
hard threshold is exceeded, chunk the exact diff by coherent risk surface and
finish with a synthesis pass. A packet directory is the audit container; it is
not permission to concatenate the whole directory into one model request. Do
not assume a 1M Opus context option exists. Use a fresh Opus 5 session for every
disjoint chunk and another fresh Opus 5 session for synthesis. Sonnet 5 may
triage only when Model Selection allows it, and Opus must perform final
synthesis and approval.

At the plan gate, estimate implementation size before coding. Approximately
1,500 changed lines, 15 files, or three independent risk surfaces triggers a
decomposition decision, not an automatic rejection: split the implementation
or PR where contracts permit, or document why the surface is inseparable and
predefine its coherent review chunks before editing. Recheck during
implementation if the worktree materially exceeds the estimate.

After starting an asynchronous review, use the wait for independent useful
work such as running a frozen diff's full QA, validating packet coverage,
revalidating the owner-captured review fingerprint, or preparing another
already-stable review surface. Never edit the diff under active review. Do not
burn wall time in `Start-Sleep` status loops; poll briefly only when no
independent work remains.
Non-approval chunk review may overlap non-mutating QA after the diff and packet
manifest are frozen, but do not request or accept the gate's synthesis verdict
until all required QA is complete and included in the evidence.

### Codex helper-agent parallelism

For a substantive packet-backed gate (one crossing a large-diff preflight
threshold or a security, data, money, schema, deployment, or other high-risk
boundary), use Codex helper agents when the helper interface responds and
reports a free slot. Never delay the asynchronous Claude launch to set up or
wait for helpers: start the reviewer first, then assign at least one bounded,
disjoint, read-only task that shortens the remaining critical path, such as:

- inventorying risk surfaces and supplementarily rechecking the manifest/diff
  coverage that the owner completed before launch;
- independently checking QA logs, test selection, or the owner-captured frozen
  review fingerprint;
- pre-reading one non-overlapping chunk identified by the large-diff preflight
  as advisory input only—this never substitutes for Claude review of that
  chunk;
- verifying Claude findings once they return, before Codex prepares one
  consolidated correction packet.

The Codex owner remains the single gate owner: it assembles the authoritative
packet, starts the single authoritative Claude reviewer role for this gate,
uses separate sessions only for preflight-defined disjoint chunks and bounded
synthesis, evaluates all findings, makes every edit, and records the verdict.
Helper agents
are strictly read-only: no repository writes of any kind, including
`STATUS.md`, QA artifacts, generated logs, or packet files. Helpers must not
call Claude, delegate to further agents, create competing verdicts, or duplicate
the same broad repo read. Use at most two helpers per gate. Record all helper
output with explicit `helper:` provenance; never merge it into Claude's findings
record or imply Claude produced it. Helper output is best-effort: if a helper
has not returned when Claude's findings are ready, proceed and record it as
incomplete. After Claude starts asynchronously, keep helpers or the owner on
independent frozen-surface QA instead of waiting idly.
Best-effort applies only to advisory helper output. Required QA never becomes
optional because a helper stalled; the owner completes it before synthesis.

For every substantive gate, record one `STATUS.md` line per helper used: task
scope, surface inspected, start and return relative to the Claude launch, and
whether its output changed the packet or correction plan. If no helper is used,
record which applies: no slot was available, or no safe disjoint read-only task
existed. Claude subagents remain prohibited under all circumstances. Never
enable Claude's Agent/Task tools or relax `--tools=` to obtain parallelism;
this section concerns Codex helper agents only.

Keep helper assignments and returned advisory output compact: record the
bounded scope, material findings, and evidence that can change the packet or
correction plan. Do not paste raw helper transcripts into `STATUS.md`,
`REVIEW.md`, or Claude packets.

Claude Code usage is through the user's signed-in Claude account/subscription,
not OpenAI tokens. Do not assume Anthropic API-key billing unless the user
explicitly says an API key or usage-based API route is being used.

### Orchestration contract self-test

The machine-checkable contract in
[`references/orchestration-contract.json`](references/orchestration-contract.json)
pins one owner-held Claude reviewer, one review per unchanged surface, bounded
execution defaults, fresh large-diff chunk/synthesis sessions, helper limits
and permissions, pre-launch manifest/fingerprint ownership, convergence
accounting, and untracked-file freshness rules. After editing this skill, its
chunking reference, or the asynchronous runner, run:

```powershell
.\scripts\test-orchestration-contract.ps1
```

The test includes in-memory mutations for the known drift modes and must fail
closed when any of them is reintroduced.

## Authentication Preflight And Recovery

Before sending the first substantive packet in a topic batch, verify that the
Claude CLI can complete an API request. `claude auth status` is diagnostic only:
it may report `loggedIn: true` while the cached OAuth access token is expired.

Use a tiny non-interactive request as the actual health check:

```powershell
'Reply only OK.' |
  & "$env:APPDATA\npm\claude.ps1" --model claude-opus-5 --safe-mode --tools= --permission-mode dontAsk --disable-slash-commands -p
```

If the request returns `401 OAuth access token has expired`, do not retry the
review packet, change models, rewrite the packet, or treat the failure as a
Claude finding. Re-authenticate the subscription account interactively:

```powershell
claude auth login --claudeai
```

On Windows, if the current command runner cannot expose the interactive login,
open a visible PowerShell window for the owner to complete it:

```powershell
Start-Process powershell.exe -WindowStyle Normal -ArgumentList @(
  '-NoExit',
  '-Command',
  "& '$env:APPDATA\npm\claude.ps1' auth login --claudeai"
)
```

After login completes, rerun both `claude auth status` and the tiny API health
check. Resume the pending review packet only when the health check succeeds.
Never print credential files, OAuth tokens, API keys, browser storage, or
keychain contents while diagnosing authentication.

## Control Boundary

Keep this division of responsibility:

1. Codex owns repo state and all file edits.
2. Codex sends Claude diffs, scoped files, logs, or questions through the terminal.
3. Claude returns text findings or plans.
4. Codex evaluates those findings and decides what to change.
5. Claude does not edit files, run mutating commands, commit, push, deploy, or operate services.

Enforce this mechanically: every invocation in this skill must include `--safe-mode --tools=
--permission-mode dontAsk --disable-slash-commands`, regardless of the user's Claude settings.
This disables Claude's built-in tools and user/project customizations. The bundled runner also
replaces the coding-agent system prompt with a text-only reviewer prompt so Claude returns findings
instead of emitting unavailable tool calls. Do not use plan mode as the read-only boundary: it may
write Claude plan files. If the user wants Claude to edit, use a separately authorized workflow.
The safety receipt is evidence for one exact executable hash, not a permanent
claim about future Claude Code builds. Refresh it only after the documented
unknown-flag, invalid-mode, and hidden-marker denial probes all pass.

## Data Egress

Read-only means no writes. It does not mean no data egress: any context passed
to Claude Code is sent to the provider configured for the user's Claude Code
installation. Keep packets within the limits in Safety Notes.

## Preferred Review Command

Use inline commands only for small, low-risk diffs: roughly <=50 changed lines,
<=2 files, and no security/data/money/schema boundary. Otherwise build a packet.

For current uncommitted changes:

```powershell
git diff | claude --model claude-opus-5 --safe-mode --tools= --permission-mode dontAsk --disable-slash-commands -p "Read-only review: find bugs, runtime risks, security issues, and UX problems. Return findings by severity with file/line references."
```

If `claude` is not on PATH, use the explicit script:

```powershell
git diff | & "$env:APPDATA\npm\claude.ps1" --model claude-opus-5 --safe-mode --tools= --permission-mode dontAsk --disable-slash-commands -p "Read-only review: find bugs, runtime risks, security issues, and UX problems. Return findings by severity with file/line references."
```

For a focused review, narrow the diff first:

```powershell
git diff -- path/to/file.ts path/to/file.test.ts | claude --model claude-opus-5 --safe-mode --tools= --permission-mode dontAsk --disable-slash-commands -p "Read-only focused review. Return only actionable findings with file/line references."
```

## Planning Prompt

For planning before implementation, send enough context without granting write authority:

```powershell
claude --model claude-opus-5 --safe-mode --tools= --permission-mode dontAsk --disable-slash-commands -p "Advise read-only on this implementation plan. Identify risks, likely files to inspect, and a concise strategy: <context>"
```

Prefer passing precise context: relevant snippets, file paths, failing test output, or a narrowed diff. Avoid dumping unrelated repo content.

## Large Prompt Handling

For any prompt beyond the standard small-diff templates above, or longer than
roughly 30 words, create a Markdown packet and pipe that file to Claude.
The packet must contain the actual review question and the relevant context or
diff content needed for the review; do not rely on a prompt that merely points
Claude at other files unless the packet is intentionally too large and is being
processed chunk-by-chunk.

Do not rely on giant inline PowerShell heredocs for large reviews. They are
fragile because shell quoting, terminal buffers, command-line limits, and local
timeouts can fail before Claude has a chance to answer. In particular, do not
interpolate raw `git diff` output inside a PowerShell here-string. Build packet
files through the host's authorized file-edit or artifact mechanism; obey any
higher-level file-edit constraints instead of using shell redirection or
ad-hoc `Set-Content`/`Add-Content` construction.

Default transport rules:

1. **Small prompt**: inline `-p` is allowed for checks of about 30 words or fewer
   and the standard small-diff templates above. If in doubt, use a packet.
2. **Medium prompt or diff**: write a Markdown review packet file containing the
   full review question and embedded relevant diff/context, then pipe the file
   into Claude:

   Invoke the resulting file-backed packet with the bundled asynchronous runner
   shown in Session Strategy.

3. **Large prompt, transcript, log bundle, or broad diff**: run the mandatory
   preflight and chunking workflow in
   [`references/large-diff-chunking.md`](references/large-diff-chunking.md).
   Create a review packet directory, preferably under a gitignored/generated
   location such as `artifacts\claude-packets\<batch>\`, with:
   - `prompt.md`: concise task, approval criteria, and exact questions.
   - `manifest.md`: file list, byte/line counts, why each file matters, and
     the omissions list required by the content-type policy in
     `large-diff-chunking.md` (file, range/type, original size, reason).
   - `STATUS.md`: small current-state snapshot for automation.
   - `REVIEW.md`: append-mostly human timeline and findings ledger.
   - `context\...`: copied snippets, diffs, logs, or summaries split by topic.
   - `results.md`: test commands and outcomes when reviewing completed work.
   - `responses\...`: numbered Claude/Codex review responses.

   Use `review-single-file.md` only when every preflight threshold passes. Never
   send a monolithic whole-diff `packet.md` merely because the CLI can transport
   it. Each chunk request reviews its exact hunks once in a fresh session; the
   fresh synthesis session reviews compact chunk findings, dispositions,
   coverage, and QA without embedding the whole diff or prior transcripts.

4. **Re-review after fixes**: collect all findings from the pass, verify them,
   fix the valid findings together, and run the relevant tests once. Send one
   correction packet containing only changed hunks, affected context, finding
   IDs, and dispositions. Never use one round trip per finding, and never
   resend the original full diff or all prior chunks.

5. **Timeout prevention and recovery**: use `scripts/invoke-review.ps1` for packet-backed or Opus
   reviews so generation is not coupled to one shell timeout. Poll with
   separate short `Status` calls while doing independent work and keep the user
   updated. If an older synchronous call times out, run the tiny API health
   check, then restart the same file-backed packet through the asynchronous
   runner; do not shrink or split a coherent packet merely to satisfy the shell
   timeout. Split only when Claude itself reports a context/input-size error or
   the packet is genuinely too large. Treat a timeout as a transport failure,
   not as a substantive rejection.

### Convergence checkpoint

Review has no numerical cutoff that permits shipping with unresolved
actionable findings. Continue evidence-driven correction and review rounds
until the implementation and QA are clean. Planned initial chunk calls and their
required synthesis, fixed at preflight and recorded before the first call, do
not count as non-convergence. After two correction or re-review calls beyond
that planned initial sequence on one slice without closure, use a convergence
checkpoint before launching another call:
diagnose stale reviewer context, an oversized packet, unstable design,
one-finding-at-a-time corrections, or unclear dispositions; reset the session,
consolidate fixes, or decompose the surface as appropriate, then continue
reviewing.

Claude does not win by repetition. If Codex can prove a finding is wrong,
already handled, out of scope, or contrary to user constraints, state the
rejection with code/test/doc evidence in the next packet and ask Claude to
review that rationale. If the disagreement is a real product, money, data,
safety, or scope decision, stop and ask the user. Never call a gate clean while
a verified actionable finding remains open.

## Review Packet Convention

For medium, large, high-risk, or multi-round reviews, use Markdown-backed review
packets by default. Inline prompts are fine for small, low-risk checks such as
roughly <=50 changed lines, <=2 files, and no security/data/money/schema
boundary.

Recommended packet layout:

```text
  artifacts/claude-packets/YYYY-MM-DD-<slug>/
  manifest.md
  prompt.md
  STATUS.md
  REVIEW.md
  context/
    plan.md
    diff.patch
    relevant-files.md
    tests.md
  requests/
    01-chunk-01.md
    02-chunk-02.md
    03-synthesis.md
  responses/
    01-plan-review.md
    02-plan-revision.md
    03-plan-approval.md
    04-diff-review.md
    05-final-approval.md
```

Packet directory names should follow `YYYY-MM-DD-<kebab-slug>` so tooling can
sort and parse them reliably. Anything reviewing a real project diff, PR, or
implementation plan should use the project-local `artifacts\claude-packets\`
folder, not `%TEMP%`. `%TEMP%` is only for throwaway skill experiments or
one-off advisory prompts that do not need a durable audit trail.

Use `STATUS.md` as the canonical current snapshot for automation. Keep it short
and overwrite/regenerate it each gate:

```yaml
verdict: changes-requested
gate: diff-review-2
open_findings: 2
blockers: 1
last_response: responses/04-diff-review.md
tokens: gate_in=0 gate_out=0 gate_cache_read=0 gate_cache_create=0 batch_in=0 batch_out=0 batch_cache_read=0 batch_cache_create=0 batch_cost_usd=0
updated: 2026-06-04T14:22:00Z
```

Use `REVIEW.md` as the append-mostly human timeline. It should link to
`responses\` and `context\` files instead of inlining large diffs or full long
responses. Keep a findings ledger with stable IDs such as `F-001`, `F-002`, and
status tags: `fixed`, `rejected-with-evidence`, `superseded`, `blocked`, and
`follow-up`. Do not delete old findings; append status transitions with evidence
pointers to code, tests, docs, or response files.

Freshness matters. `manifest.md` should record the branch, base commit SHA,
current `HEAD`, diff capture time, file list, and a cheap review fingerprint.
Compute the fingerprint from a normalized, sorted manifest containing the
recorded base SHA and each in-scope path's status, file mode, and raw-content
SHA-256 (or a deletion marker). This stays comparable before and after commit,
unlike hashing only the current worktree diff. Source, test, migration,
documentation, and configuration files all count. Record the resulting SHA-256
in `STATUS.md`; avoid building a larger framework around it. At comparison
time, re-enumerate every tracked path that differs from the recorded base SHA,
including status, mode, and deletion changes, plus every non-ignored untracked
path. Explicitly justified out-of-scope paths may be excluded only when the same
recorded exclusion is applied at both captures. A path present in one
enumeration and absent in the other is a fingerprint mismatch. If `HEAD`, the
fingerprint, or any relevant non-ignored and non-excluded untracked path changes
after capture, regenerate the relevant packet. A stale packet must not be
treated as approval for the current diff.
When a packet directory lives inside the repository, make it ignored/generated
before capture or record it as an explicit stable exclusion at both captures so
the packet does not invalidate its own fingerprint.

After a chunk is cleared, freeze that reviewed surface. Reopen it only when a
later change affects its contracts or when correctness, security, tenancy,
money behavior, or test adequacy requires it. Optional polish and unrelated
cleanup become follow-up work instead of reopening a cleared review chunk.

Packet directories are decision aids, not source artifacts. Unless a project
explicitly wants to commit them, keep heavy packet inputs and generated response
files out of normal PR scope. If packet records are retained, prefer committing
only concise decision files (`manifest.md`, `STATUS.md`, `REVIEW.md`) and
gitignoring large regenerated context.

Use gitignore patterns that leave directories walkable so negated durable files
can be re-included:

```gitignore
# Ignore packet contents by default, but keep directories traversable.
artifacts/claude-packets/**/*
!artifacts/claude-packets/**/

# Durable decision records may be committed when useful.
!artifacts/claude-packets/**/manifest.md
!artifacts/claude-packets/**/STATUS.md
!artifacts/claude-packets/**/REVIEW.md

# Raw responses stay ignored by default; .retain marks an explicit retention decision.
!artifacts/claude-packets/**/responses/.retain
```

Retaining `responses/*.md` is opt-in, not default. Before creating
`responses\.retain`, add a `retain_responses: <reason>` line to `STATUS.md` and
scan retained responses for obvious secrets or `.env`-shaped data. Because git
ignore cannot conditionally unignore files based on a marker, retained response
files should be explicitly force-added only after the scan and justification.
Do not commit retained responses that contain secrets, credentials, tokens,
private personal data, or unrelated sensitive context.

For durable packet lifecycle, include manifest frontmatter fields such as
`status: active|merged|disputed|blocked|archived`, `created`, `last_touched`,
and `retain_until`. Routine merged packets should usually prune heavy `context\`
and ignored `responses\` after about 30 days. High-risk, disputed, or blocked
packets may retain responses longer, commonly 180 days, but should state that in
`manifest.md` or `STATUS.md`. Prefer a project prune script when a repo uses
packets regularly; until one exists, apply the same lifecycle manually before
shipping or archiving work.

Keep review packets free of secrets, `.env` contents, credentials, unrelated
personal data, and live-money artifacts unless the user explicitly asks and the
project guardrails allow it.

## Handling Results

Treat Claude output as advisory, not authoritative.

- Verify any concrete claim against the code before editing.
- Ignore suggestions that conflict with repo patterns, user instructions, or current task scope.
- Do not enter a "must obey Claude" loop. Codex owns the final engineering call and may reject a Claude finding when Codex can cite repo code, tests, product constraints, or user instructions that make the rejection defensible.
- When rejecting a Claude finding during an approval loop, state the rejection plainly in the next Claude prompt with the evidence and ask Claude to review the revised rationale instead of silently ignoring it.
- Convert valid findings into Codex-owned edits.
- Run the relevant tests or checks after applying changes when feasible.
- In the final response, mention that Claude was used as a read-only reviewer if its findings materially influenced the work.

## Default Implementation Approval Gates

When this skill is used for implementation work, default to the owner-held
gates below unless the user explicitly says to stop after one review, review
only, plan only, no loop, or otherwise limits the task. These are safety states,
not a requirement to ask Claude to re-approve byte-identical work:

1. **Gate 1 - after plan, before code edits**: send Claude a scoped
   implementation plan and QA plan. Post Claude's findings to the owner and
   pause for yes/no approval before editing files.
2. **Implementation window**: Codex implements only after Gate 1 approval.
   Claude does not edit files, run mutating commands, commit, push, deploy, or
   operate services.
3. **Gate 2 - after final diff/QA, before commit**: Codex freezes and preflights
   the final diff and manifest. Non-approval chunk review may run asynchronously
   while non-mutating planned QA finishes. Codex sends the completed command
   results before requesting synthesis; only then may synthesis approve the
   gate. Post the synthesis verdict and findings to the owner and pause for
   yes/no approval before committing. Chunk-level approval is not gate approval.
4. **Gate 3 - before PR/merge/ship**: recompute the review fingerprint and
   confirm required QA is still green. If the fingerprint is byte-identical to
   the clean Gate 2 approval—including every source and test file—and no new
   risk or failed QA appeared, Gate 2 also satisfies Claude's Gate 3 approval;
   record the match and do not call Claude again under a new gate name. If the
   fingerprint changed, tests changed, QA failed, or readiness introduces new
   risk, send a scoped final-readiness packet and obtain clean approval. Post
   the fingerprint-match record or new review result to the owner and pause
   for yes/no approval before PR/merge/ship, unless the user has explicitly
   authorized batch continuation.

During implementation and correction rounds, run focused affected tests and
any permanent contract gate directly implicated by the changed behavior, not
the complete local suite after every edit or review pass. No permanent standing
gate may be omitted from the required local ship suite. Once consolidated
review findings are resolved and the diff is otherwise stable, freeze it, run
that ship suite once, and include the evidence in final synthesis. Any later
change to reviewed content invalidates the approval fingerprint and requires
reviewer confirmation of the delta. Rerun the complete ship suite when the
change can affect executable behavior or test evidence (source, tests,
migrations, configuration, dependencies, lock files, or generated runtime
assets), or when the suite fails; documentation-only changes require their
applicable document/guard checks, not an unrelated full runtime suite. Project
instructions define the exact ship suite and post-merge cadence.

Do not trigger Claude on intermediate implementation steps. If Claude returns
required changes, blockers, APPROVED WITH CHANGES, or material cautions at a
gate, Codex may revise the plan or code and rerun that same gate. Batch all
findings from the pass, fix them together, verify once, and send one
changed-hunks-only correction packet. Continue until clean; there is no review
count that permits crossing with verified actionable findings still open.

User interruption overrides the loop. If the user says stop, pause, review only,
do not implement, or asks for a status report without continuing, stop at that
boundary and report the current approval state.

Do not loop forever on wording preferences or optional ideas. Treat only
required changes, blockers, safety issues, implementation-risk findings, and
QA-adequacy gaps as loop blockers. Record low-severity or out-of-scope
suggestions as follow-ups and keep moving. Use the convergence checkpoint after
two correction or re-review calls beyond the preflight-recorded initial
sequence without closure; it changes the review strategy, never the safety
standard.

## High-Risk Plan Approval Loop

For high-risk work such as money movement, authorization, schema migrations,
concurrency, data imports, or production deploys:

The three default implementation gates above are mandatory for high-risk work.
Use them as batch-level safety gates, not per-intermediate-step rituals. When
the user has approved a broad PRD/task list, one Gate 1 Claude plan review can
cover the whole batch if it names the intended slices/PRs and stop gates. Do
not re-run planning after every branch or PR unless the next slice introduces
materially new risk, changes the approved product/data behavior, or hits a real
blocker.

1. If Claude returns required changes, APPROVED WITH CHANGES, blocking concerns,
   or material implementation cautions, Codex must update the plan before editing
   code.
2. If the required changes stay within the user-approved scope, rerun Claude
   read-only review on the revised plan.
3. Repeat until Claude returns APPROVED with no required changes, or until Codex
   explicitly rejects a finding with code-backed reasoning.
4. If Claude identifies a scope expansion, product decision, unclear requirement,
   or high-risk behavior change, stop and show the user the issue before
   rerunning review or implementing.
5. the owner approval is required before crossing each high-risk gate unless
   the owner explicitly waives that specific gate after seeing the risk.
6. Keep the loop bounded: do not chase minor wording preferences forever. Treat
   only required changes, blockers, safety issues, and implementation-risk
   findings as loop blockers.

## High-Risk QA Review Loop

For high-risk work, include the QA plan in the original plan sent to Claude
before implementation. The QA plan should name the intended test layers, mocked
vs live behavior, no-send/send boundaries, and any production-smoke limits.

After implementation, Codex freezes and preflights the final diff and manifest.
It may overlap non-approval chunk review with non-mutating planned QA, but it
must provide the completed QA commands and results before requesting synthesis.
Ask Claude to review both implementation and QA adequacy. This is Gate 2 and
must happen before commit.

Use the same bounded loop rules as planning:

1. If Claude finds required implementation or QA gaps that are in scope, Codex
   fixes them, reruns the relevant verification, and asks Claude to review the
   updated diff/evidence.
2. If Claude requests a broader product decision, live send, production data
   write, destructive operation, or scope expansion, stop and present the issue
   to the user.
3. If Codex disagrees with a QA or implementation finding, Codex must cite the
   code path, test result, or user constraint that supports its version, then
   rerun Claude review with that rationale.
4. Present the implementation summary and QA evidence to the user at Gate 2 and
   wait for the owner yes/no approval before commit.
5. Before PR/merge/ship, recompute the fingerprint. Reuse clean Gate 2 Claude
   approval when the complete source-and-test fingerprint is identical and QA
   remains green; otherwise run the scoped Gate 3 review. Post the
   fingerprint-match record or new review result to the owner and pause for
   yes/no approval before PR/merge/ship, unless the user has explicitly
   authorized batch continuation.

During a multi-PR approved batch:

- Prefer one initial Claude plan review for the batch plus focused diff reviews
  for risky slices.
- Treat each PR-sized implementation slice as a fresh reviewer topic/session,
  even when batch autonomy means Codex continues without a user soft stop.
- Do not stop after each Claude review if findings are fixable inside scope.
  Fix them, verify, and continue to the next batch item.
- Do not re-review an unchanged, cleanly approved fingerprint under separate
  commit, PR, merge, or ship labels.
- Do not perform end-of-work control/session/archive updates after each Claude
  review or PR. Save those for the end of the approved batch or a real handoff.
- If Claude only reports low-severity or out-of-scope suggestions, record them
  as follow-ups and keep moving.

## Safety Notes

- Use read-only prompts by default.
- Pipe text into Claude; do not ask it to operate directly in the repo.
- Do not pass secrets, private tokens, `.env` contents, or unrelated personal data.
- If Claude output suggests commands, inspect them before deciding whether Codex should run them.
