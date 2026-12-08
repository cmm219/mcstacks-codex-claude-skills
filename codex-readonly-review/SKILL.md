---
name: codex-readonly-review
version: 2.3.1+public
description: Codex second opinion while Claude drives — read-only Codex CLI review of plans, diffs, or docs, looping until no BLOCKING finding is open (never asks the owner mid-loop). Use for any ask-codex/codex-review request; prefer over the generic /codex wrapper. Never lets Codex edit.
---

# Codex Read-Only Review

## Driver Direction (read this first)

This is a **Claude Code skill**, not a Codex skill. It is the mirror of
`claude-readonly-review`:

- `claude-readonly-review` (Codex skill): **Codex drives, Claude reviews.**
- `codex-readonly-review` (this skill): **Claude drives, Codex reviews.**

Install it into your Claude Code skills directory as
`~/.claude/skills/codex-readonly-review/` (the commands below assume that
path), not into the Codex skills directory. The McStacks setup scripts
intentionally skip this folder when installing Codex skills.

**Platform:** the wrapper scripts in `scripts/` were built and tested on
Windows with PowerShell 7. They have not been run on macOS or Linux; there,
`resolve-codex.ps1` will not find a binary, so pass `-Codex <path-to-codex>`
to `codex-review-run.ps1` or use the raw command templates.

**Model ids and CLI versions** below are the ones this skill was last verified
with. They change often: check `codex --version` and your account's model list,
and edit the routing table to match.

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
codex exec "<prompt>" -C "<working-dir>" -s read-only -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"' < /dev/null
```

`-s read-only` is a sandbox guardrail: it constrains Codex's filesystem writes
and sandboxed command execution. It is a backstop, not the whole enforcement
model — the prompt must STILL instruct Codex not to attempt edits, commits,
pushes, deploys, or other mutating actions, and Claude must never blindly run a
command Codex suggests (inspect it first). `< /dev/null` keeps it
non-interactive.

**Invocation on Windows.** Minimum CLI: codex-cli 0.166.0, which the `gpt-6.2-*`
models below require (recent runs used 0.167.0). The path details below were
checked on 0.162.1 (2026-10-11) and still apply:

Bare `codex` may be on PATH in both PowerShell and Git Bash (with the Codex
desktop app installed, both resolved first to
`%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe`, codex-cli 0.162.1),
but which file wins depends on PATH order and on app updates, so review calls do
not rely on it. **The review route on Windows: PowerShell with the resolver**,
below. Git Bash is described after it for reference only.

- **PowerShell (the review route):** call the CLI by the full path the skill's
  resolver returns, against the real `~/.codex`. PowerShell's env is clean (no
  poisoned `CODEX_API_KEY`). Run the resolver fresh before each review: Codex
  installs in two self-updating places, the hash folder moves when the app
  updates ([gotcha](https://github.com/cmm219/mcstacks-codex-claude-skills/blob/main/claude-code-codex-starter-kit/gotchas/codex-desktop-binary-hash-dir-moves-on-update.md)), and a
  stale copy sits directly in `%LOCALAPPDATA%\OpenAI\Codex\bin\`. The resolver
  considers `%LOCALAPPDATA%\OpenAI\Codex\bin\<hash>\codex.exe` and
  `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe`, picks the highest
  `--version` (not the newest file time; alpha < beta < rc < release), skips
  candidates it cannot run or parse, stops on an ambiguous tie, throws when
  nothing is found, and never falls back to the standalone CLI. Check its
  ordering with `resolve-codex.ps1 -SelfTest`.

  ```powershell
  $cx = & "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1"
  $env:CODEX_API_KEY=$null; $null | & $cx exec "<prompt>" -s read-only --skip-git-repo-check -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"'
  ```

  If the resolver throws, stop and report its message. If the launch fails with
  "is not recognized" (the app updated between resolve and launch), re-run the
  resolver once and retry; any other failure, stop and report the path and stderr.

  Keep `--skip-git-repo-check`: without it Codex refuses to start in any folder
  that isn't a trusted git repo ("Not inside a trusted directory").
  The `$null |` is the stdin closure (see Shell portability below — omit it only
  to substitute a real pipe like `Get-Content -Raw <packet> |`; never leave
  stdin open). Do NOT set `CODEX_HOME` — let it default to `~/.codex`.
  An older standalone CLI (0.144.3 at `~/.codex/packages/standalone/current` in
  the tested setup) rejects the astra models with a 400
  ([gotcha](https://github.com/cmm219/mcstacks-codex-claude-skills/blob/main/claude-code-codex-starter-kit/gotchas/codex-astra-needs-npm-codex-0-153.md)); npm codex also
  works when it is recent enough for the model (`gpt-6.2-astra` needs 0.166.0 or later).
- **Git Bash (reference only, NOT for reviews):** in Git Bash, `codex` resolves
  FIRST to `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe` (codex-cli
  0.162.1 on 2026-10-11), ahead of npm's `codex` and of any wrapper shim you add
  to PATH, so such a shim never runs (check with `type -a codex`). Git Bash calls therefore hit a raw binary: no empty
  `CODEX_API_KEY` stripping and no automatic `--skip-git-repo-check`. Run reviews
  from PowerShell. If you must call codex from Git Bash, `unset CODEX_API_KEY`
  first (see the wipe hazard below) and pass `--skip-git-repo-check` outside a repo.

**Keep unrelated MCP servers off in reviews.** `-s read-only` is a filesystem
sandbox, not an MCP authorization boundary. If your `~/.codex/config.toml` defines
MCP servers you don't want a reviewer to start, turn each one off per call with
`-c 'mcp_servers.<name>.enabled=false'` (the wrapper's `-DisableMcpServer` does this: one name, or several as one
comma-separated string such as `-DisableMcpServer paper,figma`). Name only servers your config already defines: an override for an
undefined server may fail config loading.

**`codex` shorthand in later examples:** the command templates further down write
`codex` as shorthand. For review calls, substitute the resolver's path (`& $cx`)
rather than relying on whichever `codex` wins on PATH; the resolver checks and
logs the version every run.

**Auth = ChatGPT account login (no API billing). Reviews run on the `fast`
tier by default.** Auth lives in `~/.codex/auth.json`, created by `codex login`
(browser). Verify with `codex login status` — "Logged in using ChatGPT" is the
good state. This bills the user's ChatGPT subscription, not metered API tokens.
`service_tier="fast"` is priority processing and uses roughly 2x plan usage;
this skill pays that cost for speed by default (smoke-tested on astra
medium, codex-cli 0.167.0-alpha.3.2: accepted, no 400). Never use `"flex"`
(rejected on ChatGPT auth).

**HAZARD — empty `CODEX_API_KEY` wipes auth (verified 2026-06-24).** In the tested
setup, the Git Bash / Claude Code Bash-tool environment set `CODEX_API_KEY` to an
empty string. An
empty key shadows file/account auth → codex sends an empty bearer → `401
Unauthorized: Missing bearer` → on retries codex **deletes `~/.codex/auth.json`**,
logging the user out. Symptoms: `refresh_token_invalidated` / `token_revoked` /
"Not logged in" after it had been working. Avoid by (a) running these calls from
PowerShell (clean env), or (b) `unset CODEX_API_KEY` before any raw `.exe`
call. Recovery: `codex login`.

**service_tier (RESOLVED on 0.142.0):** the old `service_tier = "default"`
config-load error ("unknown variant default, expected fast or flex") is **fixed**
on codex-cli 0.142.0 — the real `~/.codex` loads fine. Rules: always call against
the real `~/.codex`; **never** call through a copied `CODEX_HOME` with its own `auth.json` (a stale
copy caused an auth lockout); review calls pass
`service_tier="fast"` explicitly. If a future version regresses on `service_tier`, fix the real
`~/.codex/config.toml` (strip/correct the line, with user approval) or stop and
ask the user to repair/login — do NOT spin up an alternate `CODEX_HOME` or copied
`auth.json`.

**Shell portability:** the examples below are bash/POSIX (`< /dev/null`,
`$(cat ...)`, single-quoted `-c` args). On Windows PowerShell use the equivalents:
for stdin, pipe `$null | codex exec ...` (do NOT use `-i $null` — `-i` is not a
PowerShell redirect and would be passed as an argument). **Never omit the stdin
closure when running from an agent/background shell**: in a non-TTY context
`codex exec` sees stdin as piped-but-open and blocks forever waiting for EOF —
this presents as a silent hang of 10+ minutes on a trivial prompt (verified
2026-06-09). Always `$null | codex exec ...` (PowerShell) or `< /dev/null`
(bash) unless you are intentionally piping a packet; replace
`$(cat f)` with `(Get-Content -Raw f)`; and pass `-c` args in single quotes,
which are literal in PowerShell, e.g. `-c 'model_reasoning_effort="medium"'`
(do not add backslash escapes). Pick the form matching the shell you are
actually running in.

**Scope: global, any context.** This skill is not tied to one project. Use it
whenever Claude is the driver and you want a Codex second opinion — inside a git
repo, in a loose folder of files, or with no repo at all (a pasted design doc,
PRD, plan, or plain question). `-C` is optional: point it at whatever directory
gives Codex the right file context, or omit it for a self-contained prompt that
needs no local files. When the cwd is not a git repo (or is untrusted), add
`--skip-git-repo-check` or Codex may refuse to start. (Invocation form: the
PowerShell/Git Bash commands above; `-s read-only` and the stdin closure always
apply.)

## Reasoning-Effort Selection

**Which model reviews: two lanes, picked by how hard the round is.** This is the
recommended default; edit the table to match your plan and quota. Adopting it is
the owner's standing opt-in to Sol; no per-session ask is needed. Both lanes run
on the `fast` service tier: Astra is `-m gpt-6.2-astra`, Sol is `-m gpt-6.2-sol`.

**Take the FIRST row that matches.** This table is the only routing rule; every
other mention of a lane in this file points back to it. `-Route` records why.

| # | The round | Model, effort | Wrapper flags |
| --- | --- | --- | --- |
| 1 | The owner named a model or an effort for this gate or round | What they named. If they named only an effort, the model comes from the first matching row below. If they named only a model, the effort is medium on Astra and high on Sol. | `-Route owner-ask`, plus `-Lane astra -AstraEffort medium\|high` or `-Lane sol -SolEffort high\|medium` |
| 2 | The closing round of a HIGH diff gate (rule below) | Astra medium | `-Lane astra -Route high-closing` |
| 3 | Round 1 (the full packet) of a plan gate or diff gate on MEDIUM or HIGH work | Astra medium | `-Lane astra -Route round1` |
| 4 | A verify-only round (past the round budget) | Sol medium | `-Lane sol -SolEffort medium -Route verify-only` |
| 5 | Any other round 2+ (a delta round) | Sol high | `-Lane sol -Route delta` |
| 6 | A docs or prose review, or an accuracy pass | Sol high (LOW docs: Sol medium) | `-Lane sol -Route docs` (LOW docs add `-SolEffort medium`) |
| 7 | A LOW-risk review of anything else (for example a tiny diff with no money, migration, authorization or concurrency code) | Sol high | `-Lane sol -Route low-risk` |
| 8 | Anything else, or unsure | Astra medium | `-Lane astra -Route round1` |

**A HIGH diff gate closes only on an Astra round.** No Sol round closes it,
routed or fallback. `review-log.ps1` enforces this: on `-Risk HIGH -GateKind diff`
(or HIGH with no `-GateKind`) a clean Sol round is logged valid but `closed=False`,
"held open". Plan gates, MEDIUM gates and LOW gates may close on a Sol round.
- When a Sol round leaves no BLOCKING open on a HIGH diff gate, send one closing
  round (row 2) on the exact SHA: delta + inventory.
- The gate closes when a closing round returns a valid Astra result
  (`model=gpt-6.2-astra ... fallback=no`) with no BLOCKING open, through the
  closure contract like any other gate.
- If the closing round fell back to Sol, its result is still useful: a BLOCKING
  finding goes back into the loop (fix, delta rounds, a new closing round). If it
  is clean, the gate stays open and the closing round is sent again on Astra with
  a new label. Stalls come and go, so wait a few minutes between tries.
- After three closing rounds in a row with no valid Astra result, stop and tell
  the owner the gate is held open. Report each of the three rounds exactly as it
  ended, by its own evidence line (`REVIEWED-BY ... fallback=yes ...` or
  `UNVERIFIED ... why=...`); do not sum them up as "Astra is not answering". Say
  "Sol high found no blocker on this revision" only if a valid `REVIEWED-BY
  model=gpt-6.2-sol effort=high` round with no BLOCKING open exists for this exact
  revision, and cite it; otherwise say no model has cleared it. Accepting a Sol
  verdict on a HIGH diff gate is the owner's decision, never Claude's.

**Fallback (rows 2, 3, 8, and row 1 on Astra): a stalled or rate-limited Astra
call reruns once on Sol high**, same packet (see "Stall limit and fallback" under
Execution & Check-In). A valid fallback result is a valid round (it can carry
findings and it can close any gate except a HIGH diff gate). The Sol lane has no
second model.

**Always say who reviewed.** Every verdict reported to the owner and every
evidence line carries the model, the effort, the route and the fallback reason.
That is the wrapper's `REVIEWED-BY` line: copy it whole, never retype it from
memory. `review-log.ps1` records a round as valid only with that line, and only
when the line's `label=`, `round=`, `rev=`, `packet=` and `out=` match the round,
the revision, the answer file and the packet being logged.

Model, effort and tier are passed explicitly on every call, so nothing depends on
`~/.codex/config.toml`. The `model:` and `reasoning effort:` lines of the CLI's
stderr header must match what was passed (the header does not print the service
tier); a mismatch is UNVERIFIED. The wrapper checks this.

**Without the wrapper (bash, a machine whose skill copy has no wrapper yet):** a
raw `codex exec` run from the templates in Preferred Review Commands is a
transport or debugging run. It cannot close a gate. There is no hand-written
evidence line: only the line the wrapper prints counts, and `review-log.ps1`
logs a round without it as unverified. If a raw run is all that is possible,
report its result as "unverified: run outside the wrapper", name the model and
effort from its stderr header, and re-run the round through the wrapper before
the gate can close.
**Binary:** astra needs a current CLI. Use the desktop-app binary (Invocation
above) or npm codex, either at 0.166.0 or later for the `gpt-6.2-*` models
(the standalone 0.144.3 returned a 400 for them).
With npm's `codex.cmd`, always pipe the packet on stdin: the shim splits an exec
prompt at inner double quotes ([gotcha](https://github.com/cmm219/mcstacks-codex-claude-skills/blob/main/claude-code-codex-starter-kit/gotchas/codex-cmd-splits-prompt-at-inner-double-quotes.md)).

**Put all context in the packet.** On the Windows machine this was tested on,
the tested CLI versions could not spawn the read-only sandbox's shell
(`CreateProcessAsUserW failed: -1073283067`), so file reads fail and Codex marks
repo claims "unverified". Observed 2026-10-11 on the standalone 0.144.3 and the
0.162 desktop CLI; check whether your version still does this ([gotcha](https://github.com/cmm219/mcstacks-codex-claude-skills/blob/main/claude-code-codex-starter-kit/gotchas/codex-astra-needs-npm-codex-0-153.md)).
Copy the code or text it needs into the packet instead of pointing it at files.

**Latency (measured 2026-11-12 over 60 astra-high runs):** a single call took
5 s to 5 min, median ~30 s; time tracks packet size (a 152 KB packet took 304 s,
under 15 KB took 5-20 s). A 15-40 min gate was mostly 4-6 rounds plus fix work
between rounds, not Codex time. Levers, in order: fewer rounds (batch every
finding per round), first-round packets well under ~60 KB (chunk per A1/A3),
delta-only re-reviews, background runs. Measured again 2026-11-26 (254 runs,
2026-11-12 to 11-26): a normal call took 5-112 s, median about 20 s; anything far past that is
a stall, handled by the wrapper's time limit.

### Rounds and cheaper tiers

- **Round 1 gets the full packet; round 2+ gets only the delta** (changed hunks +
  the findings-to-verify list). Which model each round goes to is the routing
  table above, nothing here. A delta round is a checklist of fixes to verify,
  which is why the table gives most of them to the lighter reviewer.
- **Nothing below Sol.** `gpt-5.6-terra` is for non-review chores only.
  `gpt-5.4` and `gpt-5.4-mini` return a 400 on ChatGPT-account auth (verified
  2026-10-11 on both CLIs).

The re-review prompt must still demand the one-line verdict
(`APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED`), list each prior
finding ID with `FIXED / NOT FIXED / DISPUTED` plus its evidence, and keep the
BLOCKING / NON-BLOCKING tags, so a low-effort pass has a mechanical checklist
instead of an open-ended review task. Past the round budget the round is
verify-only (see Default Approval Loop).

## Model Selection (cheaper models for lighter work)

Review calls pass the row's model and effort and `-c 'service_tier="fast"'`
explicitly, which keeps them on the routed lane whatever your
`~/.codex/config.toml` default is. Available models on ChatGPT-account auth (astra, sol verified 2026-11-26 on codex-cli 0.167.0-alpha.3.2; the rest 2026-10-11):

| Model | Cost | Use for |
| --- | --- | --- |
| `gpt-6.2-astra` | Highest | **Astra lane (hard rounds)**, at `medium` on the `fast` tier (`high` only when the owner asks): routing table rows 2, 3 and 8. Needs codex 0.166.0 or later. |
| `gpt-6.2-sol` | Lower | **Sol lane (easy rounds) and the stall fallback**, on the `fast` tier at the effort the routing table gives (rows 4-7; the fallback is always `high`). Exact CLI id; bare `sol` is rejected. Smoke 2026-11-26: high and medium both accepted, 4-7 s, header shows `model: gpt-6.2-sol`. One comparison on a 61 KB plan packet (one run each, findings not checked against the code): Astra medium 9 blocking in 39 s, Sol high 9 in 85 s, Sol medium 7 in 60 s. |
| `gpt-5.6-terra` | High | Older default model. Not a review lane. The model for non-review chores and transport smoke tests, at `low`. Works on both CLIs. |
| `gpt-5.4`, `gpt-5.4-mini` | n/a | **Unavailable:** 400 "not supported when using Codex with a ChatGPT account" on 0.144.3 and 0.162. Do not use. |
| `gpt-5.3-codex-spark` | research preview, ChatGPT Pro only | Near-instant iteration; not usable once subscription quota is exhausted. |

Decision rule: **the routing table in Reasoning-Effort Selection** (hard rounds
on `gpt-6.2-astra`, easy rounds on `gpt-6.2-sol`, both on the fast tier).
Non-review chores (summarizing a log, transport smoke tests) use terra at low.

Example non-review call (PowerShell, real `~/.codex`, clean env):

```powershell
$cx = & "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1"
$env:CODEX_API_KEY=$null; $null | & $cx exec "<non-review task — e.g. summarize this log>" -m gpt-5.6-terra -s read-only --skip-git-repo-check -c 'model_reasoning_effort="low"'
```

Never silently change the reviewer. The routing table and the stall fallback are
the standing rule once you adopt this skill, so using Sol where they say so needs no
ask, but it is always reported: the verdict and the evidence line name the model
and effort that reviewed, the route, and the fallback reason. Any other change (a
model outside the two lanes, Sol on a round the table gives to Astra without a
stall or a rate limit) needs the owner's say first.

## Keeping Reviews Fast

These habits matter more than raw effort for wall-clock time:

- **Re-reviews send only the delta.** After fixing findings, send the changed
  hunks plus the specific finding in dispute — NOT the entire diff again.
  Assemble the delta per the A2 contract (Packet Content Contracts below):
  `reviewed_sha..head_sha` anchors, mechanical hunk set, whole-change inventory.
  Re-sending a full 1,000-line packet each round multiplies Codex's
  parse+reason time for no benefit. The routing table sends most delta rounds
  to Sol, which also keeps load off Astra when several Codex jobs run at once.
  **Never drop below Sol** for any review work.
- **Batch corrections per round.** Collect ALL findings from a pass, verify
  them, fix the valid ones together, run the relevant tests once, and send ONE
  correction packet (changed hunks + each finding ID marked
  `FIXED / NOT FIXED / DISPUTED`). Never one round-trip per finding.
- **Don't re-review unchanged approved work.** Once a gate closes (closure
  contract below) on a diff, do not send the same unchanged diff back under a
  different label (pre-commit vs pre-PR vs pre-merge). Any change after a gate
  closes follows "Edits after a clean gate" in the Default Approval Loop: every
  edit refreshes the checks it affects and required exact-SHA evidence; edits
  that change behaviour, a contract or a decision-changing fact reopen review.
- **Don't block on Codex.** For anything that will take more than a minute, run
  the `codex exec` call in the background and do other verification meanwhile.
- **Match ceremony to risk.** See "Which work gets a gate" in the Default Approval Loop: no Codex for
  handoffs, session notes, LOW docs, running already-approved ops steps, production reads, live tests and
  settings-value-only changes. Keep the
  full multi-round Markdown-packet loop for high-risk flows (publish, billing, auth, money/data boundaries).
- **Fix the environment once.** If type-checks or tests need deps the working
  tree lacks (e.g. a worktree with no `node_modules`), set that up once rather
  than fumbling it per call.

### Token discipline (text-only reviews)

Unconstrained, Codex reviews agentically — it browses docs, runs CLI help, and
evaluates any global `~/.codex/AGENTS.md` instructions on every
exec — which multiplied a routine ~800-token plan packet into a 24.7k-token run
(2026-07-16; the same gate's text-only round cost 6.3k on the same model).
Constrain behavior, not the model:

- **Every review prompt MUST open with:** "Text-only review: review only the
  packet content provided. Do NOT browse the web or docs, run commands, or read
  files unless the packet is insufficient to review — in that case, state what
  is missing instead of fetching it."
- **Exception** (rarely usable on Windows with astra, whose sandbox usually
  cannot read files; pack the files into the packet instead): when the review legitimately needs Codex to read repo files
  (reviewing code in place rather than a self-contained packet), omit the
  no-file-reads clause but keep the no-web / no-commands clauses.
- **Report token spend after every run.** `codex exec` emits the figure as the
  final two stderr lines (`tokens used` / `<N>`, verified on codex-cli 0.144.3 and desktop CLI 0.162).
  Redirect stderr to `stderr.log` and read its tail. If the figure is absent,
  report "token count unavailable — check stderr.log" and treat it as a
  verification gap — never silently omit it. The user tracks subscription quota.
- **Expected floor:** even a trivial text-only review costs ~6-15k total tokens
  (fixed system-prompt + `~/.codex/AGENTS.md` overhead plus reasoning variance;
  measured 2026-07-16: 6.3k / 9.3k / 15.1k on tiny packets at terra medium; astra high on 6 KB / 18 KB article packets, 2026-10-11: 8.3k / 17.5k). Treat
  >20k on a small packet as the signal that the reviewer went agentic — check
  the output for doc-browsing/command lines, not the model tier.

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

**On Windows, send packets with `scripts/codex-review-run.ps1`** (see "Stall
limit and fallback"): it builds the command below, picks the lane's model, and
adds the time limit and the Sol fallback. The raw templates in this section show
the flags it passes and are the route where the wrapper is not available (bash,
debugging; see "Without the wrapper" in Reasoning-Effort Selection: a raw run
cannot close a gate). They are written with Astra medium; the wrapper swaps in
the model and effort the routing table gives the round.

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
packet in that block.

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

Transport quick reference:

| Situation | Do | Don't |
| --- | --- | --- |
| PowerShell packet | `Get-Content -Raw .\prompt.md \| codex exec "Review the Markdown packet in the <stdin> block..." ...` | Add `< NUL`, use `-i $null`, or pass the packet path as an image/file argument. |
| Bash/POSIX packet | `cat ./prompt.md \| codex exec "Review the Markdown packet in the <stdin> block..." ...` | Add `< /dev/null` to the same command. |
| No pipe available | Embed with `$(cat ./prompt.md)` and use `< /dev/null`. | Use this fallback for large packets when stdin piping works. |

Tiny current uncommitted changes (fast path; the literal command is bash/POSIX
— see the portability note above for PowerShell):

```bash
git -C "<repo>" diff | codex exec "Text-only review: review only the diff provided in the <stdin> block; do NOT browse the web or docs, run commands, or read files — if it is insufficient, state what is missing instead of fetching it. You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Review the diff in the <stdin> block for bugs, runtime risks, security issues, and UX problems. Return findings ordered by severity with file/line references, tagging each finding BLOCKING or NON-BLOCKING with a one-line closes-when, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"'
```

Tiny focused diff (single file):

```bash
git -C "<repo>" diff -- path/to/file.ts | codex exec "Text-only review: review only the diff in the <stdin> block; do NOT browse the web or docs, run commands, or read files. Do NOT edit or run mutating commands. Return only actionable findings with file/line references, tagging each finding BLOCKING or NON-BLOCKING with a one-line closes-when, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"'
```

Packet review (preferred for approval gates and anything non-trivial):

```bash
cat "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/prompt.md" | codex exec "Text-only review: review only the Markdown packet in the <stdin> block; do NOT browse the web or docs, run commands, or read files — if the packet is insufficient, state what is missing instead of fetching it. You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Review the Markdown packet in the <stdin> block. Return findings ordered by severity with file/line references, tagging each finding BLOCKING or NON-BLOCKING with a one-line closes-when, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"' > "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stdout.log" 2> "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stderr.log"
```

Fallback (no pipe available): embed the packet with `$(cat ...)` in the prompt,
keeping `< /dev/null` to stay non-interactive. Use this only when stdin piping is
not an option, since `$(cat ...)` is subject to command-line length limits (see
Transport):

```bash
codex exec "Text-only review: review only the content below; do NOT browse the web or docs, run commands, or read files. Do NOT edit or run mutating commands. Return findings by severity, tagging each finding BLOCKING or NON-BLOCKING with a one-line closes-when, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED.

$(cat /tmp/packet.md)" -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6.2-astra -c 'model_reasoning_effort="medium"' -c 'service_tier="fast"' < /dev/null > /tmp/stdout.log 2> /tmp/stderr.log
```

Always require the final one-line verdict so the approval loop has a clear signal
to gate on.

## Transport Rules

1. **Small prompt**: inline string is fine for short focused questions.
2. **Medium/large prompt, design doc, PRD, broad diff, approval gate, or review
   loop**: create a Markdown review packet first, then **pipe it via stdin** —
   the packet arrives as a `<stdin>` block with no command-line length limit. Use
   the packet-review command in Preferred Review Commands above (PowerShell:
   `Get-Content -Raw <packet> | & "<codex.exe>" exec "..."`). Do NOT add
   `< /dev/null` when piping — it discards the pipe. Only if you cannot pipe,
   embed with `$(cat ...)` / `(Get-Content -Raw ...)` and keep `< /dev/null`; that
   inlines the file onto the command line, so keep it bounded (~30 KB) and always
   capture stderr to a file.
3. **Very large/unbounded**: chunk intentionally per the Packet Content
   Contracts below (A1 hunk-safe splitting, A3 pre-count). Review chunks, dedupe findings,
   then run a final synthesis approval pass. Do not force unlimited context into
   one request. Once a chunk is cleared, freeze it — reopen it only when a later
   change affects its contracts or a correctness/security/tenancy/money/test-adequacy
   issue requires it; optional polish becomes follow-up work, not a reopened chunk.
4. **Timeout recovery**: the wrapper (`scripts/codex-review-run.ps1`) applies the
   stall limit and the Sol fallback itself. If its result is still UNVERIFIED,
   retry once with a smaller packet; treat a timeout as a transport failure, not
   a substantive rejection.

## Execution & Check-In (how to wait without hanging)

`codex exec` is slow and variable — a medium/fast review of a real packet
commonly takes 10 s-3 minutes, sometimes longer, with NO incremental output until it
finishes. A foreground call therefore looks like a hang and blocks Claude from
doing anything else. Do not sit on a blocking call hoping it returns soon.

**Default: run Codex in the background and let the completion notification wake
you.** Capture stdout/stderr to files in the packet so the run is auditable:

- Launch with `run_in_background: true`. The wrapper can use two time limits
  back to back, so a blocking call with a tool timeout would cut it off
  mid-flight. Default worst case: Astra medium, 75 s plus the Sol fallback's
  150-600 s (about 4 to 11 minutes); Astra high (owner-asked), up to 600 s plus
  the fallback's 600 s (20 minutes). `-StallSeconds` changes the first attempt
  only. Never use the default 2-minute timeout for a review.
- After launching in the background, do NOT poll in a tight loop and do NOT sleep
  proactively. You are notified when it completes. Spend the wait on useful
  parallel work (drafting fixes, prepping the next packet, reading related code).
- When the completion notification arrives, read the captured `stdout.log` for
  the verdict and `stderr.log` (tail) for transport/auth/plugin errors.

### Stall limit and fallback (2.3.0)

**A slow call prints nothing.** No rate-limit line, no retry line: it sits silent,
then sometimes answers normally many minutes later. Measured 2026-11-26 with about
five Codex jobs running at once: four Astra rounds took 143-588 s where the rounds
either side took 10-50 s, then returned normal verdicts and token counts. 1,211
saved stderr logs hold zero rate-limit or retry lines. Throttling under heavy use
is the working guess, not a measured cause. Either way the clock is the only
reliable signal.

**Run every packet review through the wrapper** (PowerShell 7 only: it refuses to start on Windows PowerShell 5, which garbles UTF-8 packets; run it in the background):

```powershell
pwsh "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\codex-review-run.ps1" -Lane astra -Route round1 -Prompt "<text-only review prompt>" -Packet "<packet folder>\prompt-r1.md" -OutDir "<packet folder>" -Label response-r1 -Round 1 -Revision <sha or content hash>
```

Take `-Lane`, the effort flag and `-Route` from the routing table in
Reasoning-Effort Selection. `-Round` and `-Revision` are the same values
`review-log.ps1` gets for that round. The wrapper resolves the binary, clears
`CODEX_API_KEY`, sends the packet on stdin and closes it, passes the model, the
effort, `service_tier="fast"`, `-s read-only`, `--skip-git-repo-check`, the clean
reviewer flags and any `-DisableMcpServer` overrides, then:

- **Time limit.** One clock, started before the launch, covers launching, sending
  the packet and waiting for the answer. An answer first seen after the limit
  does not count.

  | Attempt | Limit |
  | --- | --- |
  | Astra medium (the normal Astra lane) | **75 s flat** |
  | Sol (routed, or the fallback), and Astra high | `max(150, 120 + 1.5 x packet KB)` s, capped at 600: 150 s up to 20 KB, 210 s at 60 KB, 270 s at 100 KB |

  Why 75 s and not 60 s. This rests on an
  estimate, not on the wrapper's own clock: 224 Astra medium/fast rounds from
  2026-11-14 to 11-26 were timed from their stderr log files (creation time to
  last write), which can differ from the wrapper's clock by a few seconds. By
  that estimate 218 were healthy and took at most about 68 s, and 6 were stalls
  of 143-588 s; a flat 60 s would have cut off about 3 healthy rounds and 75 s
  none, but the margin at 75 s is only about 7 s, inside the timing uncertainty.
  So 75 s is a judgment call: a healthy round cut off at 75 s costs one Sol high
  rerun, which is reported, while a longer limit costs minutes on every stall.
  Sol high is slower (85 s on a 60 KB packet, by the wrapper's clock), so it
  keeps the longer limit; otherwise the fallback would be cut off itself. Once
  enough rounds have run through the wrapper, re-check the number against the
  `seconds=` values in real evidence lines.
- `-StallSeconds` replaces the limit of the first attempt only; the Sol fallback
  always gets the size-based limit.
- **Astra lane:** at the limit, or on a rate-limit / usage-limit error printed by
  the CLI, it ends the process it started, keeps that attempt as
  `<label>.attempt1-gpt-6.2-astra.*`, and reruns the same packet once on
  `gpt-6.2-sol` high. If it cannot confirm its own process is gone, it does not
  start the fallback.
- **Sol lane:** no second model. A stall is UNVERIFIED.
- **It only says `REVIEWED-BY` when all of this holds:** exit 0 and both output
  streams finished inside the limit; a non-empty answer whose last line is a
  verdict and which is more than that one line (a bare verdict is not a review:
  re-run with the required per-finding output format spelled out in the prompt);
  and the CLI's own header block naming the model and effort passed. The header
  counts only as part of the CLI's complete, exact layout (banner, `--------`,
  fields, `--------`, `user`, every prompt line, `<stdin>`, every packet line,
  `</stdin>`), so nothing inside a packet can pass for it.
- **Its last output line is the evidence line. Copy it whole into the result you
  report and into `review-log.ps1 -Reviewer`:**
  `REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=round1 fallback=yes reason=stall>75s-on-gpt-6.2-astra seconds=58 tokens=24,112 header=ok label=response-r1 round=1 rev=abc1234 packet=77aa01bc9d3e out=3fa9c0d1e2b4`
  `label=` is the run's label, `round=` and `rev=` are the round and revision it
  was started with, `packet=` and `out=` are the first 12 hex of the SHA-256 of
  the packet bytes that were sent and of the saved answer. `review-log.ps1`
  checks all five, so a line that passes states a fact: this model reviewed
  exactly this packet, as this round of this revision, and gave exactly this
  answer. The packet file is read once, so saving it mid-review cannot change
  what the line names.
- Exit 0 = `REVIEWED-BY`. Exit 2 = `UNVERIFIED ... why=<stall | kill-unconfirmed |
  internal-error | rate-limit | exit-N | empty-output | stdin-fault |
  header-mismatch | no-verdict | bare-verdict>`: never a pass. Wait a few minutes and re-run
  once with a new label; if it is still UNVERIFIED, shrink the packet (A1/A3) and
  re-run; then report it. Exit 1 = a usage error, nothing ran.
- **A label is used once.** The wrapper holds `<label>.lock` for its whole run and
  refuses a label whose files exist, so a retry or a second chat cannot overwrite
  evidence: use `response-r2`, then `response-r2b`. A `.lock` left behind with no
  run active is from a crashed run: delete it.
- `-Smoke` is a transport test with no packet. It prints `SMOKE-OK`, never
  `REVIEWED-BY`, and is not review evidence.
- `codex-review-run.ps1 -SelfTest` runs 50 checks against a fake Codex (stall,
  fallback, an answer or its output seen after the limit, a failure after launch,
  a child that never reads stdin, look-alike headers and limit errors echoed from
  the packet, no verdict, a bare verdict, non-ASCII text, a one-line packet, a packet saved
  mid-review, label reuse, a second
  run arriving during the fallback, refusal on PowerShell 5).

**Not yet seen in real output: a rate-limit error.** The wording the wrapper
looks for (`rate limit`, `usage limit`, `too many requests`, `429`, `quota`, on a
CLI error line outside the echoed packet) is a guess. A limit error it misses
ends as `UNVERIFIED ... why=exit-N`, never as a pass. If the stderr tail of such
a run shows a limit error, rerun the same packet by hand on Sol high, keeping the
round's own route and naming the cause:
`-Lane sol -SolEffort high -Route <the round's route> -ManualFallbackReason rate-limit-on-gpt-6.2-astra`.
The evidence line then reads `fallback=yes reason=rate-limit-on-gpt-6.2-astra`.
Add the missed wording to `$LimitWords` in the script.

The wrapper never tries Astra on the standard tier before Sol: that is a second
wait of up to the full limit on the model that just stalled. Never end a `codex`
process the wrapper did not start (other chats and the Codex app own theirs).

## Review Packet Convention

For medium, large, high-risk, or multi-round reviews, use Markdown-backed
packets by default. LOW/MEDIUM gates keep only `prompt*.md`, the responses and
the `review-log.ps1` line; HIGH gates keep the full folder below, with STATUS.md
rows written by `review-log.ps1 -StatusFile`, not by hand. Mirror the Codex-side convention but under a
`codex-packets/` folder:

```text
<packet-root>/codex-packets/YYYY-MM-DD-<kebab-slug>/
  prompt.md       # task, approval criteria, exact questions, design/diff content
  manifest.md     # files reviewed + why, capture time, omissions list (A1); git fields WHEN AVAILABLE
  STATUS.md       # canonical current snapshot (verdict, gate, open findings)
  REVIEW.md       # append-mostly timeline + findings ledger (F-001, F-002...)
  context/        # copied snippets, diffs, logs
  responses/      # numbered Codex responses (01-plan-review.md ...)
  stderr.log      # transport/auth/plugin warnings from the latest Codex call
```

`<packet-root>` is `artifacts/` inside a repo, or any scratch dir (e.g. a temp
folder, or `~/Documents/.../outputs/`) when there is no repo. In `manifest.md`,
include branch / base SHA / HEAD **only when reviewing a git repo** — for
loose-folder, no-repo, or pasted-doc reviews, record the source path(s) and a
content hash or timestamp instead.

Keep packets free of secrets, `.env` contents, credentials, tokens, private
personal data, and live-money artifacts unless the user explicitly allows it.
Prefer a gitignored/generated location; packets are decision aids, not source.

For completed implementation gates, `prompt.md` should include or link to:

- the current plan or approval question;
- the final diff or scoped file snippets;
- verification commands and results;
- known caveats or rejected prior findings with evidence;
- the exact final verdict line Codex must return.

## Packet Content Contracts (MUST rules)

Three deterministic contracts govern what goes into every packet. They exist to
cut token spend WITHOUT hiding review-relevant content. All three are mechanical
— no LLM call is ever part of packet assembly.

### A1 — Bounded packets, hunk-safe truncation

- **Never truncate inside a changed hunk.** Hand-written source hunks are never
  truncated — only sharded (split into multiple packets at file or
  complete-hunk boundaries).
- Size discipline applies in this order:
  1. Split packets at file / complete-hunk boundaries.
  2. Type-specific content policies:
     - **Lockfiles, generated bundles, snapshots** → summarize to a stat line
       by default: `file, +N/−M, nature of change` (e.g. "dependency bump",
       "regenerated"). Full content available on request.
     - **Logs and command output** → head+tail with an explicit inline marker:
       `…[truncated — N chars]…`. Never silently cut.
- **Omissions manifest:** every omission is listed in `manifest.md` as
  `(file, range/type, original size, reason)`. The reviewer must be able to see
  what was cut and ask for it.
- **Expansion is REQUIRED (not optional)** when the omitted material is
  security-sensitive, when generated output is itself the review subject, or
  when any finding depends on it. Send the expansion as a follow-up shard.
- **Completion rule:** a gate counts as "reviewed" only when ALL required
  shards AND all required expansions have been reviewed — not when the first
  packet passes.

### A2 — Deterministic delta packets (round 2+)

- The delta packet header carries two immutable anchors: `reviewed_sha` (the
  state Codex last cleared) and `head_sha` (current). In no-repo contexts,
  substitute content hashes of the reviewed artifacts.
- The hunk set is mechanically `git diff reviewed_sha..head_sha -M` — renames,
  deletions, and mode/binary changes included, default context preserved. Not a
  hand-curated selection.
- The packet ends with a whole-change inventory:
  `git diff --stat reviewed_sha..head_sha` AND full-branch `--stat` vs base, so
  files cannot silently vanish between rounds.
- Each prior finding is listed as `ID + disposition + the specific hunk
  implementing the fix`. **An asserted FIXED with no supporting hunk is
  invalid** — treat it as NOT FIXED until the hunk is cited.
- When a fix's correctness depends on unchanged code, include a small,
  clearly-labeled stable-context section (marked "context only — unchanged").

### A3 — Pre-count before sending (conservative, deterministic)

- Before every send, compute an upper-bound token estimate on the FINAL
  assembled packet (after all truncation/splitting): `chars / 3` for prose+code
  mix, `chars / 2` when mostly minified/dense/non-ASCII text, then add a 25%
  safety margin.
- If the bound exceeds the reviewer threshold, split at file/hunk boundaries
  (duplicating only the small shared header) — never mid-hunk, and never
  discover the overflow mid-review. No sampling estimators (they can
  undercount); the conservative bound is cheap and fails safe toward splitting.

### Worked packet skeleton (delta round)

```markdown
# Round N delta — <gate-slug>
reviewed_sha: <sha Codex last cleared>
head_sha: <current sha>

## Findings dispositions
- F-001 BLOCKING <title> — FIXED — closes when: <line> — hunk: `src/foo.ts` @@ -120,7 +120,9 @@ (below) — evidence: <test output>
- F-002 BLOCKING <title> — DISPUTED — evidence the risk doesn't apply: <cited code/test>
- F-003 NON-BLOCKING <title> — fixed in place / listed as follow-up (no re-review)

## Changed hunks (git diff reviewed_sha..head_sha -M)
<hunks — complete, never truncated>

## Stable context (unchanged — context only)
<only if a fix's correctness depends on it>

## Omissions
- bun.lock — whole file — 180 KB — lockfile, dep bump only (+2/−2 packages); full on request

## Inventory
git diff --stat reviewed_sha..head_sha: <output>
git diff --stat <base>..head_sha: <output>
```

## Default Approval Loop (v2.0.0)

Why it looks like this: an audit of two weeks of real use (84 gates, 477 rounds) found that late rounds
still caught real bugs, so the loop stays. The waste was rounds spent on minor items, prose gates, fixes
that didn't close, and gates reopened after approval. The resulting rules: keep looping on real issues,
**never ask the owner mid-loop**, save tokens, no hard round cap.

### Finding contract (every gated prompt)
Codex tags every finding `BLOCKING` or `NON-BLOCKING`, adds a one-line `closes when: ...`, and ends with one
verdict line: `APPROVED`, `APPROVED WITH CHANGES` or `CHANGES REQUIRED`.
- **BLOCKING = real impact, whatever the artifact (code, plan or doc):**
  - a correctness bug;
  - a data, money, safety or security risk;
  - changed behaviour with no test;
  - missing evidence that a required check ran;
  - a factual error that would change a decision or an action.
- **NON-BLOCKING:** wording, style, more tests for unchanged paths, optional hardening.
- **Claude owns the call.** Claude may downgrade a tag only with cited evidence that the risk doesn't apply or is
  already resolved. Without that evidence it stays BLOCKING. An unresolved dispute stays open.
- **Weak "closes when" lines** may be tightened by either side with a concrete risk reason.

### Closure contract (the ONLY way a gate closes; replaces every older exit rule)
A gate closes when ALL of these hold:
1. The run is valid and complete. Codex exited 0, the output is non-empty, the stderr `model:` / `reasoning effort:`
   header matches the lane that ran (the wrapper's `REVIEWED-BY ... header=ok` line), it covered the packet's
   required scope (all required shards and expansions, A1), and every finding carries a tag.
2. The verdict and the per-finding dispositions agree with each other.
3. Required evidence is present.
4. No BLOCKING item is open.

Otherwise the result is **UNVERIFIED** (a failed run, missing verdict or tags, contradictory output, or incomplete
coverage), which means re-run, never pass. `APPROVED WITH CHANGES` whose remaining items are all NON-BLOCKING =
closed. A rejected BLOCKING finding closes only with evidence that the risk doesn't apply or is resolved.
The exit check runs on **every** round, not only from round 3.

**NON-BLOCKING items never cost a round.** Claude fixes the cheap ones in place, or lists them as follow-ups in
the review log/STATUS.

### The loop
While any BLOCKING item is open, Claude fixes it and sends a delta. The loop has **no round cap**, and Claude
**does not ask the owner** mid-loop. It still auto-fixes verified findings (see Handling Results). It stops early
only for the universal stops:
- a real product, money or scope DECISION (not a mechanical fix);
- an explicit user interruption;
- a standing disagreement where Claude has evidence a repeated finding is wrong.

**Before every resend, Claude checks each fix against its `closes when` line** and puts the evidence (test output,
grep, cited lines) into the packet. An asserted FIXED with no evidence or hunk is invalid (A2).

**Delta rounds** send the changed hunks plus the affected context: callers, invariants and contracts the fix
touches, plus any earlier check the fix invalidated (re-verify it). Codex may raise ANY new BLOCKING defect,
including one that existed before the fix. New NON-BLOCKING items are recorded and don't extend the gate.

**Round budget, then verify-only rounds (the token saver).**
- Expected rounds per gate: MEDIUM 3, HIGH 4.
- Past the budget the loop continues, but each further round is **verify-only**: the packet holds just the open
  BLOCKING IDs, their fixes with evidence, and the affected context.
- Codex checks only those items, plus any new BLOCKING defect it spots, at roughly 3-8k tokens instead of a 15-25k
  open review.
- The token target never justifies leaving out context a check needs.
- At the budget, also diagnose why the gate isn't converging (oversized packet, piecemeal fixes, unstable design,
  unclear dispositions) and restructure: consolidate, shrink, split or decompose.

**Owner decisions before round 1.** A plan lists its open owner decisions and gets them answered first. A ruling
that arrives after approval goes in as a fixed input. The delta checks the ruling's consequences, and blocker-only
rounds continue if a consequence is unsafe. Codex never changes an owner decision.

**Edits after a clean gate.** Every edit, even a cosmetic one, refreshes the checks it affects and re-captures
exact-SHA evidence wherever the release policy requires it (a cosmetic commit still moves the SHA). An edit that
changes behaviour, a contract or a decision-changing fact reopens review for that scope.

### Which work gets a gate
- **No Codex:**
  - handoffs and session notes (the owner reads them);
  - LOW docs (notes, changelog, briefs, ledgers);
  - running an already-approved ops step or runbook (a deploy of a reviewed SHA, a restart, a scope renewal),
    production reads and live tests. The CHANGE a deploy ships still gets its diff gate, and the deploy follows
    the release-evidence policy;
  - settings-value-only changes (flipping an existing setting's value, no code or schema change);
  - docs-only PRs that are LOW (not a runbook for a destructive or money step, not research a plan relies on).
- **Accuracy pass:** docs that drive a risky action (a destructive or money runbook, research a plan depends on).
  The pass starts with one round, where only decision-changing factual errors block. Blocker-only rounds continue
  while one is open.
- **Plan gate + diff gate:** implementation work (below), at the release-evidence tier for its risk.

### Implementation work: two gates
Default unless the user says review-only, plan-only or one-pass:
1. **Plan gate before editing.** Send a scoped implementation plan + QA plan, with the open owner decisions
   already answered. Estimate size here, before coding: at roughly 1,500 changed lines, 15 files or three
   independent risk surfaces, split into PR-sized slices or predefine coherent review chunks now. Loop per the
   closure contract above.
2. **Implementation.** Claude implements the approved plan; Codex stays read-only.
3. **Diff/QA gate after implementation.** Claude runs the planned verification, then sends the final diff +
   command results. Round 1 is the full diff (a new gate), later rounds are deltas. Loop per the closure contract.

**Small additions inside an approved design** (an addendum that changes no migration, authorization, money or
operational decision the approved plan did not already settle) skip the plan gate and get only the diff gate.

### HIGH first-round evidence checklist (2.1.0)
Round 1 of every HIGH gate carries all of this, so the gate closes in 1-2 rounds instead of 3-4 (in the audit, some
gates spent 5 extra rounds asking for exactly these). **Plan gates** carry items 1-5 as the planned
tests and evidence (what will be run and shown), plus any baseline results already available; **diff gates**
carry the completed evidence for every item. An item that does not apply says "n/a" with the reason.
1. Owner decisions (fixed inputs) and every deviation from the plan, each with its reason.
2. A plan-to-test map: each plan bullet -> test name(s) -> result at the SHA.
3. For each column or row the change reads or writes: every writer and reader (grep), with excerpts.
4. For each changed or relied-on function: its callers, with excerpts.
5. Migration block: upgrade with historical rows of every legacy shape present, downgrade refusal + clean round trip,
   old code against the new schema, pending rows across deploy and rollback in BOTH directions, the predecessor
   constraint text.
6. The run: every command with its file list and counts at the exact SHA; every non-green result with its diagnosis
   (and the pre-existing baseline, when one exists).
7. What was not run (the batch full suite, platform-gated tests) and when it will run.
Tests for this evidence: focused only, using the same rule as the project's shipping plan: the touched test files,
every test file that imports a changed module (transitively), the fixed guards, and the tests of every caller /
writer / reader from items 3-4 (behaviour dependencies an import search misses). A change to shared code (fixtures,
config, database setup, entry points, shims) or anything unclassified widens to the full suite. The full suite
otherwise runs once per release batch at the frozen candidate, never per gate round.

Each round runs on the model the routing table in Reasoning-Effort Selection gives it, and the result always names
the model that reviewed. Never drop below Sol.

For high-risk work (money movement, authorization, schema migrations, concurrency, data imports,
production deploys) the loop is mandatory. Use it as a batch-level gate, not a per-PR ritual.

User interruption overrides the loop: stop at the boundary and report state.

### Review log (one line per round)
After every round, run `scripts/review-log.ps1`, which appends one JSONL line per round to
`<packet-root>/codex-packets/review-log.jsonl`. Each line holds:
- gate, round, risk, revision/sha (or content hash);
- run validity (`valid` / `unverified` + why) and verdict;
- open BLOCKING IDs, NON-BLOCKING IDs and each finding's disposition;
- evidence references, tokens;
- the reviewer (`-Reviewer '<the wrapper's REVIEWED-BY line>'`: model, effort, route, fallback and its reason).
  Pass `-PacketFile <the round's prompt-rN.md>` with it. A round with no `-Reviewer`, an `UNVERIFIED` line, an
  incomplete or impossible line, or a line that does not belong to this round (`round=` must equal `-Round`,
  `rev=` must equal `-Revision`, `-OutputFile` must be named `<label>.stdout.md` and hash to `out=`,
  `-PacketFile` must hash to `packet=`) is logged as unverified and cannot close a gate.
  The script's own summary line and, on HIGH gates, the STATUS row's Verdict cell show the reviewer;
- the gate kind (`-GateKind plan|diff|docs`): a HIGH diff gate, or a HIGH gate with no `-GateKind`, closes only
  on an Astra round; a clean Sol round there is logged valid, `closed=False`, held open;
- the rerun reason: `blocker`, `incomplete_fix`, `fix_induced`, `scope_change` or `invalid_run`.

Claude verifies Codex's findings and passes the inventory; the script fails closed on anything it can check
(verdict line, coverage, tags, blocker/verdict/disposition contradictions, evidence present and on the reviewed
revision; see its header). `-Revision` and `-Coverage complete|incomplete` are required, and HIGH gates must pass
`-StatusFile`. Pass lists comma-separated (`-Blocking 'F-3,F-4' -Dispositions 'F-1=FIXED,F-2=DISPUTED'
-Evidence 'F-1=pytest 12 passed,F-2=app/x.py:40'`). `-SelfTest` exercises the real logging path. With `-StatusFile`, the script also appends the round's row to that gate's STATUS.md, so Claude never hand-edits
tables. LOW/MEDIUM gates keep prompt + response + the log line. HIGH gates keep the full packet folder (exact-SHA
evidence policy).

## Handling Results

Treat Codex output as advisory, not authoritative.

- Verify any concrete claim against the code before editing.
- Ignore suggestions that conflict with repo patterns, user instructions, or task scope.
- Do not enter a "must obey Codex" loop. Claude owns the final engineering call and may reject a Codex finding with cited code/test/doc/user-constraint evidence — state the rejection plainly and rerun review on the revised rationale rather than silently ignoring it.
- Convert valid findings into Claude-owned edits, then rerun the relevant checks.
- In the final response, mention that Codex was used as a read-only reviewer if its findings materially influenced the work.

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

If a finding is real but the fix is one of those decision-class changes, do the
mechanical/low-risk parts automatically and ask only about the decision-class
part. Default to fixing; reserve the question for things that are actually a
choice.

## Safety Notes

- Read-only by default (`-s read-only`); never drop it without explicit user direction.
- Pass text into Codex via the prompt; do not grant it write authority over the repo.
- Do not pass secrets, private tokens, `.env` contents, or unrelated personal data.
- Logs and diffs are common review inputs and frequently contain credentials, tokens, connection strings, or personal data. Scan and redact them before packetizing or pasting into the prompt.
- If Codex output suggests commands, inspect them before deciding whether Claude should run them. Never auto-run a Codex-suggested command.
