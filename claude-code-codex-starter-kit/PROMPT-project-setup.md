# Paste this into Claude Code to give a project its home (notes folder, control files, rituals)

Optional. Do this once per project, new or existing. Read Chapters 16 and 17 of the guide first so you know what the folders are for. Open Claude Code in the project's code folder (or in a new empty folder for a new project) before pasting. The zip's `workflow/` folder must be reachable; tell Claude where you unzipped it if it is not next to the project.

---

Set up the author's project structure for this project, using the templates and skill in the `workflow/` folder of the zip at [path to the unzipped claude-code-codex-starter-kit folder]. Work step by step, show me each file before writing it, and explain each step in a sentence or two. I am not very technical. Never overwrite a file that already exists without showing me the difference and asking.

## Step 1: find out what exists

Report: is this folder a git repository; does it have a `CLAUDE.md`; do I already have a notes folder anywhere (ask me; if not, propose `~/notes` and ask); is `~/.claude/skills/session-end/` already installed; does `~/.claude/CLAUDE.md` exist and what is in it (summarize, do not print secrets). Ask me for the project's short name (lowercase, hyphens).

## Step 2: the notes folder for this project

Create `<notes>/projects/<project>/` with `control/`, `sessions/`, `tasks/archive/` and `reference/`. Fill `control/STATE.md`, `control/TASKS.md`, `control/CODEX_GUARDRAILS.md` and `tasks/backlog.md` from `workflow/templates/`, replacing the placeholders with what you can see in this project and asking me for the rest. For the "Never" rules, ask me these questions and write my answers down verbatim: does this project touch money, other people's data, or anything that runs unattended? What must only I ever do (sign-ins, codes, consents)? Is there a production system that must not be touched by mistake? Keep STATE.md at most 50 physical lines, TASKS.md at most 35 with 3 to 5 focus items, and CODEX_GUARDRAILS.md at most 80; if there is no real focus yet, write the three first steps of the project.

## Step 3: the project CLAUDE.md

Create or extend `CLAUDE.md` in the code folder from `workflow/templates/CLAUDE.md-project-template.md`. Fill the `Obsidian Notes Config` block with the real paths (the folder need not be Obsidian). Fill the risk map and the test commands from what the project actually has; where it has nothing yet, write "none yet" rather than inventing. Keep it at most 150 physical lines.

## Step 4: the session-end skill and the user-wide rules

1. Copy `workflow/skills/session-end/` to `~/.claude/skills/session-end/` (ask before replacing an existing one).
2. Merge the block in `workflow/claude-md-session-rituals.md` into `~/.claude/CLAUDE.md`, the user-wide file (create it if missing; keep everything already there; show me the result). If a rule in it conflicts with something already in that file, tell me and let me choose.
3. Copy `workflow/scripts/check_control_hygiene.ps1` into the project's `scripts/` folder and run it with `-NotesRoot <notes>/projects/<project>`; fix anything it reports. Tell me it needs PowerShell 7 (`pwsh`); on a Mac, `brew install powershell`.

## Step 5: versions (only if the project is on GitHub, or will be after the GitHub prompt)

Ask me whether I want version tracking. If yes: copy `claim_version.ps1`, `version_helpers.ps1` and `check_version_unique.ps1` from `workflow/scripts/` into `scripts/`, create `VERSION` with `0.1.0.0` (or `1.0.0.0` if the project is already live) and a `CHANGELOG.md` with an `## [Unreleased]` heading followed by a filled entry for that version (`## [0.1.0.0] - <today>` with one bullet, "Initial version"), because the uniqueness check expects the current version to have a real entry; explain the four parts in two sentences. Do not run `claim_version.ps1` now; it needs the GitHub remote and the `gh` CLI, and it is run when a change is about to become a pull request. If no: skip and remove the version section from `CLAUDE.md`.

## Step 6: first session note, and prove the loop

Write the first session note to `sessions/` describing what was set up today (use the session-end skill's format), update the handoff links in STATE.md (Latest = this note; Prior = `[[none-yet]]`, the one placeholder the hygiene check accepts, replaced by a real note at the second session). If the notes folder is a git repository, commit only the files you wrote: `git add -- <those paths>` (new files are untracked until staged), then `git commit -m "..." -- <those paths>`, so anything already staged there is left alone. Run the hygiene check once more. Then tell me how the next session will start ("Last session you..."), and that saying "done" runs the ritual.

Do not install the brain here; that is a separate prompt. Do not push anything.
