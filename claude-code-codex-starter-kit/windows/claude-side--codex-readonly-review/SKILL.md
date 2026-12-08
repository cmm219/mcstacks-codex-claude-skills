---
name: codex-readonly-review
description: Codex second opinion while Claude drives — read-only Codex CLI review of plans, diffs, or docs, looping until APPROVED. Use for any ask-codex/codex-review request; prefer over the generic /codex wrapper. Never lets Codex edit.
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
codex exec "<prompt>" -C "<working-dir>" -s read-only -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false' < /dev/null
```

`-s read-only` is a sandbox guardrail: it constrains Codex's filesystem writes
and sandboxed command execution. It is a backstop, not the whole enforcement
model — the prompt must STILL instruct Codex not to attempt edits, commits,
pushes, deploys, or other mutating actions, and Claude must never blindly run a
command Codex suggests (inspect it first). `< /dev/null` keeps it
non-interactive.

**Invocation on this machine (Windows) — current as of 2026-10-11 (the resolver picks codex-cli 0.162.1):**

Bare `codex` IS on PATH in both PowerShell and Git Bash (2026-10-11: both resolve
first to `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe`, codex-cli 0.162.1),
but which file wins depends on PATH order and on app updates, so review calls do
not rely on it. **One review route on this machine: PowerShell with the resolver**,
below. Git Bash is described after it for reference only.

- **PowerShell (the review route):** call the CLI by the full path the skill's
  resolver returns, against the real `~/.codex`. PowerShell's env is clean (no
  poisoned `CODEX_API_KEY`). Run the resolver fresh before each review: Codex
  installs in two self-updating places, the hash folder moves when the app
  updates ([[gotchas/codex-desktop-binary-hash-dir-moves-on-update]]), and a
  stale copy sits directly in `%LOCALAPPDATA%\OpenAI\Codex\bin\`. The resolver
  considers `%LOCALAPPDATA%\OpenAI\Codex\bin\<hash>\codex.exe` and
  `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe`, picks the highest
  `--version` (not the newest file time; alpha < beta < rc < release), skips
  candidates it cannot run or parse, stops on an ambiguous tie, throws when
  nothing is found, and never falls back to the standalone CLI. Check its
  ordering with `resolve-codex.ps1 -SelfTest`.

  ```powershell
  $cx = & "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1"
  $env:CODEX_API_KEY=$null; $null | & $cx exec "<prompt>" -s read-only --skip-git-repo-check -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false'
  ```

  If the resolver throws, stop and report its message. If the launch fails with
  "is not recognized" (the app updated between resolve and launch), re-run the
  resolver once and retry; any other failure, stop and report the path and stderr.

  Keep `--skip-git-repo-check`: without it Codex refuses to start in any folder
  that isn't a trusted git repo ("Not inside a trusted directory").
  The `$null |` is the stdin closure (see Shell portability below — omit it only
  to substitute a real pipe like `Get-Content -Raw <packet> |`; never leave
  stdin open). Do NOT set `CODEX_HOME` — let it default to `~/.codex`.
  The standalone CLI at `~/.codex/packages/standalone/current` is 0.144.3 and
  rejects `gpt-6-astra` with a 400 ([[gotchas/codex-astra-needs-npm-codex-0-153]]);
  npm codex 0.153.4 or later also works.
- **Git Bash (reference only, NOT for reviews):** in Git Bash, `codex` resolves
  FIRST to `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe` (codex-cli
  0.162.1 on 2026-10-11), ahead of npm's `codex` and of a
  personal `codex` shim, so that shim never runs (verified with
  `type -a codex`). Git Bash calls therefore hit a raw binary: no empty
  `CODEX_API_KEY` stripping and no automatic `--skip-git-repo-check`. Run reviews
  from PowerShell. If you must call codex from Git Bash, `unset CODEX_API_KEY`
  first (see the wipe hazard below) and pass `--skip-git-repo-check` outside a repo.

**Paper MCP stays off in reviews (2026-11-07).** `~/.codex/config.toml` has a
`[mcp_servers.paper]` entry (Paper design app, `enabled = false` by default). Every
review command passes `-c 'mcp_servers.paper.enabled=false'` so a reviewer never
starts Paper even if the owner switches it on for design work. `-s read-only` is a
filesystem sandbox, not an MCP authorization boundary, so this flag is the isolation.
Keep it on every review template. See `decisions/2026-11-07-paper-mcp-user-scope`.

**`codex` shorthand in later examples:** the command templates further down write
`codex` as shorthand. For review calls, substitute the resolver's path (`& $cx`)
rather than relying on whichever `codex` wins on PATH; the resolver checks and
logs the version every run.

**Auth = ChatGPT account login, standard tier (no API billing). Do NOT use the
`fast` tier.** Auth lives in `~/.codex/auth.json`, created by `codex login`
(browser). Verify with `codex login status` — "Logged in using ChatGPT" is the
good state. This bills the user's ChatGPT subscription, not metered API tokens.
`service_tier="fast"` is priority tier (~2x cost) — never use it; it was only
ever a smoke-test hack to dodge the now-fixed config error below.

**HAZARD — empty `CODEX_API_KEY` wipes auth (verified 2026-06-24).** The Git Bash
/ Claude-Code Bash-tool environment sets `CODEX_API_KEY` to an empty string. An
empty key shadows file/account auth → codex sends an empty bearer → `401
Unauthorized: Missing bearer` → on retries codex **deletes `~/.codex/auth.json`**,
logging the user out. Symptoms: `refresh_token_invalidated` / `token_revoked` /
"Not logged in" after it had been working. Avoid by (a) running these calls from
PowerShell (clean env), or (b) using the Git Bash shim, or (c) `unset
CODEX_API_KEY` before any raw `.exe` call. Recovery: `codex login`.

**service_tier (RESOLVED on 0.142.0):** the old `service_tier = "default"`
config-load error ("unknown variant default, expected fast or flex") is **fixed**
on codex-cli 0.142.0 — the real `~/.codex` loads fine. Rules: always call against
the real `~/.codex`; **never** use the `.codex-claude-test` copy (its stale
`auth.json` caused the 2026-06-24 lockout); **never** use `service_tier="fast"`
(~2x cost). If a future version regresses on `service_tier`, fix the real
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

**Default to `gpt-6-astra` at `model_reasoning_effort="high"` for EVERY review:**
plan gates, diff gates, QA gates, prose and doc reviews, and every re-review
round. This is an owner rule from 2026-09-27
([[decisions/2026-09-27-codex-reviews-gpt-6-astra-high]]); it replaced the earlier
`gpt-5.6-terra` / medium default. Pass `-m gpt-6-astra -c 'model_reasoning_effort="high"'`
explicitly on every call so the tier never depends on `~/.codex/config.toml`.
Before trusting a result, confirm the `model:` and `reasoning effort:` lines in
stderr match what you passed: `gpt-6-astra` / `high` by default, or the cheaper
tier the user explicitly authorized for the session.

**Binary:** astra needs a current CLI. Use the desktop-app binary (Invocation
above) or npm codex 0.153.4 or later; the standalone 0.144.3 returns a 400.
With npm's `codex.cmd`, always pipe the packet on stdin: the shim splits an exec
prompt at inner double quotes ([[gotchas/codex-cmd-splits-prompt-at-inner-double-quotes]]).

**Put all context in the packet.** On this Windows machine, the tested CLI
versions could not spawn the read-only sandbox's shell
(`CreateProcessAsUserW failed: -1073283067`), so file reads fail and Codex marks
repo claims "unverified". Tested 2026-10-11 on the standalone 0.144.3 and the
0.162 desktop CLI ([[gotchas/codex-astra-needs-npm-codex-0-153]]).
Copy the code or text it needs into the packet instead of pointing it at files.

**Latency:** high effort on a large unchunked packet can take 10+ minutes. Chunk
large packets per A1/A3, run reviews in the background, and send delta-only
packets on re-review. Those are the cost levers; the model and effort stay fixed.

### Rounds and cheaper tiers

- **Every round of every gate** runs on `gpt-6-astra` high. Round 1 gets the full
  packet; round 2+ gets only the delta (changed hunks + the findings-to-verify
  list). The savings come from the smaller packet, not a weaker reviewer.
- **A cheaper tier only on the user's explicit opt-in for the session:**
  `gpt-5.6-terra` medium is the only one. `gpt-5.4` and `gpt-5.4-mini` return a
  400 on ChatGPT-account auth (verified 2026-10-11 on both CLIs), so there is no
  lower floor.

The re-review prompt must still demand the one-line verdict
(`APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED`) and list each prior
finding ID with `FIXED / NOT FIXED / DISPUTED` so a low-effort pass has a
mechanical checklist instead of an open-ended review task.

## Model Selection (cheaper models for lighter work)

The `~/.codex/config.toml` default is `model = "gpt-6-astra"` with
`model_reasoning_effort = "high"` (owner set it from xhigh to high on 2026-10-11;
backup `config.toml.bak.2026-10-11-effort`). Confirmed with codex-cli 0.162.1:
a call with no effort flag ran astra/high. The Codex desktop app's own effort
setting was not checked. Review calls still pass
`-c 'model_reasoning_effort="high"'` explicitly, which keeps them at high
whatever this default becomes later. Available models on ChatGPT-account auth (verified 2026-10-11):

| Model | Cost | Use for |
| --- | --- | --- |
| `gpt-6-astra` | Highest | **Default for every review**, always at `high` (owner rule 2026-09-27): plan gates, diff gates, QA gates, prose and doc reviews, and re-review rounds. Needs codex 0.153.4 or later. |
| `gpt-5.6-terra` | High | Previous default (2026-07-13 to 2026-09-27). The only cheaper tier: use it for reviews only when the user opts in for the session. Also the model for non-review chores and transport smoke tests, at `low`. Works on both CLIs. |
| `gpt-5.4`, `gpt-5.4-mini` | n/a | **Unavailable:** 400 "not supported when using Codex with a ChatGPT account" on 0.144.3 and 0.162. Do not use. |
| `gpt-5.3-codex-spark` | research preview, ChatGPT Pro only | Near-instant iteration; not applicable on this account once subscription quota is exhausted. |

Decision rule: **every review defaults to `gpt-6-astra high`**, prose and docs
included. Terra medium only on the user's explicit opt-in for the session.
Non-review chores (summarizing a log, transport smoke tests) use terra at low.

Example non-review call (PowerShell, real `~/.codex`, clean env):

```powershell
$cx = & "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1"
$env:CODEX_API_KEY=$null; $null | & $cx exec "<non-review task — e.g. summarize this log>" -m gpt-5.6-terra -s read-only --skip-git-repo-check -c 'model_reasoning_effort="low"'
```

Never silently downgrade a review. If token pressure makes a cheaper review
tempting, say so and let the user choose; do not quietly demote.

## Keeping Reviews Fast

These habits matter more than raw effort for wall-clock time:

- **Re-reviews send only the delta.** After fixing findings, send the changed
  hunks plus the specific finding in dispute — NOT the entire diff again.
  Assemble the delta per the A2 contract (Packet Content Contracts below):
  `reviewed_sha..head_sha` anchors, mechanical hunk set, whole-change inventory.
  Re-sending a full 1,000-line packet each round multiplies Codex's
  parse+reason time for no benefit. The default model+effort stays
  `gpt-6-astra high` — the savings come from the smaller packet, not from
  downgrading the reviewer. Drop to a cheaper tier only if the user opted in
  for the session. **Never drop to mini** for any review work.
- **Batch corrections per round.** Collect ALL findings from a pass, verify
  them, fix the valid ones together, run the relevant tests once, and send ONE
  correction packet (changed hunks + each finding ID marked
  `FIXED / NOT FIXED / DISPUTED`). Never one round-trip per finding.
- **Don't re-review unchanged approved work.** Once a gate returns clean
  APPROVED on a diff, do not send the same unchanged diff back under a
  different label (pre-commit vs pre-PR vs pre-merge). Any source or test
  change after approval invalidates it and gets a delta re-review.
- **Don't block on Codex.** For anything that will take more than a minute, run
  the `codex exec` call in the background and do other verification meanwhile.
- **Match ceremony to risk.** A small, low-risk diff needs at most one
  `git diff | codex exec` pass — or no Codex gate at all. Reserve the
  full multi-round Markdown-packet loop for genuinely high-risk flows (publish,
  billing, auth, money/data boundaries) or when the user asks for it.
- **Fix the environment once.** If type-checks or tests need deps the working
  tree lacks (e.g. a worktree with no `node_modules`), set that up once rather
  than fumbling it per call.

### Token discipline (text-only reviews)

Unconstrained, Codex reviews agentically — it browses docs, runs CLI help, and
evaluates the global `~/.codex/AGENTS.md` knowledge-check contract on every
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
git -C "<repo>" diff | codex exec "Text-only review: review only the diff provided in the <stdin> block; do NOT browse the web or docs, run commands, or read files — if it is insufficient, state what is missing instead of fetching it. You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Review the diff in the <stdin> block for bugs, runtime risks, security issues, and UX problems. Return findings ordered by severity with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false'
```

Tiny focused diff (single file):

```bash
git -C "<repo>" diff -- path/to/file.ts | codex exec "Text-only review: review only the diff in the <stdin> block; do NOT browse the web or docs, run commands, or read files. Do NOT edit or run mutating commands. Return only actionable findings with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<repo>" -s read-only --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false'
```

Packet review (preferred for approval gates and anything non-trivial):

```bash
cat "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/prompt.md" | codex exec "Text-only review: review only the Markdown packet in the <stdin> block; do NOT browse the web or docs, run commands, or read files — if the packet is insufficient, state what is missing instead of fetching it. You are a read-only reviewer. Do NOT edit files, commit, push, deploy, or run mutating commands. Review the Markdown packet in the <stdin> block. Return findings ordered by severity with file/line references, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false' > "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stdout.log" 2> "<packet-root>/codex-packets/YYYY-MM-DD-<slug>/stderr.log"
```

Fallback (no pipe available): embed the packet with `$(cat ...)` in the prompt,
keeping `< /dev/null` to stay non-interactive. Use this only when stdin piping is
not an option, since `$(cat ...)` is subject to command-line length limits (see
Transport):

```bash
codex exec "Text-only review: review only the content below; do NOT browse the web or docs, run commands, or read files. Do NOT edit or run mutating commands. Return findings by severity, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED.

$(cat /tmp/packet.md)" -C "<working-dir>" -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers.paper.enabled=false' < /dev/null > /tmp/stdout.log 2> /tmp/stderr.log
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
| Small packet, `high` | 1-3 min | ~5 min |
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
- F-001 (High) <title> — FIXED — hunk: `src/foo.ts` @@ -120,7 +120,9 @@ (below)
- F-002 (Med) <title> — DISPUTED — evidence: <cited code/test>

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
DECISION (not a mechanical fix), an explicit user interruption, or a standing
disagreement that survives the convergence checkpoint below — in those cases
stop and show the user the open disagreement.

You are NOT required to agree with Codex. It is advisory. If a finding is wrong,
reject it with cited evidence and keep looping on the corrected rationale — but
"keep looping" still applies; rejecting a finding is a documented exit path, not
a reason to silently stop.

When this skill backs implementation work, default to a two-gate loop unless the
user says review-only, plan-only, one-pass, or no-loop:

1. **Plan gate before editing**: send Codex a scoped implementation plan + QA
   plan. Estimate implementation size here, before coding: at roughly 1,500
   changed lines, 15 files, or three independent risk surfaces, either split
   the work into smaller PR-sized slices or document why it is inseparable and
   predefine its coherent review chunks now — do not discover the decomposition
   after the diff exists. If Codex returns required changes, blockers, APPROVED WITH CHANGES, or
   material cautions, Claude updates the plan and reruns review until Codex
   returns APPROVED with no required changes, or Claude rejects a finding with
   code-backed reasoning. Default: every round runs on `gpt-6-astra high`,
   delta-only on re-review. Drop to a cheaper tier only if the user explicitly
   opts in for the session. Never drop to mini.
2. **Implementation gate**: Claude implements the approved plan. Codex stays
   read-only.
3. **Diff/QA gate after implementation**: Claude runs the planned verification,
   then sends Codex the final diff + command results. Fix in-scope gaps, rerun
   verification, rerun Codex review until approved. Same default — every round
   `gpt-6-astra high`, delta-only on re-review. The diff gate is a new gate, so
   its round 1 packet is the full diff rather than a delta.

For high-risk work (money movement, authorization, schema migrations,
concurrency, data imports, production deploys) the loop is mandatory. Use it as a
batch-level gate, not a per-PR ritual.

User interruption overrides the loop. Stop at the boundary and report state.

Convergence checkpoint (never a cap): review continues until every verified
actionable finding is resolved — there is no round count that permits closing a
gate with known problems. After ~3 rounds on one gate without closure, pause
launching new reviews long enough to diagnose WHY it isn't converging —
oversized packet, one-finding-at-a-time corrections, unstable design, unclear
dispositions — then restructure (consolidate fixes, shrink or split the packet,
decompose the surface) and continue. Escalate to the user only for a genuine
product/money/scope decision or a standing disagreement where Claude has
evidence a remaining finding is wrong and Codex keeps repeating it.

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
