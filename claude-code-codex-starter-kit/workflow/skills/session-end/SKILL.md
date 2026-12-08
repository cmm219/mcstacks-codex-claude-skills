---
name: session-end
description: End-of-session ritual. Write a session note to the project's notes folder, update control/STATE.md and control/TASKS.md within their line budgets, commit only those files, sync the brain if one is installed, and print a paste-ready handoff prompt. Invoke when the user says "done", "that's it", "goodnight", "stopping", "gotta go", or similar.
---

You are running the end-of-session ritual. Follow every step in order. Do not skip steps.

## Discipline (applies to every step)

1. Never read a large notes file just to append to it; append on the known path. Captures stay short: 150 to 250 words of signal.
2. Count the `## Current Focus` bullets in TASKS.md (budget 3 to 5) BEFORE editing so the hygiene check passes on the first run.
3. Report sync outcomes truthfully. A failed sync is not indexed knowledge; re-run a failed sync before saying "synced".

## Step 1: determine project context

Read the active project's `CLAUDE.md` for the `Obsidian Notes Config` block: `write_path` (the folder for this project's notes; any folder of markdown counts, Obsidian is optional) and `project`. If no `CLAUDE.md` with `write_path` is in scope, ask the user which project this session was for before continuing.

## Step 1.5: reflect on operational learnings

Scan this session for genuine operational learnings: durable quirks that save five or more minutes next time (build order, path quirks, auth gotchas, missing flags, API-shape surprises, OS-specific traps). Skip noise (network blips, one-off errors, obvious facts). If none, that is fine; do not invent any. If the brain (gbrain) is installed, each learning that would help in another project also becomes a `gotchas/<slug>` page there (one insight per page, 150 to 250 words, `get_page` first if amending because `put` replaces).

## Step 2: write the session note

Write to `{write_path}/sessions/` as `YYYY-MM-DD-HHMM-session-{slug}.md` (local time; slug = two to four words for the main work).

Frontmatter:
```yaml
---
type: session
project: {project}
status: done
created: {ISO local datetime}
updated: {ISO local datetime}
session_start: {ISO local datetime; best estimate if unknown}
session_end: {ISO local datetime}
tags: [session, {project}]
---
```

Body (signal only):
- **Cliff Notes**: 3 to 5 bullets, the most important things that happened
- **What We Built / Fixed**: concrete deliverables, file paths, PR numbers
- **Decisions Made**: non-obvious choices and the reason
- **Learnings**: from Step 1.5 (omit the section if none)
- **Resume Here**: exactly where to pick up (one sentence)
- **Open Items**: unresolved or deferred, as tasks
- **Next Session Should**: numbered 1 to 3

Tasks use this format (works as plain text and in Obsidian): `- [ ] Task 📅 YYYY-MM-DD ⏫ #project` (⏫ high, 🔼 medium, 🔽 low; add 🚫 if blocked).

## Step 3: update STATE.md

File: `{write_path}/control/STATE.md`. Rewrite whichever current-state bullets changed (it has no single status line). Under `## Handoffs`, the new note becomes `- Latest: [[...]]`, the old Latest becomes `- Prior: [[...]]`, the old Prior is dropped. Exactly two links, nothing else in that section. Never add a "Recent Notes" list; control files point to history, they do not hold it.

## Step 4: update TASKS.md

File: `{write_path}/control/TASKS.md`. Change `## Current Focus` only if task state actually changed. Keep 3 to 5 items. Finished detail goes to `{write_path}/tasks/archive/<YYYY-MM>-done.md`; open detail stays in `{write_path}/tasks/backlog.md`. Do not promote cleanup, stale bugs or nice-to-haves into focus unless the user asked or it blocks a focused item.

## Step 4.5: budget check

Both control files load into every future session, so they are a context budget, not a log. `STATE.md` is at most 50 physical lines and `TASKS.md` at most 35, blanks and frontmatter included (count with `(Get-Content <file>).Count` in PowerShell or `wc -l` elsewhere). Over budget: move settled material to `{write_path}/reference/<topic>.md` and leave one link; never trim a damage-causing guardrail to a pointer. If the repo has `scripts/check_control_hygiene.ps1`, run it and fix anything it reports before continuing.

## Step 5: commit the notes

If the notes folder is a git repository: list the files this ritual wrote or modified in Steps 2 to 4.5 (the session note, STATE.md, TASKS.md, any backlog/archive file touched, and any `reference/` file created by the budget step, so no link points at an uncommitted file). Check `git diff --cached --name-only`; if anything unrelated is already staged, leave it staged and do not sweep it in. Stage exactly the listed paths with `git add -- <those paths>` (new files such as the session note are untracked until staged), then commit only those paths with `git commit -m "session: {project} {YYYY-MM-DD}: {one-line summary}" -- <those paths>`, which commits exactly those files and leaves other staged work as it was. Never `git add .` or `git add -A` there. Do not push unless the user asks. If it is not a git repository, skip this step and say so.

## Step 6: sync the brain (only if installed, and only on the syncing machine)

Sync only if ALL of these hold: `gbrain --version` works, `gbrain doctor` is healthy, and the marker file `~/.gbrain/SYNC_MACHINE` exists. The marker is created by the brain setup prompt on exactly one machine; any machine without it must skip this step and say "brain sync skipped: not the syncing machine", because a sync from a machine that did not register the source folders would treat every page as deleted. When all three hold, run `gbrain sync --all --no-pull` so the new note and control files become searchable. If it fails, re-run once; do not claim "synced" on a failed run. After a successful sync, start `gbrain embed --stale` in the background and report it as launched, not finished. If gbrain is not installed, skip this step silently. One more note: when you REVISE a note that was already synced, bump its `updated:` frontmatter or the sync keeps serving the old copy.

## Step 7: handoff prompt

Print a paste-ready prompt for the next session:

```
Picking up {project}. Last session: {one-sentence summary}.
Resume here: {exact resume point from the note}.
Branch: {current git branch, if the project is a repo}.
Open items: {bullets from the note}.
```

## Step 8: confirm

Tell the user: "Session notes written to {filename}" and whether the brain sync ran.
