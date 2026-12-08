---
type: learning
title: Codex Exec Reviews Go Agentic Token Burn
status: done
created: '2026-07-16T00:00:00.000Z'
project: agent-knowledge-brain
validate: false
ingested_at: '2026-07-16T22:45:39.610Z'
source_kind: mcp:put_page
ingested_via: mcp:put_page
tags:
  - agent-tooling
  - codex
  - skills
  - token-spend
---

# Codex exec reviews go agentic and burn tokens unless told text-only

**Gotcha:** an unconstrained `codex exec` review prompt makes Codex behave agentically — it browses external docs, runs local CLI help to verify claims, and evaluates the `~/.codex/AGENTS.md` knowledge-check contract. Each agentic turn re-sends the growing context. Measured: 24,703 tokens for an ~800-token plan packet (2026-07-16, gpt-5.6-terra medium).

**Fix:** open every review prompt with a text-only constraint: "Text-only review: review only the packet content provided. Do NOT browse the web or docs, run commands, or read files unless the packet is insufficient — state what is missing instead of fetching it." Plus an AGENTS.md exception exempting non-interactive exec reviewer runs from the knowledge-check routing.

**Measured floor after fix:** ~6-15k tokens even on trivial packets (6.3k / 9.3k / 15.1k) — fixed system-prompt + AGENTS.md overhead plus reasoning variance. Delta-only re-reviews run ~3k.

**How to apply:** the fix is encoded in the `codex-readonly-review` Claude skill ("Token discipline" section) and `~/.codex/AGENTS.md`. Rule of thumb: >20k on a small packet = reviewer went agentic; check output for browsing/command lines. Don't downgrade the model to save tokens — behavior, not model tier, drives the cost.

Indexed at the tooling hub: [[agent-tooling]]
