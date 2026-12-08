# Paste this into Claude Code to hide skills you never use

Optional. Do this once you have more than a handful of skills installed, and again whenever a tool install adds a batch of them. It changes one settings file; Claude backs it up first.

---

I want to trim what my installed skills cost in context every session, without losing any of them. Work step by step, show me each change before making it, and explain in one or two plain sentences as you go. I am not very technical.

## Background you should use

- Claude Code loads only a short description of each installed skill at startup, and the full instructions when a skill runs. The descriptions still add up when there are many skills.
- `~/.claude/settings.json` has a `skillOverrides` map. Three values matter:
  - `"name-only"`: the skill is hidden from the startup listing except for its bare name. I can still type `/name`, and you (Claude) can still call it yourself when a task needs it. This is the default choice for hiding.
  - `"user-invocable-only"`: hidden from startup, and only works when I type `/name`. You cannot call it yourself; the Skill tool reports it as disabled for model invocation. Use this only for skills I will always start by hand and that no other skill delegates to.
  - `"off"`: disabled entirely. Do not use this; I would rather delete a skill than disable it.
- Changes take effect in the next session, not this one.
- Two traps: a skill whose bare name matches a built-in command (for example `review`, `verify`, `run`, `init`) must stay visible, because hiding it can block the built-in too; and skills bundled inside the Claude desktop app may ignore this setting, so do not spend time on those.

## Step 1: inventory

List every skill folder under `~/.claude/skills/` (and any project-level `.claude/skills/` in the current folder), with its one-line description and roughly how long that description is. Mark which ones already appear in `skillOverrides`. Keep credential values and private paths out of the output.

## Step 2: propose

Put each skill into one of three groups and explain each placement in a few words:

- **Keep visible:** `codex-readonly-review` (from the zip; it must stay visible so you can use it when I ask for a review), anything you might need to trigger on your own from its description, and any name that collides with a built-in command.
- **`name-only`:** skills I would still want you to be able to use, but that do not need to advertise themselves every session.
- **`user-invocable-only`:** skills I will only ever start by typing them, and that no other skill calls.

Then ask me to confirm or move items between groups.

## Step 3: apply

1. Show me the exact JSON that will be added or changed in `~/.claude/settings.json`.
2. Back the file up next to itself with a dated name before writing.
3. Make the change without touching anything else in the file.
4. Tell me to start a new session and type `/context` there to see the difference, and tell me how to undo it (restore the backup).

Do not change any skill's files, and do not hide `codex-readonly-review`.
