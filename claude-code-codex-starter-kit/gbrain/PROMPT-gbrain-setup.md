# Paste this into Claude Code to set up the brain

Do the review skills first (the other prompt in this zip). This one is optional and bigger: it installs a persistent memory for your AI assistants. Read Chapters 11 to 13 of the guide before pasting so you know what you are agreeing to (a database, an embeddings key, a hook that runs on every prompt).

---

Set up gbrain (Garry Tan's open-source agent memory, https://github.com/garrytan/gbrain) on this computer, plus the three small add-ons in the `gbrain/` folder of the zip a friend sent me: a slim MCP proxy, a recall hook, and a CLAUDE.md protocol block. Read `gbrain/ATTRIBUTION.md` first so you know which parts are upstream and which are the add-ons. Work step by step, show me each command before running it, and stop whenever a decision or a sign-in is mine to make. I am not very technical; explain each step in a sentence or two.

## Ground rules

- Follow the upstream README and docs at github.com/garrytan/gbrain for the install itself. Where the docs and this prompt disagree, the docs win; tell me what changed.
- Never ask me to paste a password or key into chat. If a key has to go into a config file, tell me which file and which line, and I will put it there myself.
- Do not register the full `gbrain serve` as an MCP server (it advertises ~100 tools into every session). Pick ONE slim route in Step 5: upstream's own if the installed version has it, otherwise the proxy from the zip. Explain the token-cost reason in one sentence.
- Nothing here should run against anyone else's data. This is my own private brain.

## Step 1: prerequisites

Check and report: operating system; `bun --version` (install from bun.sh if missing); `claude --version`; whether `python3` runs. Tell me if anything is missing and how to get it.

## Step 2: decide the storage backend with me

Explain the two options in plain words and ask me to choose:

- **Local file database (PGLite).** Zero setup, free, lives on this machine only. Right for one computer and up to a few thousand pages.
- **Hosted Postgres (for example a free Supabase project).** Needed if I want the same brain from two computers or want it to outlive this machine. Requires me to create the project in a browser and put its connection string into gbrain's config file (`~/.gbrain/config.json`) myself; lock that file to my user. Explain that the connection string contains a password and must never be committed, pasted into chat, or written into a note; if it ever is, I rotate the password in the Supabase dashboard and update the config. If I choose Supabase, also tell me the two-machine rules now, before anything is created: exactly ONE machine ever runs `gbrain sync` (source folder paths are stored in the database and belong to the machine that registered them; a sync from another machine would treat every page as deleted); a second machine is connected by copying the first machine's config file by hand with the same gbrain version, embedding model, embedding dimension and schema, never by running `gbrain init` again.

Also explain that search needs an **embeddings API key** (OpenAI or Voyage), which is a small pay-per-use cost separate from my subscriptions, typically cents per month for notes. This is the one place an API key is normal. I will create the key in the provider's dashboard myself and put it in the config file where you tell me.

## Step 3: install and initialize

Install per the upstream docs (`bun install -g github:garrytan/gbrain#latest-stable`, then `gbrain init`, choosing the backend from Step 2). Run `gbrain doctor` and show me the result.

## Step 4: give it something to remember

Ask me which folder of notes I want it to read (an Obsidian vault or any folder of markdown; if I did the project-setup prompt, it is the notes folder created there). Explain the arrangement in two sentences: that folder stays the source of truth that I can read and edit; the brain is the search index over it, refreshed by `gbrain sync` at the end of each session (the session-end skill does this if installed). Register it as a source and run the first `gbrain sync`. Then run one `gbrain query` on something I know is in those notes and show me the result so I can see it working.

If I have no notes yet, create a `decisions/` and `gotchas/` convention in a new notes folder and explain that the assistants will write pages there as we work.

## Step 5: wire it into Claude Code (choose one route)

First check what the installed version offers: `gbrain --version`, `gbrain setup --help`, `gbrain serve --help`. Then take exactly one route and tell me which.

**Route A, upstream slim (preferred when available).** If `gbrain setup claude-code` exists, run it; it registers a slim MCP surface and its own session-start and per-prompt recall hooks. Confirm the registered tool list is small (a handful of tools, not ~100). Skip the zip's proxy and hook entirely. Then merge the block from `gbrain/claude-md-brain-protocol.md` into `~/.claude/CLAUDE.md`, replacing the `gbrain-slim` tool names with the ones upstream registered.

**Route B, the zip's add-ons (older versions, or if Route A is unavailable).**
1. Copy `gbrain/gbrain-slim-mcp.py` somewhere permanent (for example `~/tools/`) and register it as a user-scope MCP server: `claude mcp add gbrain-slim --scope user -- python3 <path>/gbrain-slim-mcp.py`. Confirm the five tools appear and that the tool list is small.
2. Copy `gbrain/gbrain-recall-hook.py` to `~/.claude/` and merge `gbrain/settings-hook-snippet.json` into `~/.claude/settings.json`. Explain that this hook runs on every prompt I type and adds a few seconds if the database is slow; show me how to remove it if I do not like it.
3. Merge the block from `gbrain/claude-md-brain-protocol.md` into `~/.claude/CLAUDE.md` (the user-wide file; create it if missing, never overwrite existing content), adjusting paths.

## Step 5.5: mark this as the syncing machine

Create an empty marker file `~/.gbrain/SYNC_MACHINE` on this computer. The session-end skill refuses to run `gbrain sync` on any machine without it. If I later connect a second computer, it must NOT get this file; it reads and queries only.

## Step 6: prove it

Start a fresh Claude Code session (tell me how), ask it a question that only my notes could answer, and confirm it used the brain and cited the page. Then have it write one test gotcha page with `put_page` and read it back.

## Step 7: cheat sheet

Finish with a short list: how to search (`gbrain query "..."`), how to add a page, the session-end sync command, how to check health (`gbrain doctor`), that a revised note needs its `updated:` frontmatter date bumped or the sync keeps the old copy, and how to uninstall everything cleanly.
