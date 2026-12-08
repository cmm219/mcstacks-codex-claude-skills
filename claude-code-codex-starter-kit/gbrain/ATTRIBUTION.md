# Attribution

The memory system described in the guide is **gbrain**, created and open-sourced by Garry Tan (president of Y Combinator) in April 2026 under the MIT license.

- Source and documentation: https://github.com/garrytan/gbrain
- Recommended install (from the project's own docs; the npm package named `gbrain` is unrelated, never `npm i -g gbrain`):

  ```bash
  bun install -g github:garrytan/gbrain#latest-stable
  gbrain init
  ```

Everything that makes it a "brain" is his work: the markdown-and-git source of truth, the Postgres/pgvector storage, hybrid search, typed links, compiled-truth-over-timeline page shape, the CLI, and the MCP server. The guide calls it "the brain" after this page for brevity, not to rename it.

## What in this folder is ours (small, and built on top)

| File | What it is | Why it exists |
| --- | --- | --- |
| `gbrain-slim-mcp.py` | A 370-line Python stdio proxy exposing five of gbrain's operations (search, query, get_page, put_page, backlinks) to Claude Code, shelling out to the real `gbrain` CLI per call. | The full `gbrain serve` MCP published ~105 tool schemas (~30k tokens) into every session and every subagent. The proxy costs ~450 tokens. `put_page` is restricted in code to `decisions/` and `gotchas/` slugs, and diagnostic output gets a best-effort, pattern-based scrub for connection strings and passwords before it reaches the model (not a guarantee). Upstream has since added its own slim surfaces (`serve --surface verbs`), so this may be unnecessary on current versions. |
| `gbrain-recall-hook.py` | A Claude Code UserPromptSubmit hook that runs `gbrain search` on each prompt and injects the top hits as ambient context when the match score is high enough. | Recall without the agent having to remember to look. Fail-open: errors or weak matches inject nothing. Upstream now ships a similar hook via `gbrain setup claude-code`. |
| `claude-md-brain-protocol.md` | The CLAUDE.md rules block: search first, write back as you go, cite the page, sync at session end. | Habits, not code. This is the part that made adoption stick. |
| `settings-hook-snippet.json` | The hook registration. | |
| `PROMPT-gbrain-setup.md` | A paste-into-Claude prompt that installs all of the above. | |

The Mac side of the author's setup independently solved the same tool-count problem with a 13-tool filter proxy over `gbrain serve`; that script is not included here.

Garry Tan's other project, **gstack** (https://github.com/garrytan/gstack), supplies many of the slash-command skills referenced in passing by the review skills (`/codex`, `/review`, `/retro`, `/ship`). None of those are included in this zip.
