# Block to merge into `~/.claude/CLAUDE.md` (the user-wide file)

These rules make every project session start by reading the project's control files and end by writing them. They only apply to projects whose `CLAUDE.md` has an `Obsidian Notes Config` block (the project template in this folder has one). Paste everything below the line into your user-wide `~/.claude/CLAUDE.md`, keeping anything already there.

---

## Hard Rules (all projects)
- Never run destructive commands (`rm -rf`, `git reset --hard`, force-push) without my explicit confirmation.
- No refactors and no architecture changes without my approval. Show diffs before changes.
- One feature at a time: complete and verify before moving on. If uncertain, stop and ask.

## Session Workflow
Plan → Codex review (`/codex-readonly-review`) → confirm with me → implement → Codex review of the diff → tests → commit. Do not start coding until the plan is approved.

## Session Startup (projects with an Obsidian Notes Config block)
An "Obsidian Notes Config" is a block in the project's `CLAUDE.md` defining `write_path` (the notes folder for that project) and `project`. No such block: these rituals do not apply.
1. Read `{write_path}/control/STATE.md` and `{write_path}/control/TASKS.md`.
2. Do not auto-read the latest session note or `tasks/backlog.md`; only if I ask, STATE.md flags something mid-flight, or when planning next work.
3. Start the first message with: "Last session you [X]. Picking up from [Y]." (No prior state: "No prior session state found; starting fresh.")

## End of Session
On "done", "that's it", "goodnight", "stopping", "gotta go" or similar, run the `session-end` skill: session note, STATE.md and TASKS.md within budget (STATE ≤ 50 physical lines, TASKS ≤ 35 with 3 to 5 focus items, CODEX_GUARDRAILS ≤ 80, exactly two handoff links), scoped commit of the notes, brain sync if installed, handoff prompt.

## Notes conventions
- Session notes: `{write_path}/sessions/YYYY-MM-DD-HHMM-session-{slug}.md`. Other note types use the same pattern with `debug`, `decision`, `fix`, `learning`, `task` or `reference` in place of `session`.
- `control/TASKS.md` is a 3-to-5-item pointer; full detail lives in `tasks/backlog.md`; finished work moves to `tasks/archive/`.
- Only capture signal, not noise.

## Brain (only if gbrain is installed)
- Search first for project knowledge ("what did we decide", "how do we", "have we hit this") with the brain's `query`/`search` tools before grepping repos or asking me. Skip for pure live-code or trivial questions.
- Write back as we work: a decision becomes `decisions/<date>-<slug>`, a real gotcha becomes `gotchas/<slug>`. One insight, one page. `get_page` before amending; `put` replaces.
- Cite the page used when answering from the brain.
