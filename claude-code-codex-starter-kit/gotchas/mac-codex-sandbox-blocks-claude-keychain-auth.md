---
type: concept
title: >-
  MAC — Codex sees Claude as 'Not logged in': Seatbelt blocks Keychain unless
  sandbox network is on
scope: >-
  MAC ONLY — Windows stores the Claude credential in a file and never hit this.
  Observed with Claude Code 2.1.251 (re-verified on 2.1.283) + Codex app
  codex-cli 0.155.0-alpha; re-check if versions change
created: '2026-09-26T00:00:00.000Z'
machine: mac
updated: '2026-09-27T00:00:00.000Z'
validate: false
tags:
  - agent-tooling
  - auth
  - claude-code
  - codex
  - gotchas
  - keychain
  - mac
  - sandbox
---

# Codex on Mac: `claude auth status` → loggedIn:false while Terminal shows claude.ai/max

**Symptom:** from a Codex thread, `claude auth status` → `loggedIn:false, authMethod:none`; reviews fail `Not logged in · Please run /login`. Terminal/iTerm are fine. Re-login and Codex restart don't help.

**Root cause (reproduced with `codex sandbox`):** Claude Code on macOS keeps its Max OAuth login ONLY in the login Keychain (service `Claude Code-credentials`; no `~/.claude/.credentials.json`). Codex's Seatbelt profile allows `mach-lookup com.apple.SecurityServer` only in its *network-enabled* block. Codex threads run workspace-write with network off (logs: `~/.codex/logs_2.sqlite`, `sandbox_policy=WorkspaceWrite { network_access: false }`), so Keychain IPC is denied (`deny mach-lookup com.apple.SecurityServer` / `com.apple.securityd.xpc`) and Claude sees no credential. The same cause gives gbrain `ENOTFOUND` from Codex. Heartbeat/automation threads are `approval_policy=never`, so they cannot even request escalation.
- Repro tip: `codex sandbox -c 'permissions.X.extends=":workspace"' -c 'permissions.X.network.enabled=true' -P X -- claude auth status` flips it to loggedIn:true. `-c sandbox_workspace_write.network_access=true` did NOT enable network in `codex sandbox`.
- `codex execpolicy check` does not unwrap `bash -lc '...'` scripts, so it can't prove runtime matching of pipelines.

**Do NOT fix by:** re-login, API key / `claude setup-token`, switching Codex to `danger-full-access` as the fix, global `[sandbox_workspace_write] network_access = true`, or a raw `claude -p` prefix rule (see shared hook-escape gotcha).

**Fix (owner-approved 2026-09-26):** fixed wrapper `$HOME/.local/bin/claude-readonly-review` (no args, tool-less, `--safe-mode --strict-mcp-config`, `cd /var/empty`, `env -i`). The wrapper is used in EVERY mode. Which path to take depends on the thread's actual sandbox + approval settings (skill rule 1):
- **Full access (`DangerFullAccess`)**, any approval policy: no sandbox → run the preflight + wrapper directly, no escalation.
- **Sandboxed + approvals on-request**: `sandbox_permissions:"require_escalated"`; owner's "always allow" persists `prefix_rule(pattern=["$HOME/.local/bin/claude-readonly-review"], decision="allow")` and `prefix_rule(pattern=["claude","auth","status"], decision="allow")`.
- **Sandboxed + approvals never** (heartbeat/automation): report "blocked" and stop. Invocation: `cat <packet.md> | $HOME/.local/bin/claude-readonly-review`. Documented in `~/.codex/skills/claude-readonly-review/SKILL.md` (v1.3.2 as of 2026-09-27). Fallback if needed: a `[permissions.claude-review]` profile extending `:workspace` with `network.enabled=true` (proven in `codex sandbox`).

**Second gotcha (hit during verification):** the Codex app saves the permission mode per host and applies it to every NEW chat (`~/.codex/.codex-global-state.json` → `agent-mode-by-host-id: {"local":"full-access"}`). "Open a new chat" does NOT reset it to on-request. Its remembered non-full mode is `guardian-approvals` (Auto-review: an AI approves escalations), which can't test owner "always allow" persistence either. Also: a skill rule "approvals=never → stop" is wrong on its own, because Full-access threads are also `never` but have no sandbox. Key the stop on sandboxed AND never.

**Third gotcha, model version (2026-09-27):** the `opus` alias is capped by the installed Claude Code version. 2.1.251 mapped `opus` → `claude-opus-5` and rejected `claude-opus-5-5` with "API Error: 400 Claude Code 2.1.251 does not support this model; version 2.1.280 or newer is required". After `claude update` → 2.1.283, `opus` → `claude-opus-5-5` with NO wrapper change. To move to a newer Opus, update the CLI; never pin a model ID in the wrapper (that edits an approved permission boundary every release). After any CLI update, re-run the sandbox repro, wrapper arg rejection, and wrapper hook-isolation probe. All three were unchanged on 2.1.283.

**Status 2026-09-27: VERIFIED in the owner's real Codex environment (Full access path).** Thread log: `approval_policy=Never sandbox_policy=DangerFullAccess`. `claude auth status` → loggedIn:true / claude.ai / max; `cat ok-probe.md | claude-readonly-review` → `subtype:success`, `is_error:false`, `result:"OK"`, `permission_denials:[]` (model claude-opus-5 on 2.1.251; the same wrapper now returns claude-opus-5-5 on 2.1.283 from the Mac shell). Wrapper hash unchanged (sha256 c9d71983…). NOT yet exercised: the sandboxed on-request path (escalation + persisted rule + pipe-form auto-approve on re-run). No claude rules are in `default.rules` yet. That path stays PROVISIONAL; it only matters if the owner runs Codex sandboxed. Codex review trail: gpt-6-astra medium. Wrapper gate: R1 CHANGES REQUIRED → R2 APPROVED → R3 (mode-rule delta) APPROVED. Opus 5.5 + astra-default gate: R1 APPROVED WITH CHANGES (fingerprint, wording) → R2 APPROVED. Rollback: delete the wrapper + any `claude` rule lines in `~/.codex/rules/default.rules`.

Shared mechanism: [[gotchas/shared-escalated-claude-p-loads-cwd-hooks]]. Hub: [[tools/agent-tooling]]. Provenance: 2026-09-26/27, a project session.
