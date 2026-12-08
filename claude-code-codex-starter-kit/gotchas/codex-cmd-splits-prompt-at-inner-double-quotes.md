---
type: concept
title: >-
  Gotcha: codex.cmd (npm codex-cli 0.153.4) splits the exec prompt at inner
  double quotes
validate: false
---

# Gotcha: codex.cmd (npm codex-cli 0.153.4) splits the exec prompt at inner double quotes

Symptom: `codex exec "..."` via `%APPDATA%\npm\codex.cmd` exits 2 with `error: unexpected argument '<word>' found` — the word after the first inner double quote in the prompt. The .cmd shim re-tokenizes the argument string, so any embedded " ends the prompt argument.

Fix: keep the prompt string free of double quotes (use single quotes or none) and pipe the packet body via `Get-Content -Raw packet.md | codex.cmd exec $prompt ...` so the long text never touches the command line. Also: stdout/stderr stay empty until completion — a 15-minute silent run (gpt-6-astra high, ~285k tokens) with an ~800 MB helper process is normal, not a hang. Observed 2026-09-09 while running the Astra results gates for the MYTHOS tape-replay engine. Related: [[decisions/2026-09-09-tape-replay-engine-canonical-backtest-model]], hub [[tools/agent-tooling]].

Tags: agent-tooling, codex, windows
