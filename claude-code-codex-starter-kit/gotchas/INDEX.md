# Gotchas behind the review skills

These are the author's notes on real problems hit while running the two skills, exported from the author's knowledge base (one page per file, frontmatter kept). The skills refer to some of them as `[[gotchas/...]]` links. They are dated observations about specific tool versions, not rules; check the version mentioned before assuming one still applies. Links inside them to other pages (for example `[[tools/agent-tooling]]`) point at pages that are not included.

| File | What it records | Platform |
| --- | --- | --- |
| `2026-06-22-codex-cli-service-tier-default.md` | Codex CLI Rejects service_tier default | Resolved; background for the no-fast-tier rule |
| `claude-cli-safety-receipt-stale-after-upgrade.md` | Claude CLI safety receipts expire across CLI upgrades | Windows (async runner) |
| `codex-astra-needs-npm-codex-0-153.md` | gpt-6-astra needs codex-cli 0.153.4 (npm); its Windows sandbox cannot read files | All (CLI version floor); fix text is Windows |
| `codex-cmd-splits-prompt-at-inner-double-quotes.md` | Gotcha: codex.cmd (npm codex-cli 0.153.4) splits the exec prompt at inner double quotes | Windows (npm `codex.cmd`) |
| `codex-desktop-binary-hash-dir-moves-on-update.md` | The Codex desktop binary's folder can move on app updates | Windows (desktop-app CLI) |
| `codex-direct-exec-needs-skip-git-repo-check.md` | A direct `codex.exe exec` needs `--skip-git-repo-check` outside a git repo | All |
| `codex-exec-reviews-go-agentic-token-burn.md` | Codex exec reviews go agentic and burn tokens unless told text-only | Shared |
| `codex-gpt-5-4-models-unavailable-chatgpt-auth.md` | gpt-5.4 and gpt-5.4-mini are gone on ChatGPT-account Codex auth | Shared |
| `codex-review-cannot-run-the-test-suite-or-probe-the-venv.md` | A read-only Codex review cannot run the suite, and probes the wrong interpreter | Shared |
| `codex-review-packet-chunking-wastes-a-round.md` | Chunking a Codex review packet by file category wastes a whole round | Shared |
| `mac-codex-sandbox-blocks-claude-keychain-auth.md` | Codex on Mac: `claude auth status` → loggedIn:false while Terminal shows claude.ai/max | Mac |
| `shared-escalated-claude-p-loads-cwd-hooks.md` | Escalated `claude -p` loads the caller's workspace config — a sandboxed caller can plant a hook that runs unsandboxed | Shared |
