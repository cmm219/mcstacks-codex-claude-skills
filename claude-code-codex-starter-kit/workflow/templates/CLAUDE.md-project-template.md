# <Project name>

One paragraph: what this project is, who uses it, where it runs, and whether real people depend on it (if yes: "treat it as production").

## Start Here

Read authoritative state from the notes folder at session start (the repo has no copy):

- `<vault_path>/projects/<project-name>/control/STATE.md`
- `<vault_path>/projects/<project-name>/control/TASKS.md`
- `<vault_path>/projects/<project-name>/control/CODEX_GUARDRAILS.md`

## Obsidian Notes Config

project: <project-name> vault_path: <absolute path of your notes folder, for example C:/Users/<you>/notes or /Users/<you>/notes> write_path: <vault_path>/projects/<project-name> state_file: control/STATE.md tasks_file: control/TASKS.md

(The folder does not have to be an Obsidian vault; any folder of markdown works. The name is kept because the session-end skill looks for this block.)

## Never (complete rules; STATE.md repeats them)

- You type every password, passphrase, code and CAPTCHA for your own sign-ins; nothing automates them and nothing stores your account passwords.
- Credentials the project itself needs (a test account for QA, an API token, the brain's database config) live only in files you created, locked to your user, outside the repository, in the places this file names. Never in chat, never in the repository, never in logs, PR bodies or screenshots. Never use a token pasted into chat: revoke it and make a new one.
- Approved credential files for this project: <list each path, or "none">.
- <project-specific rules about money, other people's data, production, destructive commands>

## Risk Map (classify first)

- HIGH: <files and actions that touch money, other people's data, auth, deploys, migrations>. Own PR, full checks at the frozen commit, Codex review.
- MEDIUM: features off those paths; any test weakening.
- LOW: docs, wording, additive tests.

## Branch / PR

- `git fetch origin`, then `git switch -c claude/<slug> origin/main`. Never branch from local `main`.
- Stage only in-scope files; never `git add -A`.
- Before merging: `/codex-readonly-review` on the diff, tests pass at the PR head, and (if version tracking is installed) `pwsh scripts/check_version_unique.ps1 -Sha <PR head commit>` exits 0.
- After merge: `git switch main`, `git pull --ff-only`, delete the remote branch, `git fetch --prune`.

## Version Discipline

Four parts, `major.minor.patch.micro`. Every PR except an all-`.md` one claims a version before opening, never by hand:

```powershell
pwsh scripts/claim_version.ps1 -Type micro -Slug "<what changed>"
```

The version appears in `VERSION`, `CHANGELOG.md` and the PR body.

## Tests

```powershell
<the command that runs the fast tests>
<the command that runs the full ship check on the committed HEAD>
```

- Merge and deploy need the ship check to pass at the exact commit. A failure is never relabeled as known.
- Every bug fix adds or updates a test.

## Working Notes

- <machine quirks, which shell to use, what needs Linux, and so on>
- Codex reviews via `/codex-readonly-review`: plans before building, diffs after.
