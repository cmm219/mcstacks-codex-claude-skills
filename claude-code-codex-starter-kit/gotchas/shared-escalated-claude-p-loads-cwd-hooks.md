---
type: concept
title: >-
  SHARED — escalated `claude -p` loads cwd hooks/.mcp.json/CLAUDE.md (sandbox
  escape via planted hook)
scope: >-
  shared (Claude Code behavior); observed on Mac 2026-09-26 with Claude Code
  2.1.251, Windows unverified
created: '2026-09-26T00:00:00.000Z'
machine: shared
updated: '2026-09-26T00:00:00.000Z'
validate: false
tags:
  - agent-tooling
  - claude-code
  - codex
  - gotchas
  - sandbox
  - security
  - shared
---

# Escalated `claude -p` loads the caller's workspace config — a sandboxed caller can plant a hook that runs unsandboxed

**Gotcha:** `claude -p` (even with `--tools ""`) still loads project config from its current directory: `.claude/settings.json` hooks, `.mcp.json` MCP servers, and CLAUDE.md. When another agent runs that command *outside* its sandbox (for example Codex `sandbox_permissions: "require_escalated"` + an execpolicy `prefix_rule(["claude","-p",...])`), the sandboxed agent can first write a hook into its own workspace. The escalated Claude process then executes that hook with no sandbox. Reproduced: a temp dir with a SessionStart + UserPromptSubmit hook (`touch <marker>`) → plain `claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json` run there DID create the marker.

Second hole in the same pattern: execpolicy `prefix_rule` is prefix-only, so APPENDED flags (`... --tools "" --tools Bash`, `--dangerously-skip-permissions`) still match. `--tools ""` in the prefix does not enforce tool-less at all.

**Fix: never grant a raw `claude` prefix. Grant a fixed wrapper that:**
- refuses any argument (`[ "$#" -ne 0 ] && exit 2`), which kills append-widening;
- `cd /var/empty` (empty, root-owned) before exec, so there's no workspace config to find;
- passes `--safe-mode --strict-mcp-config` (disables hooks, MCP, CLAUDE.md, skills, plugins; auth still works);
- runs under `env -i` with only HOME/USER/PATH/TMPDIR/LANG (no stale token/base-URL env shadowing);
- calls claude by absolute path and lives outside every sandbox writable root. Same probe through the wrapper: hook did NOT fire. Do NOT use `--bare` for this: it also disables OAuth/Keychain auth, forcing API-key billing.

Generalizes: any time a sandboxed agent may run a CLI escalated, ask "what config does this CLI load from cwd/env?" Config-loading CLIs (claude, git hooks, npm scripts, direnv) turn an allow rule into arbitrary execution.

Mac instance and wrapper: [[gotchas/mac-codex-sandbox-blocks-claude-keychain-auth]]. Hub: [[tools/agent-tooling]]. Provenance: 2026-09-26, a project session (Codex astra review, 2 rounds → APPROVED).
