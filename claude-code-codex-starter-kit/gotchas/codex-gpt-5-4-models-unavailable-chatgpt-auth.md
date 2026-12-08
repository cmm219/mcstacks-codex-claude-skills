---
type: gotcha
title: >-
  gpt-5.4 and gpt-5.4-mini return 400 on Codex with ChatGPT-account auth
  (2026-10-11)
created: '2026-10-11T00:00:00.000Z'
updated: '2026-10-11T15:00:00.000Z'
validate: false
ingested_at: '2026-10-11T17:16:29.291Z'
source_kind: put_page
ingested_via: put_page
tags:
  - agent-tooling
  - codex
---

# gpt-5.4 and gpt-5.4-mini are gone on ChatGPT-account Codex auth

**Symptom:** `codex exec -m gpt-5.4` (or `gpt-5.4-mini`) exits with empty stdout; stderr has `400 ... "The 'gpt-5.4' model is not supported when using Codex with a ChatGPT account."` Verified 2026-10-11 on the standalone 0.144.3 and the 0.162 desktop CLI.

**Impact:** the `codex-readonly-review` skill used `gpt-5.4` low as its cheapest code-review floor and `gpt-5.4-mini` for non-code chores; both paths were dead. Fixed in the skill the same day: terra medium is the only cheaper review tier (owner opt-in), and non-review chores and transport smoke tests use `gpt-5.6-terra` at low. Working models seen: `gpt-6-astra`, `gpt-5.6-terra`.

**Also:** `~/.codex/config.toml` default is `model = "gpt-6-astra"`. Its effort was `xhigh` until the owner set it to `high` on 2026-10-11 (backup `config.toml.bak.2026-10-11-effort`; confirmed with codex-cli 0.162.1: a call with no effort flag ran astra/high; the Codex desktop app's own effort setting was not checked). Reviews still pass the effort explicitly, which keeps them at high whatever this default becomes later.

Related: [[decisions/2026-09-27-codex-reviews-gpt-6-astra-high]] . Hub: [[tools/agent-tooling]]
