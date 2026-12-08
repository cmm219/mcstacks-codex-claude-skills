# Paste this into Claude Code to put a project on GitHub (private) and keep it there

Optional. Read Chapter 19 of the guide first. Open Claude Code in the project's folder before pasting. You need a GitHub account (free); create it in your browser first if you do not have one.

---

Put this project on GitHub as a private repository and set up the habits that keep it there. Work step by step, show me each command before running it, explain in a sentence or two, and stop whenever a sign-in or a decision is mine. I am not very technical.

## Ground rules

- Private repository. Nothing public without my explicit OK.
- Secrets never go in. Before anything is pushed, do three checks and show me the results: (1) the working folder: files that could hold passwords, tokens, keys or connection strings (`.env`, `*.json` with "token" or "key" in them, credential files, `config` with a password); add them to `.gitignore` or move them outside the folder, telling me which; (2) the index and tracked files (`git ls-files`, `git diff --cached`): a file that is already tracked is NOT protected by adding it to `.gitignore`; it must be removed from tracking first; (3) existing history, if the folder already has commits (`git log -p` searched for the same patterns). If a secret is found anywhere in (2) or (3): STOP before pushing, tell me which secret and where, and explain that it must be revoked and replaced regardless of what happens to the history. Any history rewrite is a separate decision I make explicitly; never do it on your own.
- Sign-in happens in my browser through `gh auth login`; I click Authorize. Never ask me for a token in chat.

## Step 1: tools

Check `git --version` and `gh --version`. If `gh` is missing, tell me how to install it (GitHub's install page for my operating system; on Windows `winget install GitHub.cli`, on Mac `brew install gh`) and wait. Then run `gh auth login`, choose GitHub.com and HTTPS, and let me finish in the browser. Confirm with `gh auth status` without printing tokens.

## Step 2: the repository

First inspect what exists: is this already a git repository; does it have a remote (`git remote -v`); does that remote already exist on GitHub and is it private (`gh repo view`); what is the default branch. If a remote already exists, show me and ask whether to keep it; do not create a second repository or change the remote without my OK. If the default branch is not `main`, ask whether to keep the existing name and adjust the habits in Step 3 to match.

If this folder is not a git repository, run `git init` with `main` as the default branch. Write a `.gitignore` for this project's language and for the secret files from the ground rules. Set my git name and email if unset (ask me; use the GitHub no-reply address if I prefer). Make the first commit, staging files explicitly (never `git add -A`; list what you are staging). Only after the three secret checks from the ground rules pass, create the private repository with `gh repo create <name> --private --source . --push` (or push to the existing remote I chose) and show me its URL and that it says Private.

## Step 3: the habits

Explain in five lines, then write them into `CLAUDE.md` if the project has one (the author's template already has a Branch / PR section; fill it rather than duplicating): branch from the remote main with a prefix (`claude/<short-name>`), stage only in-scope files, open a pull request with `gh pr create`, have `/codex-readonly-review` review it before merging, merge, then switch to main, pull, and delete the branch. If version tracking is installed (`scripts/claim_version.ps1`), mention that every non-docs pull request claims a version first, and that before merging, `pwsh scripts/check_version_unique.ps1 -Sha <the PR's head commit>` must exit 0.

## Step 4: the notes folder too (optional)

Ask whether my notes folder should also be a private repository for backup. If yes, do the same for it, with one difference: the session-end skill will commit only its own files there, and nothing is ever pushed unless I ask. If the notes folder is already synced another way (Obsidian Sync, iCloud, Dropbox), say that a git repository on top is fine but optional.

## Step 5: prove it

Make a one-line change on a branch, open a pull request, show me it on GitHub, run the version check against the PR head if version tracking is installed (it must exit 0; a one-line `.md` change is exempt from bumping), then merge it and clean up, narrating each step so I see the whole loop once. Finish with a four-line cheat sheet.
