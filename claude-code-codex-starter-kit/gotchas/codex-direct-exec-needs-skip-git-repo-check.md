---
type: gotcha
title: >-
  A direct codex.exe exec refuses to start outside a trusted git repo without
  --skip-git-repo-check
created: '2026-10-11T00:00:00.000Z'
updated: 2026-10-11T13:00
validate: false
ingested_at: '2026-10-11T16:42:03.665Z'
source_kind: put_page
ingested_via: put_page
tags:
  - agent-tooling
  - codex
  - windows
---

# A direct `codex.exe exec` needs `--skip-git-repo-check` outside a git repo

**Symptom:** a Codex review run from PowerShell exits 1 with empty stdout; the only stderr line is "Not inside a trusted directory and --skip-git-repo-check was not specified." Easy to misread as an auth or binary problem.

**Cause:** `codex exec` insists on a trusted git repo as its working directory. The Git Bash shim `a personal `codex` shim` injects `--skip-git-repo-check` for `exec`, which hid the problem; the `codex-readonly-review` skill's PowerShell template (the preferred path) never had the flag. Sessions that worked were adding it by hand.

**Fix:** keep `--skip-git-repo-check` in every direct-binary review call. Text-only packet reviews need no repo context. Fixed in the skill template 2026-10-11, found by running the template extracted verbatim from the installed SKILL.md from a non-repo folder (BlogPosts). Lesson: test a skill's command template by extracting it from the file, not by retyping it; a retyped command carries your habits, not the file's defects.

Related: [[decisions/2026-09-27-codex-reviews-gpt-6-astra-high]] . Hub: [[tools/agent-tooling]]
