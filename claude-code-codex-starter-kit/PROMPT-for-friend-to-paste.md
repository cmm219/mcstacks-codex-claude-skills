# Paste this into Claude Code on your own computer

Unzip `claude-code-codex-starter-kit.zip` somewhere (Downloads is fine), open Claude Code inside the unzipped folder (`START-HERE.md`, Step 2, shows how), and paste everything below the line. Claude does the rest and will tell you the exact moments it needs you to click something in a browser.

---

A friend sent me a zip called `claude-code-codex-starter-kit` containing two "skills" that let Claude Code and OpenAI's Codex CLI review each other's work read-only. The current folder is the unzipped copy. Please set them up on this computer. Read `README-for-friend.md` and `message-to-friend.md` here first; they explain the layout and the author's machine-specific bits. Work step by step, show me what you are about to do before you do it, and stop and ask whenever one of my decisions is needed. I am not very technical, so explain each step in one or two plain sentences.

## Ground rules for you (Claude)

- Use **subscription logins only, never API keys.** Claude Code should run on my Claude subscription (Pro or Max) and Codex should use my ChatGPT account, subject to what my current plan includes and its usage limits. API keys bill per token, which for daily use usually adds up to more than the flat subscription. If `ANTHROPIC_API_KEY` is set in my environment, tell me: Anthropic's docs say it takes precedence over the subscription login, and always does in `claude -p` runs. If `CODEX_API_KEY` or `OPENAI_API_KEY` is set, tell me too: the Codex skill documents an empty `CODEX_API_KEY` shadowing the account login. Ask before unsetting anything. Then confirm the active sign-in method with `claude auth status` and `codex login status` without printing any credential values, and go by what those report.
- Never ask me to paste a password, API key or token into this chat, and never store one in a file. All sign-ins happen in my browser: you run the login command, a browser tab opens, I sign in and click "Allow" / "Authorize" myself, then tell you it is done.
- Do not change the skill contents except the file paths the README says are machine-specific.
- Nothing here should cost money beyond the subscriptions. Tell me before any step that will call a model (the receipt-refresh probe is about one cent; the final smoke test is a few thousand tokens of my subscription quota).

## Step 1: find out what I already have

Run and report, in plain words:

- Operating system (Windows or macOS). Use the `windows/` or `mac/` folder from the zip to match.
- `node --version` and `npm --version` (needed to install the CLIs). If missing, tell me to install Node.js LTS from nodejs.org and come back.
- `claude --version` and `claude auth status`. If Claude Code is installed but not signed in, run `claude auth login --claudeai` and tell me to finish the sign-in in the browser with my Claude account (not an API key option, if offered).
- `codex --version` and `codex login status`.

## Step 2: Codex, and the "I don't have a ChatGPT subscription" case

Both skills need the Codex CLI: in one skill Codex is the reviewer, in the other it is the driver. Codex signs in with a ChatGPT account. Which plans include Codex, and with what usage limits, is on OpenAI's help page "Using Codex with your ChatGPT plan" (help.openai.com, article 11369540); check it rather than assuming. It does not need an OpenAI API key.

- If `codex` is not installed: install it with `npm install -g @openai/codex` (or tell me the Codex desktop app also installs it), then run `codex login`. A browser opens; I sign in with my ChatGPT account and click Allow. Afterwards `codex login status` should say "Logged in using ChatGPT". If it mentions an API key instead, stop and tell me.
- If `codex login` succeeds but `codex login status` shows something other than "Logged in using ChatGPT", or my plan turns out not to include Codex: say so plainly, explain that these skills cannot run until that changes, install the skill files anyway so they are ready, finish the Claude-side setup, and stop there. Do not suggest an OpenAI API key as a workaround.

## Step 3: install the two skill folders

Copy from the zip into my home directory, keeping these exact folder names:

- `claude-side--codex-readonly-review` → `~/.claude/skills/codex-readonly-review/`
- `codex-side--claude-readonly-review` → `~/.codex/skills/claude-readonly-review/`

(On Windows `~` is `%USERPROFILE%`, e.g. `C:\Users\<me>`.) Create the `skills` folders if they do not exist. Do not overwrite anything already there without asking me.

Then follow the README's "Things specific to the author's machine" list, taking the branch for my operating system:

**Windows**
1. Find the one native `claude.exe` the runner will launch. Check the scripts' default path exists; if mine is elsewhere, use that path as `-ClaudePath` for both the receipt refresh and every runner call (or fix the `$ClaudePath` defaults).
2. Re-pin the Codex-side safety receipt to that executable with the PowerShell block in the README. Explain first that this runs a one-cent live probe.
3. Tell me which models the skills pin (`claude-opus-5`, `gpt-6-astra` at high effort) and check they are available on my plans; if not, tell me the nearest available and ask before changing.

**Mac**
1. No resolver and no receipt. The Claude-driving skill uses `codex` from PATH.
2. The Codex-driving skill needs a wrapper at `~/.local/bin/claude-readonly-review`. Read `mac/codex-side--claude-readonly-review/wrapper/README.md` to me in two sentences (what a wrapper is, why the Mac needs it), show me the script itself, then install it to `~/.local/bin/` and make it executable. Confirm it rejects arguments (run it with any argument; expect exit code 2). Only then explain the two Codex approval rules from the README. I add those rules through Codex's own approval prompt when it first asks, not by hand-editing files.
3. Models here are Claude's `opus` alias and `gpt-6-astra` at medium effort; check availability.

**Both**
4. Mention that the `[[gotchas/...]]` and `decisions/...` links are the author's private notes and can be ignored.

## Step 4: prove it works

- Windows only: run the two optional self-checks in the README and report pass/fail.
- Make a throwaway git repo, add a one-line file, **commit it**, then change the line and confirm `git diff` shows the change (a brand-new untracked file never appears in `git diff`). Run the "smallest possible first try" command from the README (on Mac, the equivalent from the Mac SKILL.md: `codex` from PATH, `-c 'mcp_servers={}'`, medium effort) so Codex reviews that tiny diff read-only. Show me Codex's verdict line and the "tokens used" figure from its output.
- If I have Codex, also run the Codex-side health check from the skill (the tiny "Reply only OK" Claude call) so I know the reverse direction is signed in too. On Mac, that call goes through the wrapper (`cat <packet> | "$HOME/.local/bin/claude-readonly-review"`); if the wrapper is not installed yet, say so and mark the reverse direction as not yet verified rather than done.

## Step 5: tell me how to use it

Finish with a five-line cheat sheet: how to invoke `/codex-readonly-review` inside Claude Code, how to invoke `$claude-readonly-review` inside Codex, that both run the reviewer read-only, that reviews bill my subscriptions not API credit, and that I should re-run the receipt refresh after updating Claude Code.
