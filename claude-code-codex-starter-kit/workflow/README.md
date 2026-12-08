# workflow/: the rest of the author's setup

Everything here is optional and independent of the review skills. The guide's Part three (Chapters 14 to 20) explains each piece; `PROMPT-project-setup.md`, `PROMPT-gstack-qa.md` and `PROMPT-github-backup.md` at the zip root have Claude install them for you.

| Path | What it is | Who wrote it |
| --- | --- | --- |
| `skills/session-end/SKILL.md` | the end-of-session ritual: session note, STATE/TASKS update within budget, scoped commit, brain sync, handoff prompt | the author |
| `claude-md-session-rituals.md` | the block for your user-wide `~/.claude/CLAUDE.md`: hard rules, plan-review-build-review rhythm, session startup and end rituals, notes conventions, brain habits | the author |
| `templates/CLAUDE.md-project-template.md` | a project `CLAUDE.md` skeleton: start-here pointers, notes config, never-rules, risk map, branch/PR, versions, tests | the author |
| `templates/STATE.md`, `TASKS.md`, `CODEX_GUARDRAILS.md`, `backlog.md` | the control folder for one project's notes | the author |
| `templates/qa-project-wrapper-SKILL.md` | a project-scoped QA skill that loads context and delegates to gstack's `/qa-only` | the author (pattern); gstack does the browser work |
| `scripts/claim_version.ps1`, `version_helpers.ps1`, `check_version_unique.ps1` | four-part version claiming and uniqueness checking against the GitHub remote and open PRs | the author |
| `scripts/check_control_hygiene.ps1` | line budgets and structure checks for the control files | the author |

Not included, installed from upstream: **gstack** (Garry Tan, MIT), which provides `/qa`, `/qa-only`, `/review`, `/ship`, the `/plan-*-review` skills and more. See `ATTRIBUTION.md`.

Scripts are PowerShell 7 (`pwsh`), which runs on Windows and macOS (`brew install powershell` on a Mac). The version scripts need `git` and the GitHub CLI `gh`, signed in, because uniqueness is checked against the remote and every open PR. They assume a single-owner private repository with no fork pull requests and unique branch names (open PRs are matched by branch name).
