---
type: gotcha
title: Codex CLI Rejects service_tier default
date: '2026-06-22T00:00:00.000Z'
validate: false
captured_at: '2026-07-14T00:35:00.518Z'
ingested_at: '2026-07-14T00:35:05.157Z'
source_kind: put_page
captured_via: capture-cli
ingested_via: put_page
tags:
  - cli
  - codex
  - testing
  - windows
---

# Codex CLI Rejects service_tier default

> **Status (2026-07-13): RESOLVED / do not use the workaround below.** The config-load error is fixed on codex-cli 0.142.0+, and `service_tier='fast'` is now banned (~2x cost priority tier). Current invocation rules: [[gotchas/codex-cli-autoplan-windows]] and the codex-readonly-review skill.

During a fresh Codex CLI startup test on 2026-06-22, `codex exec` failed before running the prompt with:

`Error loading config.toml: unknown variant default, expected fast or flex in service_tier`

Workaround used for the test:

```powershell
codex exec -c service_tier='fast' ...
```

Impact: any future Codex CLI smoke test can fail before exercising startup instructions if the local config still contains `service_tier = "default"` or equivalent. This is a harness/config issue, not a knowledge-routing failure.
