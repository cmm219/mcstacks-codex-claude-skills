# The Mac wrapper script, and why it is in this zip

File: `claude-readonly-review` (this folder). Install location on the Mac: `~/.local/bin/claude-readonly-review`, made executable (`chmod +x`). It is the author's tested copy (original SHA-256 `c9d71983ebc1f2131e52692f388e09eaa009000705216e8be6511e806fb8dab6`) with exactly four values replaced by `<your-username>` placeholders: the `HOME`, `USER` and `LOGNAME` values it sets, and the full path of the `claude` executable it runs. Edit those four before installing; the header comment lists them. Nothing else was changed, so the script will fail loudly rather than run if the placeholders are left in.

Two placement rules from the author's notes: the script must live somewhere Codex cannot write (Codex runs it outside its sandbox, so a writable copy could be altered first), and the Codex `prefix_rule` below must name the exact installed path.

## What a wrapper is

A wrapper is a few lines of shell script that launch another program with a fixed set of options. This one launches Claude Code as a reviewer. It ignores any arguments it is given (exits with code 2 if any are passed), moves to an empty directory, clears the environment, and runs exactly:

```
claude -p --model opus --effort medium --no-session-persistence --tools "" --output-format json --safe-mode --strict-mcp-config
```

The review packet is piped in on standard input; Claude's answer comes back as JSON.

## Why the Mac needs it and Windows does not

On macOS, Claude Code keeps your login in the Keychain. Codex runs its commands inside a sandbox that cannot reach the Keychain, so a Claude call from inside Codex fails with "Not logged in" even though you are. The only fix that does not weaken anything is to let that one call run *outside* the sandbox ("escalated"). But once a call is outside the sandbox, nothing would stop Codex from adding flags that switch Claude's tools back on. The wrapper is what stops that: Codex is only ever allowed to run the wrapper, and the wrapper refuses to be anything other than a tool-less reviewer. In this direction, the wrapper *is* the read-only boundary. Windows stores the login in a file the sandbox can read, so it never hits this.

## Why it is shipped rather than described

The guide's install prompt could have Claude write this script from the description above. That is more work for your assistant and riskier: the details that matter (clearing the environment so a project's `.claude/settings.json` hooks cannot fire, running from an empty directory so no `CLAUDE.md` or `.mcp.json` is picked up, refusing arguments) are exactly the ones a fresh rewrite tends to miss. Shipping the tested copy is safer. Read it before installing; it is short.

## The two Codex rules that go with it

Codex has to be allowed to run the wrapper without asking every time. Those permissions are added through Codex's own "always allow" approval prompt the first time it asks, never by hand-editing files:

```
prefix_rule(pattern=["/Users/<your-username>/.local/bin/claude-readonly-review"], decision="allow")
prefix_rule(pattern=["claude", "auth", "status"], decision="allow")
```

The skill's macOS section covers which Codex sandbox and approval modes this works in. One caveat the author recorded: whether the saved rule auto-approves the piped form (`cat packet.md | ~/.local/bin/claude-readonly-review`) was never confirmed; if Codex still prompts each run, approve per run and do not widen the rule.

## To remove it

Delete `~/.local/bin/claude-readonly-review` and remove the two rule lines from `~/.codex/rules/default.rules`.
