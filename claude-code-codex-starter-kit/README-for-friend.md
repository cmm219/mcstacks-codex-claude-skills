# Two-AI code review setup (Claude Code + Codex) — install notes

**New to this? Open `START-HERE.md`** for the order of operations and every prompt, and read `GUIDE-for-friend.md` for the why.

**Easiest route:** open Claude Code inside the unzipped folder and paste the contents of `PROMPT-for-friend-to-paste.md`. Claude installs everything, walks you through the browser sign-ins (subscription accounts, no API keys) and runs a smoke test. The rest of this file is the manual version / reference.

Two "skills" (instruction files an AI coding agent reads before a task). They are mirror images of each other:

| Folder | Who drives | Who reviews | Install to |
| --- | --- | --- | --- |
| `windows/claude-side--codex-readonly-review/` | Claude Code | Codex (read-only) | `%USERPROFILE%\.claude\skills\codex-readonly-review\` |
| `windows/codex-side--claude-readonly-review/` | Codex | Claude Code (read-only) | `%USERPROFILE%\.codex\skills\claude-readonly-review\` |
| `gotchas/` | the author's dated notes on problems hit while running these skills (see its INDEX.md) | | read as needed |
| `PROMPT-context-lean.md` | optional prompt: hide rarely used skills via `skillOverrides` to save context | | paste when you have many skills |
| `workflow/` | optional: the author's session-end skill, project/control templates, hygiene and version scripts; see `workflow/README.md` and `workflow/ATTRIBUTION.md` | | via `PROMPT-project-setup.md`, `PROMPT-github-backup.md`, `PROMPT-gstack-qa.md` |
| `gbrain/` | optional memory layer (Garry Tan's gbrain + three small add-ons); see `gbrain/ATTRIBUTION.md` and `gbrain/PROMPT-gbrain-setup.md` | | per its prompt |
| `mac/claude-side--codex-readonly-review/` | Claude Code | Codex (read-only) | `~/.claude/skills/codex-readonly-review/` |
| `mac/codex-side--claude-readonly-review/` | Codex | Claude Code (read-only) | `~/.codex/skills/claude-readonly-review/` (needs the `~/.local/bin/claude-readonly-review` wrapper described in its SKILL.md) |

Copy the folder and keep the folder name shown above (the agent finds a skill by its folder and `name:` field). Then `/codex-readonly-review` in Claude Code, or `$claude-readonly-review` in Codex, is available.

## What you need installed

- Claude Code CLI, signed in with your Claude subscription (`claude auth login --claudeai`).
- Codex CLI, signed in with your ChatGPT account (`codex login`). The Codex desktop app installs a CLI too; the skill's `resolve-codex.ps1` finds the newest one automatically.
- PowerShell 7 (`pwsh`) on Windows. Reviews run from PowerShell, not Git Bash (Git Bash sets an empty `CODEX_API_KEY` that can log Codex out; see the HAZARD note in the skill).

## Mac notes

- No resolver script: the Mac skill uses `codex` from PATH (npm global install).
- Every Codex call passes `-c 'mcp_servers={}'` instead of the Paper flag, and reviews run at `medium` effort.
- The Codex-side skill requires a tiny wrapper script at `~/.local/bin/claude-readonly-review` plus two Codex approval rules, because the Codex sandbox cannot reach the macOS Keychain where Claude Code stores its login. The author's tested copy is in `mac/codex-side--claude-readonly-review/wrapper/` with a README that explains what a wrapper is, why the Mac needs one, and how the two rules are added (through Codex's approval prompt, never by hand). Install it to `~/.local/bin/`, `chmod +x` it, and read it first; it is short.
- Paths `/Users/<owner>` were replaced with `$HOME` or `/Users/<your-username>`.

## Things specific to the author's machine (change, or expect to change)

1. **Paths.** Every `C:\Users\<owner>` path was replaced with `$env:USERPROFILE` / `$env:APPDATA`. The scripts default to the npm global install of Claude Code. If yours lives elsewhere, find the native executable (`Get-Command claude`, then follow it to the `claude.exe` under `node_modules\@anthropic-ai\claude-code\bin\`) and pass that same path as `-ClaudePath` to BOTH `refresh-safety-receipt.ps1` and every `invoke-review.ps1` call, or edit the default on the first `[string]$ClaudePath =` line of each.
2. **Safety receipt (Codex side). You MUST redo this once.** `references/claude-cli-safety-receipt.json` ships as a placeholder (an all-zero SHA-256), and the async runner (`invoke-review.ps1 -Mode Start`) refuses to launch any binary the receipt has not pinned. Pin it to yours:

   ```powershell
   # $exe must be the ONE native executable the runner will launch. Change it if yours is elsewhere.
   $exe = Join-Path $env:APPDATA 'npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe'
   if (-not (Test-Path $exe)) { throw "claude.exe not found at $exe - set the variable to your real path" }
   $new = (Get-FileHash $exe -Algorithm SHA256).Hash
   $old = (Get-Content "$env:USERPROFILE\.codex\skills\claude-readonly-review\references\claude-cli-safety-receipt.json" | ConvertFrom-Json).executable_sha256
   & "$env:USERPROFILE\.codex\skills\claude-readonly-review\scripts\refresh-safety-receipt.ps1" -ConfirmSafetyReceiptRefresh -FromSha256 $old -ExpectedSha256 $new -ClaudePath $exe
   ```

   If `$exe` is not the npm default, also pass `-ClaudePath $exe` on every later `invoke-review.ps1` call (or change the script defaults) so the runner launches the same file the receipt pinned.

   It runs a live "can Claude really not use tools?" probe (costs about a cent) and rewrites the receipt. Repeat after every Claude Code upgrade. Until then the inline `git diff | claude ...` commands in the skill still work; only the async runner is gated.
3. **Model names.** The Claude reviewer is pinned to `claude-opus-5`; the Codex reviewer to `gpt-6-astra` at `model_reasoning_effort="high"`. Use whatever your subscriptions offer.
4. **Private notes.** `[[gotchas/...]]` and `decisions/...` links point at the author's personal knowledge base. Ignore or search-and-replace.
5. **`-c 'mcp_servers.paper.enabled=false'`** on every Codex call disables a design tool the author has configured. Harmless if you do not have it.

## Optional self-checks after install

```powershell
& "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1" -SelfTest
& "$env:USERPROFILE\.codex\skills\claude-readonly-review\scripts\test-orchestration-contract.ps1"
```

## Smallest possible first try (Claude side)

In a repo with a committed baseline and an uncommitted change (an untracked new file does NOT appear in `git diff`; commit it first, then edit it), from PowerShell:

```powershell
$cx = & "$env:USERPROFILE\.claude\skills\codex-readonly-review\scripts\resolve-codex.ps1"
$env:CODEX_API_KEY = $null
if (-not (git diff)) { throw "git diff is empty; commit a baseline, then change a tracked file" }
git diff | & $cx exec "Text-only review: review only the diff in the <stdin> block. Do NOT edit files, run commands, read files, or browse. Return findings by severity, then end with one line: APPROVED / APPROVED WITH CHANGES / CHANGES REQUIRED." -s read-only --skip-git-repo-check --disable plugins --disable shell_snapshot --ephemeral -m gpt-6-astra -c 'model_reasoning_effort="high"' -c 'mcp_servers={}'
```

`-s read-only` is a filesystem sandbox (Codex can still read files and run harmless commands, which is why the prompt forbids it); `-c 'mcp_servers={}'` turns off every MCP plug-in for the run. The skill's own templates disable only the author's Paper plug-in; `mcp_servers={}` is the stricter choice for a first run on an unknown machine.
