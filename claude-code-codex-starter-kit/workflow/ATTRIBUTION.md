# Attribution for the workflow pieces

**gstack** (https://github.com/garrytan/gstack, MIT license) is Garry Tan's skill pack for Claude Code. `/qa`, `/qa-only`, `/review`, `/ship`, `/plan-ceo-review`, `/plan-eng-review`, `/investigate`, `/retro` and the browser tooling they use are his. Nothing of gstack is copied into this zip; `PROMPT-gstack-qa.md` installs it from his repository with his own install command.

Several of the author's skills began as spin-offs of gstack skills or sit on top of them; the guide's Chapter 21 describes the lineage and where they diverged.

**The author's pieces** (this `workflow/` folder): the `session-end` skill, the session startup and end rituals for `~/.claude/CLAUDE.md`, the project `CLAUDE.md` template, the control-folder templates and their line budgets, the hygiene check, and the version scripts. They grew out of the author's own projects; the version scripts were adapted from the author's earlier project template.

**The project QA wrapper** is the author's pattern (load project context, then delegate to `/qa-only`); the actual testing is gstack's.

**gbrain** (the brain) is attributed separately in `../gbrain/ATTRIBUTION.md`.
