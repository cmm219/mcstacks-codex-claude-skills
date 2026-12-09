# Changelog

## 0.6.2 - 2026-12-08

- Update `codex-readonly-review` to skill version 2.4.1+public: `review-log.ps1` decides whether a gate closes from validity and open blocking findings only (removing a check that 0.6.1 made always true), and its self-test now checks the review fields of the status row a clean round writes. No change to how reviews are routed or when gates close.

## 0.6.1 - 2026-12-08

- Update `codex-readonly-review` to skill version 2.4.0+public: no more separate closing round on the stronger model. Every gate, high-risk diff gates included, closes on its last valid round with no blocking finding open, whichever model ran it; round 1 of plan and diff gates on medium- and high-risk work still runs on the stronger model. `review-log.ps1` no longer holds a gate open for a closing round (self-test updated), and older evidence lines that name the closing route still parse.

## 0.6.0 - 2026-12-08

- Lead the README with the Claude-driver direction (Claude Code writes, Codex reviews read-only), keeping the Codex-driver skills as the mirror.
- Add the Claude Code + Codex starter kit (`claude-code-codex-starter-kit/`): a paste-the-prompt walkthrough that installs both review skills, plus gotchas, optional gbrain memory setup (Garry Tan's tool, credited), and project workflow templates and scripts. The kit bundles the Windows and macOS skill snapshot it was tested with; the root skill folders are the latest versions. Also attached to the GitHub release as a zip.
- Update `codex-readonly-review` to skill version 2.3.1+public: a routing table (a stronger model for first and closing rounds, a lighter one for delta, docs and low-risk rounds), the BLOCKING / NON-BLOCKING closure contract, round budgets with verify-only rounds, and packet-content rules.
- Add `codex-readonly-review/scripts/`: `codex-review-run.ps1` (time-limited rounds with one fallback model and a `REVIEWED-BY` evidence line tied to hashes of the packet and the answer), `review-log.ps1` (fail-closed JSONL review log) and `resolve-codex.ps1` (picks the newest installed Codex CLI). Each has an offline self-test. Tested on Windows with PowerShell 7; macOS and Linux are untested (passing `-Codex <path>` should handle CLI discovery there).
- Replace the hardcoded MCP-server override in review commands with an optional `-DisableMcpServer` parameter (one name, or several as one comma-separated string), covered by four new self-test checks.
- Update `claude-readonly-review` to the current skill: an asynchronous review runner with a per-surface session registry, budget and result caps, a large-diff chunking policy, and an orchestration contract with offline self-tests.
- Add a fail-closed Claude CLI safety receipt to `claude-readonly-review`. It ships as a placeholder; pin your own `claude` executable with `refresh-safety-receipt.ps1` on first run and after every Claude Code upgrade or McStacks reinstall.

## 0.5.0 - 2026-06-09

- Add `codex-readonly-review`, the Claude-driver mirror of `claude-readonly-review`: a Claude Code skill that calls the local Codex CLI as a read-only second reviewer while Claude owns all repo actions.
- Document hard-won codex CLI operational fixes inside the new skill: invalid `service_tier` values fail config load before any prompt runs (and the `"fast"` unblock burns ~2x tokens), `"flex"` is rejected server-side on ChatGPT-plan auth, standard tier means omitting the key (per-call via a clean `CODEX_HOME` copy), and `codex exec` hangs forever on open stdin in non-TTY shells unless stdin is piped or explicitly closed.
- Add a round-aware effort ladder to the new skill: full reasoning spend on round 1 of a gate, low-effort delta-only re-review rounds, mini-model for mechanical fix-closure checks, and never silently downgrading an approval gate.
- Skip Claude-driver skills in `install.sh`, `install.ps1`, and `mcstacks-upgrade.mjs` so Codex installs stay Codex-only; README documents the manual Claude-side install.

## 0.4.1 - 2026-06-05

- Write the Windows install manifest as UTF-8 without a BOM so Node-based upgrade parsing works after `setup.ps1`.
- Make `setup.ps1 -Destination` run preflight against the same target Codex home used for installation.
- Allow preflight to respect `CODEX_SKILLS_DIR` when verifying a direct skills-directory install target.

## 0.4.0 - 2026-06-05

- Rework the README into a product-first McStacks surface with audience, quick start, workflow loop, skill table, and see-it-work example.
- Add `examples/README.md` for first-use prompts and example routing.
- Add root setup wrappers for Windows and macOS/Linux.
- Write a local `.mcstacks/manifest.json` during install so future upgrades can use an allowlist instead of guessing ownership.
- Add `mcstacks-upgrade` and `scripts/mcstacks-upgrade.mjs` for manifest-based upgrade, backup, preflight, and changelog summary.
- Add team/project setup documentation for public-safe adoption in other repos.

## 0.3.2 - 2026-06-04

- Add McStacks consolidation PRD, skill inventory, serious-project setup docs, setup modules, workflow pages, and brain templates.
- Strengthen `claude-readonly-review` with high-risk plan and QA gates from the latest private source reference.
- Reframe the repository as the broader McStacks public agent stack, with top-level `brain/`, `workflows/`, and `agents/` areas.
- Add local-first brain guidance for fast, minimal-context knowledge routing.
- Add `TASKS.md` with a planned Claude-to-Codex trigger workflow.
- Strengthen `claude-readonly-review` with the default plan-approval and final diff/QA approval loops.
- Add model routing guidance for `opus`, `sonnet`, and chunked large-context review packets without pinning future model IDs.
- Document same-session review reuse with `--output-format json` session capture and `--resume`.
- Add Markdown review packet conventions, freshness checks, finding IDs, status tags, timeout handling, and opt-in raw-response retention guidance.
- Update the read-only review example and README workflow to reflect the improved loop.

## 0.3.1 - 2026-05-16

- Expand README guidance on when to use each skill.
- Add typical workflow sections for review, gated design, and PRD-to-shipping flows.

## 0.3.0 - 2026-05-16

- Add `pr-batching` for choosing one PR, stacked PRs, or split PRs based on risk and verification boundaries.
- Add `prd-review-loop` for drafting, scoring, reviewing, and iterating PRDs before design or implementation.
- Add `prd-ship-loop` for bounded execution of approved PRDs or task lists through implementation, review, PRs, checks, and smoke QA.
- Strengthen `claude-readonly-review` with batch-level plan review guidance for approved multi-PR scopes.
- Update README and examples for the expanded workflow skill set.

## 0.2.2 - 2026-05-16

- Add Batch Autonomy project instructions for approved multi-step task scopes.
- Document optional `CLAUDE_DESIGN_CLI` support for design-enabled Claude wrappers or profiles.
- Strengthen `claude-design-loop` artifact approval, timeout handling, and mechanical-vs-design edit boundaries.

## 0.2.1 - 2026-05-14

- Add `AGENTS.md` with local project instructions for future Codex sessions.

## 0.2.0 - 2026-05-14

- Add `claude-design-loop` for strict design artifact approval loops.
- Document the full flow: Claude artifact, Codex review, user approval, app implementation, Codex QA, final user approval.
- Position local `/design-html` workflows as optional user-installed design providers.

## 0.1.1 - 2026-05-14

- Document optional local design-skill workflows for `claude-design-html`.
- Clarify that third-party design skills should remain local design-time tools and should not be vendored into app repos.
- Add example prompt for artifact-first design workflows.

## 0.1.0 - 2026-05-14

- Initial public release.
- Add `claude-readonly-review`.
- Add `claude-design-html`.
- Add Windows/macOS/Linux install and preflight scripts.
- Add safety, examples, troubleshooting, and contribution docs.
