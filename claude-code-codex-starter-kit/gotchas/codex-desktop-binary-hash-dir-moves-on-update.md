---
type: gotcha
title: >-
  The Codex desktop app's codex.exe can move to a new hash folder when the app
  updates
created: '2026-10-08T00:00:00.000Z'
updated: '2026-10-08T17:00:00.000Z'
validate: false
tags:
  - agent-tooling
  - codex
  - windows
---

# The Codex desktop binary's folder can move on app updates

**Symptom:** a Codex review that worked minutes earlier fails at once with PowerShell's "The term '…\Codex\bin\<hash>\codex.exe' is not recognized". No stdout and no stderr log appear, because the call never started.

**Cause:** the `gpt-6-astra` reviews run through the Codex desktop app's own CLI at `%LOCALAPPDATA%\OpenAI\Codex\bin\<hash>\codex.exe`. The standalone 0.144.3 CLI rejects astra. The app can replace that hash folder when it updates itself, even in the middle of a session (observed once so far): on 2026-10-08, `5ea220ae823df3d7` disappeared and `9691020b546a15b2` (codex-cli 0.162.0-alpha.2) took its place. A copy of `codex.exe` also sits directly in `bin\`, but it is not necessarily the current build.

**Fix:** resolve the path fresh before each review run instead of hard-coding it:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\OpenAI\Codex\bin" -Recurse -Filter codex.exe |
  Sort-Object LastWriteTime -Descending | Select-Object FullName, LastWriteTime
```

Pick the newest `bin\<hash>\codex.exe`, run `--version`, and confirm `model: gpt-6-astra` and the intended `reasoning effort` in stderr afterwards. Keep `$env:CODEX_API_KEY=$null` first.

Related: [[gotchas/codex-astra-needs-npm-codex-0-153]] (the older npm route). Hub: [[tools/agent-tooling]]
