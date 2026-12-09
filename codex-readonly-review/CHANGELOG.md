# codex-readonly-review changelog

Versions of this skill, separate from the McStacks release number. Every edit: bump `version:` in
SKILL.md and add one entry here.

## 2.4.1+public (2026-12-08), 2.4.0 leftovers
- `review-log.ps1`: `closed` depends only on validity and the open BLOCKING count; the always-true
  `held` check and the STATUS row's unreachable "held open" branch are removed (`held` stays in the
  record, always empty).
- The self-test's STATUS check now pins the Sol round's own row (exactly one new row with its round,
  revision, `valid` and reviewer) instead of only checking that the last row lacks "held open".
- The Fallback-paragraph fix shipped in 2.4.0+public is now upstream too; no other SKILL.md change.

## 2.4.0+public (2026-12-08), no Astra closing round
- Every gate, HIGH diff gates included, now closes on its last valid round with no BLOCKING open,
  whichever lane ran it (Astra or Sol, routed or fallback). The routing table drops the HIGH-diff
  closing-round row (old rows 3-8 become 2-7); round 1 of MEDIUM/HIGH plan and diff gates still runs
  on Astra.
- `review-log.ps1` no longer holds a HIGH diff gate open. `held` stays in the record and is always
  empty; `-Route high-closing` still parses, so older evidence lines stay valid. Self-test updated:
  clean Sol and Sol-fallback rounds close a HIGH diff gate.
- Same public scrubs as 2.3.1+public; `-DisableMcpServer` is unchanged.

## 2.3.1+public (2026-12-08), public port
- The 2.3.1 skill, scrubbed for public release: personal paths, links to private notes and
  machine-specific config removed; examples kept generic.
- The wrapper no longer passes a hardcoded MCP-server override. The new optional
  `-DisableMcpServer <name[]>` parameter adds `-c mcp_servers.<name>.enabled=false` for the servers
  you name.

## 2.3.1 (2026-11-26), packets ending in a blank line
- Fix: `codex-review-run.ps1` marked a round `UNVERIFIED why=header-mismatch` when the packet file
  ended with one or more blank lines. The exact-layout check dropped every trailing newline from its
  copy of the packet, but the CLI echoes them; now only the one final newline is dropped. It failed
  closed: nothing was wrongly approved.
- The fake CLI in `-SelfTest` echoes trailing blank lines like the real one (it hid the bug), and 4
  cases were added (one blank line, three, a line of spaces, CRLF): 50 checks.

## 2.3.0 (2026-11-26), Sol lane, stall fallback, checked evidence
- Routing table: hard rounds on `gpt-6.2-astra` medium (round 1 of plan/diff gates on MEDIUM/HIGH
  work, the closing round of a HIGH diff gate), easy rounds on `gpt-6.2-sol` high (deltas, docs,
  LOW-risk) or medium (verify-only, LOW docs). Both on the fast tier.
- New `scripts/codex-review-run.ps1`: one command per round; a 75 s flat limit on Astra medium and
  `max(150, 120 + 1.5 x packet KB)` s, capped at 600, on Sol and Astra high; a stalled or
  rate-limited Astra call reruns once on Sol high; prints one evidence line (`REVIEWED-BY ...` with
  model, effort, route, fallback reason, label, round, revision, packet and answer hashes) or
  `UNVERIFIED ... why=`. Needs PowerShell 7.
- `scripts/review-log.ps1`: a round is valid only with the wrapper's own line (`-Reviewer`) matching
  `-Round`, `-Revision`, `-OutputFile` and the new `-PacketFile`; new `-GateKind`; a HIGH diff gate
  closes only on an Astra round. A call without `-Reviewer` still runs and logs as unverified.
- "Never silently downgrade" rewritten: the routing rule is the standing opt-in; the result always
  names the reviewer.
- Evidence: a throttled call is silent (4 Astra rounds took 143-588 s; no rate-limit or retry line
  in 1,211 stderr logs). The change went through 8 Codex review rounds. Not yet run on macOS.

## 2.2.0 (2026-11-18), gpt-6.2-astra
- Every review runs on `gpt-6.2-astra` (was `gpt-6-astra`); medium effort and fast tier unchanged.
  Needs codex 0.166.0 or later.
- Evidence: smoke test OK on codex-cli 0.167.0-alpha.3.2; one A/B on a real diff-gate packet
  (6.2: 8 findings, 33 s, 43.5k tokens; 6: 5 findings, 31 s, 25.9k tokens).

## 2.1.0 (2026-11-14), faster first rounds
- HIGH first-round evidence checklist (decisions + deviations, plan-test map, writers/readers,
  callers, migration block, run at SHA with diagnoses, what was not run).
- Small additions inside an approved design: diff gate only, no plan gate.
- Gate evidence uses focused tests; the full suite runs once per release batch.

## 2.0.0 (2026-11-14), smarter loop
- BLOCKING / NON-BLOCKING tag + "closes when" on every finding; severity follows impact, not
  artifact type.
- One closure contract replaces every older exit rule: valid + complete run, verdict and
  dispositions agree, evidence present, no BLOCKING open. Anything else is UNVERIFIED and gets
  re-run.
- NON-BLOCKING items never cost a round. No round cap, and the owner is never asked mid-loop.
- Round budget (MEDIUM 3 / HIGH 4), then verify-only rounds (open blockers + evidence + affected
  context).
- Fixes are checked against "closes when" before resend; delta rounds include affected context.
- No Codex for handoffs, session notes, LOW docs, running approved ops steps, prod reads, live
  tests, settings-value-only changes.
- `scripts/review-log.ps1`: fail-closed round record (JSONL line; STATUS row required for HIGH);
  light storage for LOW/MEDIUM.
- Based on an audit of two weeks of real use (84 gates, 477 rounds); the plan was Codex-approved in
  round 3.

## Earlier versions (reconstructed)
- 1.6.0 (2026-11-12): every review on gpt-6-astra medium + fast tier (was high).
- 1.5.0 (2026-11-07): an unused MCP server switched off on every review call.
- 1.4.0 (2026-10-11): moved to gpt-6-astra high; `resolve-codex.ps1` binary resolver.
- 1.3.x (2026-08): release-evidence cadence transport; A1-A3 packet content contracts.
- 1.2.0 (2026-07-25): convergence checkpoint "never a cap" replaced a ~5-round soft cap; batched
  corrections; no re-review of unchanged approved diffs; pre-code size preflight.
- 1.1.0 (2026-07-16): token discipline (text-only packets, MCP servers off).
- 1.0.0 (by 2026-07-14): first version, read-only Codex review looping until APPROVED.
