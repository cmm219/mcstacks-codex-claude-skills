# Brain-first protocol (merge into ~/.claude/CLAUDE.md)

Claude Code's user-wide instruction file is `~/.claude/CLAUDE.md`; a `CLAUDE.md` in your home folder only applies to projects under that folder. Merge this block into whatever is already in `~/.claude/CLAUDE.md`; do not replace the file. "gbrain-slim" is the 5-tool MCP proxy in this folder. If you used upstream's own slim surface instead (`gbrain setup claude-code` or `serve --surface verbs`), replace the tool names below with the ones it registered.

```markdown
## Agent brain (brain-first protocol)
Access = the `gbrain-slim` MCP (5 tools: search / query / get_page / put_page / backlinks) or
the `gbrain` CLI. Never register the full `gbrain serve` as an MCP server: it publishes ~105
tool schemas (~30k tokens) into every session and every subagent.
1. Search first. For project knowledge ("what did we decide", "how do we", "have we hit this",
   resume/handoff), use `gbrain-slim` `query`/`search` (or CLI `gbrain query "<question>"`)
   BEFORE grepping repos or asking. Skip only for pure live-code, current-web, or trivial
   shell questions.
2. Write back, ambiently. When a decision is made, a real gotcha is hit, or a keeper idea
   lands, capture it as you work: `put_page` under `decisions/<slug>` or `gotchas/<slug>`.
   `put_page` REPLACES the page: `get_page` first to amend, and read back to verify.
   One insight, one page, linked.
3. Cite. When answering from the brain, name the page used.
- The notes vault is the human write surface (session notes); `gbrain sync` ingests them.
  The brain is the agent read+write surface for decisions and gotchas as they happen.

## End of session
After writing the session note: `gbrain sync --all --no-pull` (this IS the auto-sync; there
is no background daemon on Windows). Add `gbrain embed --stale` to make new pages searchable
immediately.
```
