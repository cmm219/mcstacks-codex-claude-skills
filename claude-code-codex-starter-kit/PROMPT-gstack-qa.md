# Paste this into Claude Code to install gstack, hide what you don't need, and build a QA wrapper

Optional. Read Chapter 15 of the guide first. gstack is Garry Tan's open-source skill pack (https://github.com/garrytan/gstack); this installs it from his repository with his own command. Open Claude Code in the project you want to QA before pasting.

---

Install gstack and set up QA for this project. Work step by step, show me each command before running it, and explain in a sentence or two. I am not very technical.

## Step 1: install gstack from upstream

Use the install command from the README at https://github.com/garrytan/gstack (as of the author's copy it is a `git clone --single-branch --depth 1` of that repository into `~/.claude/skills/gstack` followed by `./setup` inside it). Read the README's install section rather than trusting this prompt if they differ, and tell me what changed. Tell me which version installed. Do not sign up for anything and do not turn on telemetry or any paid option without asking me.

## Step 2: hide what I will not use

gstack installs many skills. Each costs a little context every session (Chapter 3 of the guide). Propose a `skillOverrides` change in `~/.claude/settings.json` that keeps visible: `qa`, `qa-only`, `review`, `browse` and anything a visible skill delegates to, and sets the rest to `name-only`. Keep any skill whose name matches a built-in Claude Code command visible. Show me the exact JSON, back the file up next to itself with a dated name, apply it, and remind me it takes effect in the next session.

## Step 3: a QA wrapper for this project

From `workflow/templates/qa-project-wrapper-SKILL.md` in the zip, build `.claude/skills/qa-<project>/SKILL.md` in this project. Ask me: the address to test (staging or local; if there is only production, say so and write "production only, read-only" into the wrapper); the routes or screens in priority order; which flows touch money or other people's data; any known oddities that are not bugs; and whether any state-changing action is ever allowed. For the test account, create the file `~/.qa/<project>.env` with two empty lines `QA_USER=` and `QA_PASS=`, lock it to my user, and tell me to fill it in myself in a text editor. Never ask me to type the password into this chat.

## Step 4: first run

Start a new session (tell me how), then have me type `/qa-<project>`. Before the first click it must repeat the target and the production rule back to me. Run report-only. Show me the findings by severity. Do not fix anything in this run; if I want fixes, I will type `/qa-<project> fix`, which keeps the wrapper's target gate, refuses production, and has every fix reviewed with `/codex-readonly-review` before it is committed.

## Step 5: cheat sheet

Finish with: how to run `/qa-<project>` (report only) versus `/qa-<project> fix` (fix too, never on production, each fix Codex-reviewed before commit; never bare `/qa`, which skips the gates), how to update the wrapper when the app changes, and how to remove gstack cleanly if I decide against it.
