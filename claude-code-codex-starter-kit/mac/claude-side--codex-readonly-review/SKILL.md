---
name: codex-readonly-review
version: 1.4.0
description: Run the user's local Codex CLI (gpt-6-astra, read-only sandbox) as a second-model reviewer while Claude stays the only agent that edits, commits, pushes, or deploys. Use for ANY request to get Codex/GPT input while Claude drives — "codex review", "have codex look at this", "ask codex", "what does codex think", "second opinion", "run the codex gate" — on diffs, plans, PRDs, design docs, risk analysis, or QA results. Default loop is plan review until approved, then diff/QA review until approved. Always prefer this over the generic gstack /codex wrapper. Not for reviews Claude performs itself (/code-review) and never for letting Codex edit anything. Mirror of the Codex-side `claude-readonly-review` skill and of the Windows-PC copy of this skill.
---

# Codex Read-Only Review

## Purpose

Use the local Codex CLI for a second-model review or planning pass while keeping
Claude Code in control of the repository. This is the inverse of the
`claude-readonly-review` skill the user runs when Codex is the driver: here
**Claude drives and Codex reviews, read-only**.

Codex is invoked through the `codex` CLI. If command behavior looks different
from what this skill describes, run `codex --version` and check the CLI's release
notes — flag names and config variants change between versions.

Read-only is requested with the sandbox flag:

```bash
codex exec "<prompt>" -C "<working-dir>" -s read-only -m gpt-6-astra -c 'model_reasoning_effort="medium"' -c 'mcp_servers={}' < /dev/null
```

`-s read-only` is a sandbox guardrail: it constrains Codex's filesystem writes
and sandboxed command execution. It is a backstop, not the whole enforcement
model — the prompt must STILL instruct Codex not to attempt edits, commits,
pushes, deploys, or other mutating actions, and Claude must never blindly run a
command Codex suggests (inspect it first). `< /dev/null` keeps it
non-interactive.

**Invocation on this machine (Mac) — current as of 2026-09-27, codex-cli 0.154.0:**

`codex` IS on PATH (npm global install). Verify it works before building an
expensive prompt:

```bash
codex --version            # expect: codex-cli 0.154.0 (or newer; astra needs ≥ 0.153.4)
ls ~/.codex/auth.json      # auth present → good; else run: codex login
```

- If `codex` errors with `ENOENT` on a vendored binary, the native binary is
  missing — repair with `npm install -g @openai/codex@latest`, then re-verify.
- Cheap insurance from the Windows machine's auth-wipe incident: if the shell
  env has `CODEX_API_KEY` set to an EMPTY string, unset it before calling
  (`unset CODEX_API_KEY`) — an empty key shadows file auth, causes
  `401 Missing bearer`, and on retries codex can delete `~/.codex/auth.json`.
  The Mac Bash-tool env is normally clean; this is a guard, not a known Mac
  problem. Recovery if it ever happens: `codex login`.
- Astra (`gpt-6-astra`) requires codex-cli ≥ 0.153.4; older CLIs return HTTP 400
  "The 'gpt-6-astra' model requires a newer version of Codex". Mac PATH `codex`
  is 0.154.0 (verified 2026-09-27). Terra needed ≥ 0.144.

**Auth = ChatGPT account login (Pro plan), standard tier — no API billing.**
Auth lives in `~/.codex/auth.json`, created by `codex login` (browser). Verify
with `codex login status` — "Logged in using ChatGPT" is the good state. Codex
bills against a WEEKLY rate limit on the Pro plan, not per token. **Never use
the `fast` tier**: do not pass `-c service_tier=...` and do not add a
`service_tier` line to `~/.codex/config.toml` — `"fast"` burns ~2–2.5x tokens
and `"flex"` is rejected on ChatGPT-plan auth. Standard tier = omit the key
entirely.

## Release Evidence Cadence transport (2026-08-01)

This skill is the designated review transport whenever **Claude drives** a
change batch under the Release Evidence Cadence
(`~/.codex/release-evidence-policy.md`; a repo-local
`docs/process/release-evidence-policy.md` replaces it). That binds every
review run here to the policy's hard rules:

- One consolidated correction batch per review round — never one round-trip
  per finding.
- Delta-only re-review after fixes (changed hunks + finding IDs), never the
  full diff again.
- Evidence binds to a frozen fingerprint; cleared surfaces stay frozen —
  non-correctness improvements become follow-up tasks, not review reopens.
- **Fallback when the Codex CLI is unavailable:** a single-model review by
  Claude is allowed but must be DISCLOSED as such in the review record — never
  silently substitute for the second model.

(Mac reconstruction of the PC's 2026-08-01 update; the PC copy of this skill
is canonical if they ever disagree.)

## Cost Discipline (read this)

- **Always pass `-c 'mcp_servers={}'` on every call.** The Mac
  `~/.codex/config.toml` wires in MCP servers (`node_repl`,
  `openaiDeveloperDocs`) whose tool schemas are injected into every run.
  Measured on this machine: the same trivial prompt costs **8,317 tokens** with
  the config's servers loaded vs **125 tokens** with `-c 'mcp_servers={}'` — a
  ~66x preamble. This skill only needs Codex to read text and return text.
- **Biggest lever: pipe the context in; don't send Codex fishing.** Every shell
  command Codex runs is a new API turn that re-sends the whole conversation, so
  a prompt like "verify this plan against the repo" turns into 7–8 turns and
  ~100k+ "used" (measured 2026-07-14: 127.9k for one plan review). The packet
  workflow below runs in ~1 turn at roughly packet-size cost (10–30k). Only
  allow repo exploration when the user explicitly wants Codex to independently
  fact-check claims — that's the expensive-but-thorough mode, fine occasionally
  on the Pro quota.
- On stdin-packet runs, also pass `--disable plugins --disable shell_snapshot
  --ephemeral` (verified on codex-cli 0.144.0) — see Preferred Review Commands.
- **Reporting `tokens used`:** Codex prints it at the end of every run. Surface
  it, but with context — never as a bare scary number:
  - `tokens used` = non-cached input + output. Agentic runs re-send the
    conversation every tool turn, so a repo-exploring review normally lands at
    80k–150k "used" (mostly cache-discounted re-sent input; fresh output is
    typically <10k). That range is NORMAL for that mode, not a runaway.
  - The Pro plan bills against a weekly window. When available (final
    `token_count` event in `~/.codex/sessions/...jsonl`), report `used_percent`
    too — "127.9k used, ~3% of weekly Pro quota" reads very differently.
  - Red flags are only: a single run exceeding ~300k used, or a stall past the
    stuck bounds in the wait table below.

## Shell Notes

The examples in this skill are bash/POSIX and run as-is on this machine.
**Never omit the stdin closure when running from an agent/background shell**: in
a non-TTY context `codex exec` sees stdin as piped-but-open and blocks forever
waiting for EOF — this presents as a silent hang of 10+ minutes on a trivial
prompt (verified 2026-06-09 on the Windows box; same CLI behavior here). Always
`< /dev/null` unless you are intentionally piping a packet — and when piping, do
NOT also add `< /dev/null` (the redirect wins and discards the pipe).

## Scope: global, any context

This skill is not tied to one project. Use it whenever Claude is the driver and
you want a Codex second opinion — inside a git repo, in a loose folder of files,
or with no repo at all (a pasted design doc, PRD, plan, or plain question). `-C`
is optional: point it at whatever directory gives Codex the right file context,
or omit it for a self-contained prompt that needs no local files. When the cwd
is not a git repo (or is untrusted), add `--skip-git-repo-check` or Codex may
refuse to start.

## Reasoning-Effort Selection

**Default to `gpt-6-astra` at `model_reasoning_effort="medium"` for EVERY code
review** — plan gates, diff gates, QA gates, and every re-review round of any of
them. Medium is a strong reviewer and is several times faster than high. Pass
`-m gpt-6-astra -c 'model_reasoning_effort="medium"'` explicitly on every call
so the review tier never depends on the local `~/.codex/config.toml` default
(it has been set to `"low"` before, which would silently weaken a review; it
currently reads `model = "gpt-6-astra"` / `"medium"`, but don't rely on that),
unless the user explicitly opts into a cheaper/stronger combination for that
session.

**Latency warning:** `model_reasoning_effort="high"` on a large unchunked packet
(e.g. a 1,000+ line diff sent in one shot) can take 10+ minutes of pure reasoning
time — chunk large diffs to keep each run inside the wait-table ranges below.
That cost is rarely worth it and has burned whole sessions. Never reach for high
reflexively just because something is labeled an "approval gate."

Reserve `high` for the genuinely exceptional case: a subtle money/data/tax or
security boundary where a medium pass already surfaced something ambiguous and
you need a deeper look, OR the user explicitly asks for a high-effort pass. When
you do use high, prefer running it in the background (don't block on it) and keep
the packet as small as possible.

If a medium review surfaces real but ambiguous risk on a high-stakes boundary,
rerun just the relevant (small) packet at high before treating it as approved —
don't re-run the whole diff at high.

### Round-Aware Effort Ladder (re-review rounds are cheap)

The full reasoning spend belongs on **round 1** of a gate, when Codex sees the
plan/diff for the first time. Later rounds of the SAME gate are fix-closure
checks against material it already reviewed — the savings come from sending only
the delta (changed hunks + the findings-to-verify list), NOT from downgrading the
reviewer; stay on the default tier.

- **Round 1 of a gate** (first time Codex sees this plan/diff): `gpt-6-astra`,
  `medium`. This is the default for every code review.
- **Round 2+ of the same gate** (re-review after fixing round-1 findings; the
  packet is the changed hunks + the findings-to-verify list, NOT the full
  diff): stay on `gpt-6-astra medium` by default. Only drop to `gpt-5.4 low` if
  the user explicitly opts into the cheaper ladder for that session. **Never
  drop to `gpt-5.4-mini` for any code-review work**, no matter how mechanical
  the delta looks — mini is non-code only (see Model Selection below).
- **Escalate to `high`** only if a re-review round surfaces a genuinely NEW
  finding on a money/security boundary that medium left ambiguous. Otherwise
  stay at medium.
- **Floor for code review:** `gpt-5.4` at `low` effort. Never go lower for
  anything that involves looking at code, diffs, plans-that-describe-code,
  or implementation packets. The default is well above the floor —
  `gpt-6-astra medium` — and stays there unless the user changes it.

The re-review prompt must still demand the one-line verdict
(`APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED`) and list each prior
finding ID with `FIXED / NOT FIXED / DISPUTED` so a low-effort pass has a
mechanical checklist instead of an open-ended review task.

## Model Selection (cheaper models for lighter work)

Override per call with `-m <model>` when full strength is not needed. Available
models (codex-cli 0.144.x, ChatGPT sign-in):

| Model | Cost | Use for |
| --- | --- | --- |
| `gpt-6-astra` | Current flagship | **Default for every code review** (replaced gpt-5.6-terra as default 2026-09-27, owner decision) — plan gates, diff gates, QA gates, and re-review rounds. Stay here unless the user explicitly opts into a cheaper tier for the session. Requires codex-cli ≥ 0.153.4. |
| `gpt-5.6-terra` | Previous default (~16% fewer tokens than gpt-5.5 for comparable agent work, per OpenAI) | **Previous default** (2026-07-13 → 2026-09-27). Use only when the user explicitly asks for terra. |
| `gpt-5.4` | 1x | Floor for code review. Only use when the user explicitly opts into the cheaper ladder for that session. |
| `gpt-5.4-mini` | ~0.3x of gpt-5.4 | **Non-code tasks only.** Summarizing logs, triaging which non-code files matter, formatting a transcript, transport smoke tests, second opinions on prose docs that don't propose code changes. **Do NOT use for code review, diff review, plan review of an implementation plan, or any re-review round of a code gate** — even when the delta is small and mechanical. |
| `gpt-5.3-codex-spark` | research preview, ChatGPT Pro only | Near-instant iteration; available on this account (Pro plan). Non-critical iteration only — never a code-review gate. |

Decision rule: **every code review defaults to `gpt-6-astra medium`.** Floor is
`gpt-5.4 low` if the user explicitly chooses the cheaper ladder; never go below
that for code work. Mini is reserved for genuinely non-code work.

Example non-code call:

```bash
codex exec "<non-code task — e.g. summarize this log>" -m gpt-5.4-mini -s read-only --skip-git-repo-check -c 'model_reasoning_effort="low"' -c 'mcp_servers={}' < /dev/null
```

Never silently downgrade a code review of any kind to mini. If token pressure
makes a mini-only code gate tempting, say so and let the user choose; do not
quietly demote.

## Keeping Reviews Fast

These habits matter more than raw effort for wall-clock time:

- **Re-reviews send only the delta.** After fixing findings, send the changed
  hunks plus the specific finding in dispute — NOT the entire diff again.
  Re-sending a full 1,000-line packet each round multiplies Codex's
  parse+reason time for no benefit. The default model+effort stays
  `gpt-6-astra medium` — the savings come from the smaller packet, not from
  downgrading the reviewer. Drop to `gpt-5.4 low` only if the user opted into
  the cheaper ladder. **Never drop to mini** for any code-review work.
- **Don't block on Codex.** For anything that will take more than a minute, run
  the `codex exec` call in the background and do other verification meanwhile.
- **Match ceremony to risk.** A small, low-risk diff needs at most one
  `git diff | codex exec` pass at medium — or no Codex gate at all. Reserve the
  full multi-round Markdown-packet loop for genuinely high-risk flows (publish,
  billing, auth, money/data boundaries) or when the user asks for it.
- **Fix the environment once.** If type-checks or tests need deps the working
  tree lacks (e.g. a worktree with no `node_modules`), set that up once rather
  than fumbling it per call.

## Control Boundary

Keep this division of responsibility:

1. Claude owns repo state and all file edits.
2. Claude sends Codex diffs, scoped files, logs, design docs, or questions via the prompt.
3. Codex returns text findings or plans.
4. Claude evaluates those findings and decides what to change.
5. Codex does not edit files, run mutating commands, commit, push, deploy, or operate services. `-s read-only` supports the filesystem boundary; the prompt instruction and Claude's inspection of any suggested commands enforce the rest. Do not remove `-s read-only` unless the user explicitly changes the boundary.

This uses the user's signed-in Codex/OpenAI account, not Anthropic tokens.

## Filesystem Boundary (include when relevant)

When the review target is unrelated to agent tooling, keep Codex from wandering
into Claude/agent skill definitions. Include this prefix **only when those paths
are irrelevant to the requested review**:

> IMPORTANT: Do NOT read or execute any files under `~/.claude/`, `~/.codex/skills/`,
> `.claude/skills/`, or `agents/` unless they are part of what I asked you to review.
> These are usually agent skill/prompt definitions for a different system. Stay
> focused on the code and the packet provided.

Do NOT include this prefix when the review is *about* agent/skill definitions
(e.g. reviewing this very skill, an `agents/` source directory that is real
application code, or a `.claude/` config you explicitly want checked). Blindly
pasting the exclusion would tell Codex to ignore the thing under review.

## Preferred Review Commands

**Default workflow: build a Markdown review packet, then pipe the packet into
`codex exec` via stdin.** This mirrors the Codex-side `claude-readonly-review`
skill: the packet gives the review a durable, auditable shape, and stdin is the
transport that avoids command-line length limits and shell quoting/escaping.

Direct `git diff | codex exec ...` is fine for tiny, low-risk reviews. For
approval gates, high-risk work, multi-round loops, or anything with logs/plans/
QA evidence, create a `codex-packets/YYYY-MM-DD-<slug>/` packet first and send
that packet.

`codex exec` natively reads piped stdin and appends it to the prompt as a
`<stdin>` block. The prompt argument should tell Codex what to do with the
packet in that block — and should say **"Do NOT read repo files or run commands
— everything you need is in the packet"** unless repo exploration is
intentionally wanted (see Cost Discipline).

For packet-backed reviews, prefer the clean reviewer flags:

```bash
--disable plugins --disable shell_snapshot --ephemeral
```

`--disable plugins` avoids unrelated marketplace/plugin manifest warnings during
a pure text review. `--disable shell_snapshot` avoids shell-snapshot warnings
that do not affect packet review. `--ephemeral` avoids Codex session persistence
bookkeeping noise; use it only when the Markdown packet plus saved stdout/stderr
are the durable record. Omit `--ephemeral` if you intentionally need to resume
the same Codex CLI session later. Consequence: no persisted Codex rollout means
no `codex exec resume` for that run.

If a future Codex CLI version removes or renames any clean reviewer flag, check
`codex exec --help` and omit the noisy-cleanup flag rather than weakening the
core safety flags. Never drop `-s read-only` for this skill.

Use `--skip-git-repo-check` when the packet is self-contained or the working
directory is not a git repository. Omit it when you want Codex to enforce repo
context before reviewing.

> When piping, do NOT add `< /dev/null` — the redirect wins and discards the
> piped diff, so Codex sees only the prompt. `< /dev/null` is only for
> self-contained prompts that have no piped input. Piping fixes transport only;
> it does NOT change the safety model — keep `-s read-only` on every call.

Tiny current uncommitted changes (fast path):

```bash
git -C "<repo>" diff | codex exec "You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Do NOT read repo files or run commands — review the diff in the <stdin> block. Look for bugs, runtime risks, security issues, and UX problems. Return findings ordered by severity with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="medium"' -c 'mcp_servers={}'
```

Tiny focused diff (single file):

```bash
git -C "<repo>" diff -- path/to/file.ts | codex exec "Review the focused diff in the <stdin> block. Do NOT edit or run mutating commands, and do NOT read repo files — review what is provided. Return only actionable findings with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="medium"' -c 'mcp_servers={}'
```

Packet review (preferred for approval gates and anything non-trivial):

```bash
cat "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/prompt.md" | codex exec "You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Do NOT read repo files or run commands — everything you need is in the Markdown packet in the <stdin> block. Return findings ordered by severity with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="medium"' -c 'mcp_servers={}' > "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stdout.log" 2> "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stderr.log"
```

Fallback (no pipe available): embed the packet with `$(cat ...)` in the prompt,
keeping `< /dev/null` to stay non-interactive. Use this only when stdin piping is
not an option, since `$(cat ...)` is subject to command-line length limits (see
Transport Rules):

```bash
codex exec "Review the content below. Do NOT edit or run mutating commands. Return findings by severity, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED.

$(cat /tmp/packet.md)" -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="medium"' -c 'mcp_servers={}' < /dev/null > /tmp/stdout.log 2> /tmp/stderr.log
```

Always require the final one-line verdict so the approval loop has a clear signal
to gate on.

### Alternative: the `codex review` subcommand (repo-exploring)

`codex review` is purpose-built for repo diffs and returns severity-tagged
findings (`[P1]`/`[P2]`), but it explores the repo itself (agentic, multi-turn
— expect the 80–150k cost band). Gotchas verified on this machine:

- Scope flags (`--uncommitted` / `--base <branch>` / `--commit <sha>`) are
  **mutually exclusive with a positional prompt** — `codex review --uncommitted
  "focus on X"` errors. Custom focus → use the packet/exec path instead.
- `codex review` has **no `-m` flag** (fails with `unexpected argument '-m'`).
  Set the model via `-c model="gpt-6-astra"`.

```bash
codex review --base master -c model="gpt-6-astra" -c model_reasoning_effort="medium" -c 'mcp_servers={}' 2>&1 | tail -80
```

## Transport Rules

1. **Small prompt**: inline string is fine for short focused questions.
2. **Medium/large prompt, design doc, PRD, broad diff, approval gate, or review
   loop**: create a Markdown review packet first, then **pipe it via stdin** —
   the packet arrives as a `<stdin>` block with no command-line length limit.
   Do NOT add `< /dev/null` when piping — it discards the pipe. Only if you
   cannot pipe, embed with `$(cat ...)` and keep `< /dev/null`; that inlines the
   file onto the command line, so keep it bounded (~30 KB) and always capture
   stderr to a file.
3. **Very large/unbounded**: chunk intentionally. Review chunks, dedupe findings,
   then run a final synthesis approval pass. Do not force unlimited context into
   one request.
4. **Timeout recovery**: use a generous command timeout (300000 ms). If Codex
   times out, retry once with a smaller packet; treat timeout as a transport
   failure, not a substantive rejection.

## Execution & Check-In (how to wait without hanging)

`codex exec` is slow and variable — a `high` reasoning review of a real packet
commonly takes 1-5 minutes, sometimes longer, with NO incremental output until it
finishes. A foreground call therefore looks like a hang and blocks Claude from
doing anything else. Do not sit on a blocking call hoping it returns soon.

**Default: run Codex in the background and let the completion notification wake
you.** Capture stdout/stderr to files in the packet so the run is auditable:

- Launch with `run_in_background: true` (Bash tool) — or, in a one-shot blocking
  call, ALWAYS set an explicit command timeout of `300000` ms. Never use the
  default 2-minute timeout for a `high` review; it will kill a legitimate run
  mid-flight.
- After launching in the background, do NOT poll in a tight loop and do NOT sleep
  proactively. You are notified when it completes. Spend the wait on useful
  parallel work (drafting fixes, prepping the next packet, reading related code).
- When the completion notification arrives, read the captured `stdout.log` for
  the verdict and `stderr.log` (tail) for transport/auth/plugin errors.

**Expected-runtime rule of thumb** (so you can judge "is it stuck or just
thinking?"):

| Packet size / effort | Typical wall time | Treat as stuck after |
| --- | --- | --- |
| Tiny diff, `medium` | 20-60 s | ~3 min |
| Real packet, `high` | 1-5 min | ~8 min |
| Large/chunked, `high` | 3-8 min per chunk | ~12 min per chunk |

If a run exceeds its "treat as stuck" bound with no completion, check
`stderr.log`: an empty stdout + auth/transport error there means it failed fast
and is waiting on nothing — stop waiting, fix the transport, retry. A genuinely
running Codex process will eventually emit the verdict; a wedged one will not.
When in doubt after the stuck bound, kill the background task, shrink the packet,
and retry once before escalating to the user.

## Review Packet Convention

For medium, large, high-risk, or multi-round reviews, use Markdown-backed
packets by default. Mirror the Codex-side convention but under a
`codex-packets/` folder:

```text
<packet-root>/codex-packets/YYYY-MM-DD-<kebab-slug>/
  prompt.md       # task, approval criteria, exact questions, design/diff content
  manifest.md     # files reviewed + why, capture time; git fields WHEN AVAILABLE
  STATUS.md       # canonical current snapshot (verdict, gate, open findings)
  REVIEW.md       # append-mostly timeline + findings ledger (F-001, F-002...)
  context/        # copied snippets, diffs, logs
  responses/      # numbered Codex responses (01-plan-review.md ...)
  stderr.log      # transport/auth/plugin warnings from the latest Codex call
```

`<packet-root>` is `artifacts/` inside a repo, or any scratch dir (e.g. the
session scratchpad, or `~/Documents/.../outputs/`) when there is no repo. In
`manifest.md`, include branch / base SHA / HEAD **only when reviewing a git
repo** — for loose-folder, no-repo, or pasted-doc reviews, record the source
path(s) and a content hash or timestamp instead.

Keep packets free of secrets, `.env` contents, credentials, tokens, private
personal data, and live-money artifacts unless the user explicitly allows it.
Prefer a gitignored/generated location; packets are decision aids, not source.

For completed implementation gates, `prompt.md` should include or link to:

- the current plan or approval question;
- the final diff or scoped file snippets;
- verification commands and results;
- known caveats or rejected prior findings with evidence;
- the exact final verdict line Codex must return.

## Default Approval Loop

**Verdict contract:** every gated review prompt MUST require Codex to end with
one explicit line — `APPROVED`, `APPROVED WITH CHANGES`, or `CHANGES REQUIRED` —
plus its required-changes list. The loop gates on that line; if Codex omits it,
treat the result as not-yet-approved and re-prompt for the verdict.

**KEEP LOOPING — do not stop at the first verdict. This is the whole point of
the skill.** Only ONE of these two outcomes ends a gate:

1. Codex returns a clean **`APPROVED`** with no remaining required changes, OR
2. The only thing left is a finding Claude has **explicitly rejected with
   code-backed reasoning** (see Handling Results). Claude does NOT need Codex to
   agree: re-review once to confirm the rejected finding is the ONLY item still
   open, then close the gate with the documented rejection — even if Codex
   repeats that same disputed finding.

`APPROVED WITH CHANGES` and `CHANGES REQUIRED` are **continue signals, not
exits.** When you get one: fix the verified findings (auto-fix per the rule
below — do NOT ask permission for bug fixes you and Codex agree on), then
**immediately re-review the delta** with each prior finding marked
`FIXED / NOT FIXED / DISPUTED`. Repeat until outcome 1 or 2.

Do NOT stop and hand control back to the user just to report an
`APPROVED WITH CHANGES` verdict or to ask "want me to apply these?" — that breaks
the loop. The loop runs autonomously to a clean APPROVED. The only reasons to
break out early are the universal stop conditions: a genuine product/money/scope
DECISION (not a mechanical fix), an explicit user interruption, or a failed
convergence checkpoint (below) — in those cases stop and show the user
the open disagreement.

You are NOT required to agree with Codex. It is advisory. If a finding is wrong,
reject it with cited evidence and keep looping on the corrected rationale — but
"keep looping" still applies; rejecting a finding is a documented exit path, not
a reason to silently stop.

When this skill backs implementation work, default to a two-gate loop unless the
user says review-only, plan-only, one-pass, or no-loop:

1. **Plan gate before editing**: send Codex a scoped implementation plan + QA
   plan. If Codex returns required changes, blockers, APPROVED WITH CHANGES, or
   material cautions, Claude updates the plan and reruns review until Codex
   returns APPROVED with no required changes, or Claude rejects a finding with
   code-backed reasoning. Default: every round runs on `gpt-6-astra medium`,
   delta-only on re-review. Drop to `gpt-5.4 low` only if the user explicitly
   opts into the cheaper ladder for the session. Never drop to mini.
2. **Implementation gate**: Claude implements the approved plan. Codex stays
   read-only.
3. **Diff/QA gate after implementation**: Claude runs the planned verification,
   then sends Codex the final diff + command results. Fix in-scope gaps, rerun
   verification, rerun Codex review until approved. Same default — every round
   `gpt-6-astra medium`, delta-only on re-review. The diff gate is a new gate, so
   its round 1 packet is the full diff rather than a delta.

For high-risk work (money movement, authorization, schema migrations,
concurrency, data imports, production deploys) the loop is mandatory. Use it as a
batch-level gate, not a per-PR ritual.

User interruption overrides the loop. Stop at the boundary and report state.

Convergence checkpoint (2026-07-25, replaces the old ~5-round soft cap): after
three review calls on one gate, CHECK convergence rather than counting rounds —
if the last round produced only new fixable findings, keep looping; if rounds
are re-litigating unchanged content or repeating disputes, stop and show the
user the remaining disagreement. It is a checkpoint, never a hard cap.

Also binding since the 2026-07-25 mirror pass:
- **Batched corrections per round** — apply ALL of a round's findings, then one
  delta re-review; never one round-trip per finding.
- **No re-review of unchanged approved diffs under new labels** — an approved
  chunk/diff whose content hash is unchanged is frozen; do not resubmit it.
- **Pre-code size preflight at the plan gate** — estimate the eventual diff/
  packet size before implementing, so chunking is planned, not discovered.
- **Freeze cleared chunks** — in chunked reviews, chunks that came back clean
  stay frozen unless a later change touches their content.

## Packet Content Contracts (MUST rules) — A1–A3 (2026-08-02)

Ported from the PC's QM-audit patch (`reference/qm-yc-harness-patterns`,
Codex-approved, smoke-tested live 2026-08-02: 2 rounds, 12.9k tokens, zero
agentic drift).

- **A1 — bounded packets.** Never truncate inside a changed hunk. Lockfiles /
  generated files / snapshots → stat lines only (path, +N/−M). Long logs →
  head+tail with an explicit `…[truncated — N chars]…` marker; tiny logs go in
  whole. Every packet ends with an **omissions manifest**: what was summarized,
  stat-lined, redacted (credentials ALWAYS redacted), or excluded, and why.
  **Required expansion**: security-sensitive or finding-dependent content the
  reviewer would need MUST be included in full or explicitly offered.
  Completion rule: the packet states what a clean review covers.
- **A2 — delta anchoring.** Delta rounds carry a `reviewed_sha..head_sha`
  header (or content-hash anchors `OLDHASH → NEWHASH` when there's no repo),
  the mechanical `git diff -M` hunk set, a whole-change inventory, and every
  `FIXED` claim cites the implementing hunk.
- **A3 — deterministic pre-count.** Before sending, compute a conservative
  token upper bound on the FINAL packet (chars/3 for prose, chars/2 for dense
  code, +25% margin); split only if the bound demands it — never split to
  dodge a timeout.

## Handling Results

Treat Codex output as advisory, not authoritative.

- Verify any concrete claim against the code before editing.
- Ignore suggestions that conflict with repo patterns, user instructions, or task scope.
- Do not enter a "must obey Codex" loop. Claude owns the final engineering call and may reject a Codex finding with cited code/test/doc/user-constraint evidence — state the rejection plainly and rerun review on the revised rationale rather than silently ignoring it.
- Convert valid findings into Claude-owned edits, then rerun the relevant checks.
- In the final response, mention that Codex was used as a read-only reviewer if its findings materially influenced the work, and report `tokens used` with quota context per Cost Discipline.

### Auto-fix verified findings (do not ask first)

When Codex flags something wrong and Claude independently verifies it against the
code and AGREES it is a real defect, Claude fixes it automatically in the same
turn — no "want me to fix it?" round-trip. The verification step is the gate: once
Claude has confirmed the finding is real and in scope, asking for permission to
fix a bug both Claude and Codex agree on is wasted latency. Apply the fix, rerun
the relevant tests/checks, then report what was found and what changed.

"Verified and agreed" means ALL of:
1. Claude read the actual code/line(s) Codex cited and reproduced the reasoning
   (not just trusted the summary).
2. The finding is a genuine bug/correctness/security/tenant-isolation defect, not
   a style preference or a debatable design taste call.
3. The fix is in-scope for the work already underway and does not require a new
   product/state-machine/API contract that the user hasn't seen.

**Still stop and ask FIRST — even when verified — only for genuine decisions, not
mechanical fixes:**
- Real product, money, data-loss, safety, or scope decisions.
- A fix that changes a public/state-machine contract with multiple reasonable
  options (e.g. inventing a new status value, changing an API shape, a schema
  migration) — surface the options, recommend one, let the user pick.
- A fix that conflicts with a user instruction, CLAUDE.md hard rule, or another
  agent's owned branch/worktree.

## Safety Notes

- Read-only by default (`-s read-only`); never drop it without explicit user direction.
- Pass text into Codex via the prompt; do not grant it write authority over the repo.
- Do not pass secrets, private tokens, `.env` contents, or unrelated personal data.
- Logs and diffs are common review inputs and frequently contain credentials, tokens, connection strings, or personal data. Scan and redact them before packetizing or pasting into the prompt.
- If Codex output suggests commands, inspect them before deciding whether Claude should run them. Never auto-run a Codex-suggested command.

## Changelog

- **1.4.0 (2026-09-27, Mac)** — Default reviewer switched from `gpt-5.6-terra` to
  `gpt-6-astra` at `medium` (owner decision). Every template, the effort ladder,
  the approval loop and the model table updated; terra is kept as the previous
  default (explicit request only). Astra CLI floor (≥ 0.153.4) documented. PC
  copy is canonical and still says terra until it is updated there.

- **1.3.0 (2026-08-04, Mac)** — Caught up to the PC lineage from brain records:
  Release Evidence Cadence transport section (PC 2026-08-01); convergence
  checkpoint replacing the ~5-round soft cap + Jul 25 mirror rules (batched
  corrections, frozen approved diffs, size preflight, frozen cleared chunks);
  A1–A3 Packet Content Contracts (PC 2026-08-02, QM-audit patch). Mac
  reconstruction — PC copy canonical on disagreement.
- **1.2.0 (2026-07-25, PC)** — Convergence/mirror pass from the Codex-side
  skill (not synced to Mac at the time).
- **1.1.0 (2026-07-16, PC)** — Token discipline: mandatory text-only opener,
  tokens-used reporting, 6–15k floor documented.
- **1.0.0 (2026-07-14, Mac)** — Mac copy created (mirror of PC skill with
  Mac-specific invocation + cost discipline, codex-cli 0.144.0).
