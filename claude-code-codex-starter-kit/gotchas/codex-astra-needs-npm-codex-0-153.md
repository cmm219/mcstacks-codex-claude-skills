---
type: concept
title: >-
  gpt-6-astra needs codex-cli 0.153.4 (npm), and its Windows read-only sandbox
  cannot read files
created: '2026-09-14T00:00:00.000Z'
updated: '2026-09-14T00:00:00.000Z'
validate: false
tags:
  - agent-tooling
  - codex
  - gotcha
---

# gpt-6-astra needs codex-cli 0.153.4 (npm); its Windows sandbox cannot read files

Two stacked gotchas hit on 2026-09-14 while running an Astra plan gate.

## 1. Model needs the npm build

`codex exec -m gpt-6-astra` returns HTTP 400 "The 'gpt-6-astra' model requires a newer version of Codex" on both `~/.codex/packages/standalone/current/bin/codex.exe` and `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe` (both codex-cli 0.144.3). The `codex-readonly-review` skill hardcodes the standalone path, so an Astra review launched per the skill fails with empty stdout and the error only in stderr.

**Fix:** `node %APPDATA%\npm\node_modules\@openai\codex\bin\codex.js exec ...` (codex-cli 0.153.4) with the same flags. `gpt-5.6-terra` still works on the standalone binary.

## 2. On 0.153.4, `-s read-only` cannot spawn its shell on Windows

> **Superseded; do not use the fix below (note added for this zip).** The
> `--dangerously-bypass-approvals-and-sandbox` workaround removes the sandbox entirely. A scratch
> working directory is not isolation: the process can still reach the real repository and any
> file the user can. The skills in this zip replaced it with the packet route: copy what the
> reviewer needs into the review packet and keep `-s read-only` (see "Put all context in the
> packet" in the Claude-side SKILL.md). The text is kept as history only.

Every tool call fails with `exec_command failed: CreateProcessAsUserW failed: -1073283067` (pwsh under the restricted sandbox user). Codex then reviews the packet text only and marks all repository claims "unverified". `-s workspace-write` uses the same spawner.

**Fix (the safety boundary moves from the sandbox to the filesystem):** copy the files the reviewer needs into a scratch snapshot (exclude `Data*/`, `__pycache__`, secrets; grep the copy for keys), run with `-C <snapshot> --dangerously-bypass-approvals-and-sandbox --skip-git-repo-check`, keep the "do NOT edit" prompt clause, and never point `-C` at the live repo in that mode. Worst case Codex edits a throwaway copy. Verify afterwards with `git status` on the real repo.

Hub: [[tools/agent-tooling]]
