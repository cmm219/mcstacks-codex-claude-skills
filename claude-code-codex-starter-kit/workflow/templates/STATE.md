---
project: <project-name>
type: control
updated: <YYYY-MM-DD>
---
# State

## Current
- **Where the project is in one line** (live / building / paused), and what runs where.
- The one or two facts the next session must know before touching anything.
- Tests or checks that must pass before a merge or deploy, and the command that runs them.

## Next checks
- Anything with a date that someone must look at (first run after a change, a renewal, a deadline).

## Never (complete rules; damage-causing guardrails stay inline, never behind a link)
- Sign-ins: you type every password and code yourself; nothing automates or stores them.
- Project credentials (test accounts, tokens, database config): only in the approved files named in CLAUDE.md, locked to your user, outside the repository; never in chat, repo, logs or screenshots.
- Rules about money, other people's data, production systems, destructive commands.
- Anything whose violation cannot be undone.

## Handoffs
- Latest: [[<newest-session-note-filename-without-extension>]]
- Prior: [[<previous-session-note-filename-without-extension>]]
