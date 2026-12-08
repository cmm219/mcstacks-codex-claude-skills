---
type: concept
title: Chunking a Codex review packet by file category wastes a whole round
created: '2026-08-05T00:00:00.000Z'
validate: false
ingested_at: '2026-08-05T21:12:49.503Z'
source_kind: put_page
ingested_via: put_page
tags:
  - agent-tooling
  - codex
  - gotcha
  - review
---

# Chunking a Codex review packet by file category wastes a whole round

[[gotchas/review-packets-omitting-the-service-layer-produce-confident-wrong-findings]] covers packets that ACCIDENTALLY omit a layer. This is the same failure mode arrived at DELIBERATELY: splitting one change into several packets by file category to respect a size budget. Do not do it.

Measured on a 36-file, +3033/-201 HIGH-risk batch (a private multi-tenant SaaS project, 2026-08-05), gpt-5.6-terra at medium, split into source / new tests / amended tests / CI config. Each chunk carried a shared header describing the whole batch, so every chunk read as an incomplete packet:

- **source alone** -> bare `CHANGES REQUIRED`, ZERO findings. 22,670 tokens for nothing. (The bare-verdict shape itself is [[gotchas/codex-review-demand-per-finding-output-not-bare-verdict]]; here the under-specified INPUT triggered it, not just the output contract.)
- **amended tests alone** -> four "findings", all of them "you did not show me the production code / the CI files".
- **new tests alone** -> three real findings, but two existed only because the file that already covered them sat in a different chunk. One of those ("no test proves a flag cannot grant above tier") was answered verbatim by a test in the chunk it could not see.
- **CI config + guards + docs** -> the ONLY clean review, and it gave explicit accepts on both disposition questions. It was the only chunk that happened to be self-contained.

Re-sending source + ALL tests as ONE self-contained 145 KB packet produced a real review immediately, and the round-2 delta closed the gate.

## Rule

Chunk only at genuinely SELF-CONTAINED boundaries. Never split a production surface from the tests that prove it. 145 KB reviewed fine in one shot - oversize is a far rarer problem than missing context. If a chunk header describes a scope wider than the chunk, the chunk gets reviewed as incomplete.

When you must chunk, state in each header what is out of scope AND that it was already reviewed and cleared, so the reviewer does not re-raise it as a blocker.

## Corollary: a finding can be right about the defect and wrong about the mechanism

Codex flagged a non-atomic pytest factory (deployment-setting mutated before the organization was validated) and predicted the existing guard "should fail under normal SQLAlchemy autoflush behavior". The session was built with `autoflush=False`, so the guard passed - but only through an unstated coupling to that option, which WAS the real defect. Reasoning from the stated mechanism alone would have wrongly rejected a valid finding. Reproduce the mechanism yourself before accepting OR rejecting; a throwaway probe printing `db.new` / `db.dirty` settled it in one run.

Related: [[tools/agent-tooling]], [[gotchas/docker-desktop-inference-socket-relaunch-not-a-reboot]]
