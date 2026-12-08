---
type: concept
title: Claude CLI safety receipts expire across CLI upgrades
validate: false
tags:
  - agent-tooling
  - claude-code
  - codex
  - review
---

# Claude CLI safety receipts expire across CLI upgrades

The `claude-readonly-review` runner intentionally binds its safety receipt to the exact native Claude CLI identity and validated zero-tool behavior. After a Claude CLI upgrade, an otherwise healthy review can therefore fail closed with a stale-receipt error even when authentication works.

Do not bypass, hand-edit, or casually refresh the receipt. Treat the failure as an executable-safety revalidation event:

1. Confirm the exact Claude binary/version the runner will invoke.
2. Run the live zero-tool denial probes, including the hidden-marker/filesystem-read denial case.
3. Refresh the receipt only after every denial probe passes.
4. Run the skill's orchestration contract suite in both supported PowerShell hosts when applicable.
5. Resume the blocked review only after the refreshed receipt and contract suite are green.

A project hit this after a CLI upgrade in August 2026. Authentication and the zero-tool probe passed, the receipt was refreshed, and the orchestration contract passed 79/79 before implementation review continued. This is a small tooling repair, but skipping the probes would turn a fail-closed security boundary into an unverifiable assertion.

Evidence: the author's session notes (not included).

Related hub: `tools/agent-tooling`.
