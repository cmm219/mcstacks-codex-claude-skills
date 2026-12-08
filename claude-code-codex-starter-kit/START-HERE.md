# Start here

You only need to know how to type a message to an AI assistant to use everything in this zip. Every step below is either "read this short thing" or "paste this prompt into Claude Code and click what it tells you to click". Do the steps in order. Steps 5 to 9 are optional; Steps 7 to 9 are the author's day-to-day working setup and are worth doing once you have a project you care about.

## What is in the zip, in reading order

| Read / use | What it is | When |
| --- | --- | --- |
| `START-HERE.md` | this file: the order of operations and every prompt you will paste | now |
| `GUIDE-for-friend.md` | twenty-one short chapters: what a skill is, why context and tokens matter, how the two-assistant review works, then the optional memory piece | Chapters 1 to 4 before Step 3; the rest when curious |
| `PROMPT-for-friend-to-paste.md` | the install prompt for the two review skills | Step 3 |
| `PROMPT-context-lean.md` | optional prompt: hide skills you never use so they stop costing context | Step 5 |
| `gbrain/PROMPT-gbrain-setup.md` | optional prompt: give the assistants a memory (the brain) | Step 6 |
| `PROMPT-project-setup.md` | optional prompt: give a project its notes folder, control files, session-end ritual and version scripts | Step 7 |
| `PROMPT-github-backup.md` | optional prompt: put a project on GitHub, private, with the branch and pull-request habits | Step 8 |
| `PROMPT-gstack-qa.md` | optional prompt: install Garry Tan's gstack for browser QA and build a QA wrapper for one project | Step 9 |
| `workflow/` | the author's session-end skill, templates and scripts that those prompts install; see its README | Steps 7 to 9 |
| `README-for-friend.md` | manual install notes; Claude reads it for you during Step 3 | reference |
| `gotchas/` | the author's notes on real problems hit with these tools | when something breaks |
| `windows/`, `mac/` | the skill files themselves; Claude copies them into place in Step 3 | never by hand |

## Two ideas to hold onto (two minutes)

**A skill** is a folder with one plain-English instruction file in it. It teaches the assistant one procedure: what to check, in what order, what never to do. You install it by copying the folder into a hidden folder in your home directory; you use it by typing a slash and its name, for example `/codex-readonly-review`. Chapter 2 of the guide says this in a page.

**Context** is the assistant's working memory for the current conversation. Everything it reads goes in, it has a fixed size, and your subscription pays for it on every message. The assistants keep only a one-line description of each installed skill in context; the full instructions load only while that skill is running. Chapter 3 of the guide explains why this matters and what it costs. Keep both ideas in mind and the rest of the zip makes sense.

## Step 0. Install Claude Code and sign in (you do this part yourself)

You need Claude Code before you can paste anything into it. Codex comes later; the Step 3 prompt installs it for you.

1. Install **Node.js LTS** from https://nodejs.org (the "LTS" button). Codex needs it, and the Windows skill scripts assume Claude Code was installed through it too.
2. Install **Claude Code** following Anthropic's setup page (https://code.claude.com/docs/en/setup; search "Claude Code setup" if that link has moved). Any install route on that page works; the Step 3 prompt finds where it landed.
3. Open a terminal (Windows: search "PowerShell"; Mac: search "Terminal"), type `claude` and press Enter. The first run asks you to sign in. Choose the option for a **Claude subscription account** (Pro or Max), not the API or Console option. A browser tab opens; sign in there and click Allow. Never type a password or key into the terminal.
4. Type `/exit` to leave.

If anything in Step 0 fails, paste the error message into the Claude app or website and ask what to do; that is a fine use of it. Before pasting any output anywhere, delete anything that looks like a key, token or password (long random strings, or web addresses containing one).

## Step 1. Read Chapters 1 to 4 of the guide (fifteen minutes)

They explain what you are about to install and why. Nothing after this step assumes more.

## Step 2. Open Claude Code inside the unzipped folder

Unzip `claude-code-codex-starter-kit.zip` (Downloads is fine). Then open a terminal *in that folder* so Claude can read the files:

- **Windows:** open the unzipped folder in File Explorer, right-click an empty spot inside it, choose "Open in Terminal", then type `claude` and press Enter.
- **Mac:** open Terminal, type `cd ` (with a space), drag the unzipped folder from Finder into the Terminal window, press Enter, then type `claude` and press Enter.

You are in the right place when Claude Code's banner shows a path ending in `claude-code-codex-starter-kit`.

## Step 3. Paste the install prompt

Open `PROMPT-for-friend-to-paste.md` in any text editor, copy everything below its horizontal line, paste it into Claude Code, press Enter.

What will happen, in order: Claude checks what you have installed; installs the Codex CLI if it is missing and runs `codex login`, which opens a browser tab where you sign in with your ChatGPT account and click Allow; copies the two skill folders into place; does the one-time machine-specific steps for your operating system; and runs a tiny test review. It stops and asks whenever a decision is yours.

What you will be asked to do yourself: finish sign-ins in the browser, say yes or no to a few clearly explained choices, and (Windows) approve a one-cent probe that pins the Claude program the reviewer is allowed to launch.

Success looks like: Claude shows you Codex's one-line verdict on the test review (APPROVED or a variant) and a "tokens used" figure, then gives you a five-line cheat sheet.

If your ChatGPT plan turns out not to include Codex, Claude will say so and install the files anyway so they are ready; the Claude-side setup still finishes.

## Step 4. Use it

Work in Claude Code as you normally would. When you want a second opinion, paste one of these:

```
Use /codex-readonly-review on my current uncommitted changes. Loop until it says APPROVED: fix the findings you agree with, push back with evidence on the ones you don't, and tell me the token count after each round.
```

```
Before we build anything, use /codex-readonly-review on this plan and tell me what it would change: [paste your plan here]
```

In Codex, the mirror image is `$claude-readonly-review` followed by the same kind of request.

Two habits worth keeping: let the loop run without approving every fix (the skill stops for real decisions on its own), and glance at the token count. The author's rough figures: a text-only review of a small change usually lands somewhere between a few thousand and fifteen thousand tokens; well above that on something small is the sign to ask Claude whether the inspector read files or ran commands instead of reviewing the packet, which the skill treats as a problem to fix, not a cost to accept.

## Step 5 (optional). Keep the context lean by hiding skills you never use

Over time you will collect skills: ones you write, ones friends send, ones that come with tools you install. Each one costs a little context every session just by being listed. Claude Code has a setting that hides a skill from the startup list while keeping it usable. Chapter 3 of the guide has the details and the two traps.

When you have more than a handful of skills, paste `PROMPT-context-lean.md` into Claude Code. It has Claude list what is installed, propose what to hide, show you the exact settings change before making it, back up the file, and remind you the change applies in the next session. The two review skills from this zip stay visible.

## Step 6 (optional, bigger). Give the assistants a memory

Read Chapters 11 to 13 of the guide first; they explain the brain, what it costs (one small pay-per-use key for search indexing, the only API key in this whole zip) and what you are agreeing to. Read Chapter 20 too before deciding: it compares the brain's local and hosted modes with a no-database option (a structured notes folder, which Step 7 builds anyway). If you want the brain, paste `gbrain/PROMPT-gbrain-setup.md` into Claude Code. Budget an hour the first time.

## Step 7 (optional). Give a project its home, and end sessions properly

Read Chapters 14, 16 and 17 of the guide: the plan-review-build-review rhythm, the notes folder with its three control files, and the session-end ritual. Then open Claude Code in a project's folder and paste `PROMPT-project-setup.md`. It builds the notes folder from templates, writes the project's `CLAUDE.md`, installs the `session-end` skill and the user-wide rules, and optionally adds the version scripts (Chapter 18). From then on, every session starts with "Last session you..." and ends when you say "done".

## Step 8 (optional). Put the project on GitHub

Read Chapter 19. Create a free GitHub account in your browser if you do not have one, then paste `PROMPT-github-backup.md` in the project's folder. Private repository, secrets kept out, and the branch and pull-request loop demonstrated once end to end. The version scripts from Step 7 need this.

## Step 9 (optional). QA with a real browser

Read Chapter 15. For a project with a web interface, paste `PROMPT-gstack-qa.md` in its folder. It installs gstack from Garry Tan's repository, hides the skills you will not use, and builds a small QA wrapper that knows your app's address, test account and production rule before the first click.

## When something breaks

First, look at the output you are about to paste and delete anything that looks like a key, token or password: long random strings, cookies, and web addresses that contain one. If you are not sure, do not paste it; use the second form below, which has Claude redact the file before anything reads it. Then use one of these:

```
This failed while following the zip's instructions. Here is the output with anything secret removed: [paste]. Check the zip's gotchas/INDEX.md for a matching note before guessing, tell me the cause in one sentence, and show me the fix before applying it. Never quote a secret value back to me.
```

```
Something failed and the log may contain secrets, so I am not pasting it, and you must not read the raw file either. The log is at [path]. Write a short script that copies it with every token, key, cookie, password and credential-bearing web address replaced by [REDACTED], run the script, show me the redacted copy, and work only from that. Then tell me the cause in one sentence and show me the fix before applying it.
```

```
Codex says it is not logged in. Run `codex login status` and tell me what it reports without printing any credential values. If I need to sign in again, run `codex login` and I will finish it in the browser.
```

Two things to remember: on Windows, after Claude Code updates itself, the safety-receipt step from Step 3 has to be redone (ask Claude to "re-run the safety receipt refresh from the README"); and never let either assistant talk you into an API key for itself. The guide's Chapter 7 says why.

## Prompt cheat sheet (everything above, in one place)

| Want | Paste into Claude Code |
| --- | --- |
| Install the review skills | contents of `PROMPT-for-friend-to-paste.md` (Step 3) |
| Review my changes | "Use /codex-readonly-review on my current uncommitted changes. Loop until APPROVED and report the token count each round." |
| Review a plan | "Use /codex-readonly-review on this plan before we build: [plan]" |
| Hide unused skills | contents of `PROMPT-context-lean.md` (Step 5) |
| Set up the brain | contents of `gbrain/PROMPT-gbrain-setup.md` (Step 6) |
| Plan before building | "Draft a plan for [X] as numbered steps with what done looks like. No code yet. Use /codex-readonly-review on the plan, loop until APPROVED, then wait for my OK." |
| Project home + session-end | contents of `PROMPT-project-setup.md` (Step 7) |
| End a session | "done" (runs the session-end skill once Step 7 is in place) |
| GitHub backup | contents of `PROMPT-github-backup.md` (Step 8) |
| Browser QA | contents of `PROMPT-gstack-qa.md` (Step 9), then `/qa-<project>` |
| Something broke | "This failed: [output with secrets removed]. Check gotchas/INDEX.md first, explain the cause in one sentence, show the fix before applying it. Never quote a secret back to me." |
| After a Claude Code update (Windows) | "Re-run the safety receipt refresh from README-for-friend.md and tell me when it passes." |
