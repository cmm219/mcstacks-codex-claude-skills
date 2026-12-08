#!/usr/bin/env python3
"""gbrain-slim: minimal 5-tool MCP stdio proxy over the gbrain CLI.

Exists because `gbrain serve` publishes ~105 tool schemas (~30k tokens per
agent spawn) with no slim mode. This proxy exposes only search/query/get_page/
put_page/backlinks and shells out to the gbrain CLI for each call.
See decisions/2026-07-16-gbrain-mcp-project-scope-only in the brain.
"""
import json
import os
import re
import subprocess
import sys
import urllib.parse

import shutil
# Path to the gbrain CLI. Set GBRAIN_BIN, or let PATH resolve it.
GBRAIN = os.environ.get("GBRAIN_BIN") or shutil.which("gbrain") or shutil.which("gbrain.exe") or "gbrain"
GBRAIN_CONFIG = os.path.join(os.path.expanduser("~"), ".gbrain", "config.json")
PROTOCOL_VERSION = "2025-06-18"
TIMEOUT_SEC = 120
PUT_SLUG_RE = re.compile(r"^(decisions|gotchas)/[a-z0-9][a-z0-9-]*$")

TOOLS = [
    {
        "name": "search",
        "description": "Keyword search of the gbrain knowledge brain (tsvector). Returns matching pages with slugs and snippets.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "query": {"type": "string", "maxLength": 1000},
                "limit": {"type": "integer", "minimum": 1, "maximum": 50, "default": 10},
            },
            "required": ["query"],
            "additionalProperties": False,
        },
    },
    {
        "name": "query",
        "description": "Hybrid search (RRF + expansion) of the gbrain knowledge brain. Best default for 'what did we decide / how do we / have we hit this' questions.",
        "inputSchema": {
            "type": "object",
            "properties": {"question": {"type": "string", "maxLength": 1000}},
            "required": ["question"],
            "additionalProperties": False,
        },
    },
    {
        "name": "get_page",
        "description": "Read a gbrain page by slug (e.g. decisions/2026-07-16-gbrain-mcp-project-scope-only).",
        "inputSchema": {
            "type": "object",
            "properties": {"slug": {"type": "string", "maxLength": 200}},
            "required": ["slug"],
            "additionalProperties": False,
        },
    },
    {
        "name": "put_page",
        "description": "Write a gbrain page. Slug MUST match decisions/<kebab-slug> or gotchas/<kebab-slug> (other prefixes are rejected; use the gbrain CLI, human-driven, for anything else). put REPLACES the whole page - get_page first to amend, and get_page afterwards to verify the write.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "slug": {"type": "string", "maxLength": 200},
                "content": {"type": "string", "maxLength": 200000},
            },
            "required": ["slug", "content"],
            "additionalProperties": False,
        },
    },
    {
        "name": "backlinks",
        "description": "List pages that link to the given gbrain page slug.",
        "inputSchema": {
            "type": "object",
            "properties": {"slug": {"type": "string", "maxLength": 200}},
            "required": ["slug"],
            "additionalProperties": False,
        },
    },
]


def strip_banner(text):
    """Drop only LEADING lines with the exact '[gbrain] ' prefix."""
    lines = text.split("\n")
    i = 0
    while i < len(lines) and lines[i].startswith("[gbrain] "):
        i += 1
    return "\n".join(lines[i:])


def tool_result(text, is_error=False):
    r = {"content": [{"type": "text", "text": text}]}
    if is_error:
        r["isError"] = True
    return r


# ---------------------------------------------------------------------------
# Credential redaction.
#
# gbrain and its Postgres driver embed the full connection URI -- which contains
# the DB password -- in connection/auth error text. Every byte this proxy
# returns crosses into an MCP client's context and its transcripts, so scrub
# before returning, never after.
#
# Defence in depth, because pattern-matching a URI alone is not enough: a
# wrapped or line-split URI, or a non-URI form like `password=hunter2`, would
# slip past a URI regex and leak the remainder. Layers, applied in this order:
#   1. EXACT secret match -- the actual password read from the gbrain config.
#      This is the only layer that catches split/wrapped/reformatted output,
#      because it does not care about surrounding syntax.
#   2. key=value credential forms.
#   3. URI userinfo (whitespace-tolerant, so a newline between ':' and the
#      password still matches).
#   4. Whole-URI catch-all, LAST -- it is the greediest and would otherwise
#      consume the prefix of a split URI and leave the secret behind.
# Layer 1 is best-effort and fail-open: if the config cannot be read, the
# regex layers still apply. The secret is never logged, never echoed, and
# never leaves this process.
# ---------------------------------------------------------------------------
_KV_RE = re.compile(
    r"(?i)\b(password|passwd|pwd|pgpassword|secret|api[_-]?key|access[_-]?token|token)"
    r"(\s*[=:]\s*)(?:\"[^\"]*\"|'[^']*'|[^\s,;&'\"]+)"
)
_USERINFO_RE = re.compile(r"(?i)\b([a-z][a-z0-9+.\-]*://)[^\s/@'\"]{1,200}:\s*[^/@'\"]{1,400}?@")
_URI_RE = re.compile(r"(?i)\b(postgres(?:ql)?|mysql|mongodb(?:\+srv)?|redis|amqp)://[^\s'\"<>|]+")


def _load_secrets():
    """Best-effort: the literal password(s) to scrub, longest first."""
    found = []
    try:
        with open(GBRAIN_CONFIG, encoding="utf-8") as f:
            url = (json.load(f) or {}).get("database_url") or ""
        m = re.match(r"[a-zA-Z][a-zA-Z0-9+.\-]*://[^:/@]+:([^@]+)@", url)
        if m:
            raw = m.group(1)
            for v in (raw, urllib.parse.unquote(raw), urllib.parse.quote(raw, safe="")):
                if v and len(v) >= 6:
                    found.append(v)
    except Exception:
        pass  # fail-open: regex layers below still apply
    return sorted(set(found), key=len, reverse=True)


_SECRETS = _load_secrets()


def sanitize(text, strict=True):
    """Strip credentials from anything headed back to the MCP client.

    strict=True  -- DIAGNOSTIC paths (stderr, timeout partials, launch errors,
                    non-zero-exit output). Nothing here is user content, so all
                    four layers apply and over-redaction costs nothing.

    strict=False -- SUCCESS path (retrieved page/search content). Only the
                    exact-secret layer applies. The heuristic layers must NOT
                    run here: a brain page legitimately documenting
                    `postgresql://localhost/test` or `token=example` would come
                    back altered, and `get_page` silently returning something
                    other than what is stored is its own kind of data
                    corruption. The exact-secret layer is safe on this path
                    because the real production password has no legitimate
                    reason to appear inside a page -- if it does, redacting it
                    is the correct outcome.
    """
    if not text:
        return text
    for s in _SECRETS:                                     # 1 - exact, both paths
        text = text.replace(s, "<REDACTED-SECRET>")
    if not strict:
        return text
    text = _KV_RE.sub(lambda m: m.group(1) + m.group(2) + "<REDACTED>", text)   # 2
    text = _USERINFO_RE.sub(lambda m: "%s<REDACTED-CREDS>@" % m.group(1), text) # 3
    text = _URI_RE.sub(lambda m: "%s://<REDACTED-URI>" % m.group(1), text)      # 4
    return text


def run_gbrain(args, stdin_text=None):
    try:
        p = subprocess.run(
            [GBRAIN] + args,
            input=stdin_text,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=TIMEOUT_SEC,
            shell=False,
        )
    except subprocess.TimeoutExpired as e:
        partial = ""
        for chunk in (e.stdout, e.stderr):
            if chunk:
                partial += chunk.decode("utf-8", "replace") if isinstance(chunk, bytes) else chunk
        return tool_result(
            "gbrain CLI timed out after %ds. Partial output:\n%s" % (TIMEOUT_SEC, sanitize(partial)),
            is_error=True,
        )
    except OSError as e:
        return tool_result("failed to launch gbrain CLI: %s" % sanitize(str(e)), is_error=True)
    out = strip_banner(p.stdout or "")
    if p.returncode != 0:
        # Failure: diagnostics, not user content -> full strict scrub.
        return tool_result(
            "gbrain exited %d.\nstdout:\n%s\nstderr:\n%s"
            % (p.returncode, sanitize(out), sanitize(p.stderr or "")),
            is_error=True,
        )
    # Success: this is retrieved brain content and must come back faithful.
    out = sanitize(out, strict=False)
    return tool_result(out if out.strip() else "(no output)")


def current_revision(slug):
    """Revision of an existing page, or None when it is absent or unreadable (read-only probe)."""
    try:
        p = subprocess.run(
            [GBRAIN, "get", slug, "--json"],
            capture_output=True, text=True, encoding="utf-8", errors="replace",
            timeout=TIMEOUT_SEC, shell=False,
        )
    except (subprocess.TimeoutExpired, OSError):
        return None
    if p.returncode != 0:
        return None
    try:
        data = json.loads(strip_banner(p.stdout or ""))
    except ValueError:
        return None
    rev = data.get("revision") if isinstance(data, dict) else None
    return rev if isinstance(rev, str) and rev else None


def call_tool(name, args):
    if not isinstance(args, dict):
        args = {}
    if name == "search":
        cli = ["search", args["query"]]
        if "limit" in args:
            cli += ["--limit", str(args["limit"])]
        return run_gbrain(cli)
    if name == "query":
        return run_gbrain(["query", args["question"]])
    if name == "get_page":
        return run_gbrain(["get", args["slug"]])
    if name == "put_page":
        slug = args["slug"]
        # fullmatch, NOT match: Python's `$` also matches just before a trailing
        # newline, so `match()` would accept "decisions/foo\n" and pass a slug
        # with an embedded newline through to the CLI.
        if not isinstance(slug, str) or not PUT_SLUG_RE.fullmatch(slug):
            return tool_result(
                "put_page rejected: slug %r is out of scope. Allowed: decisions/<kebab-slug> or "
                "gotchas/<kebab-slug> (lowercase ASCII kebab-case, no dots). For other pages use "
                "the gbrain CLI (human-driven)." % slug,
                is_error=True,
            )
        cli = ["put", slug]
        # gbrain >= 0.60 (#5385): replacing an EXISTING page needs the revision that was
        # read, else `revision_required`; a missing page is a create and takes no flag.
        # Optimistic lock on purpose -- never --force (a concurrent writer would be lost).
        rev = current_revision(slug)
        if rev:
            cli += ["--expected-revision", rev]
        return run_gbrain(cli, stdin_text=args["content"])
    if name == "backlinks":
        return run_gbrain(["backlinks", args["slug"]])
    return tool_result("unknown tool %r; available: search, query, get_page, put_page, backlinks" % name, is_error=True)


REQUIRED_PARAMS = {
    "search": ["query"],
    "query": ["question"],
    "get_page": ["slug"],
    "put_page": ["slug", "content"],
    "backlinks": ["slug"],
}


def reply(id_, result=None, error=None):
    msg = {"jsonrpc": "2.0", "id": id_}
    if error is not None:
        msg["error"] = error
    else:
        msg["result"] = result
    # Backstop at the single output boundary. Individual call sites scrub their
    # own diagnostics (strict), but any one of them can be forgotten when the
    # code changes -- and one forgotten path is a leaked production password.
    # Here we apply ONLY the exact-secret layer: it cannot corrupt legitimate
    # page content, so it is safe to run over every message including retrieved
    # content, while still guaranteeing the real credential can never leave this
    # process by any route.
    payload = json.dumps(msg)
    for s in _SECRETS:
        if s in payload:
            payload = payload.replace(s, "<REDACTED-SECRET>")
        enc = json.dumps(s)[1:-1]      # JSON-escaped form, e.g. embedded quotes
        if enc != s and enc in payload:
            payload = payload.replace(enc, "<REDACTED-SECRET>")
    sys.stdout.write(payload + "\n")
    sys.stdout.flush()


def main():
    initialized = False
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except ValueError:
            reply(None, error={"code": -32700, "message": "parse error"})
            continue
        if not isinstance(req, dict) or req.get("jsonrpc") != "2.0" or "method" not in req:
            reply(req.get("id") if isinstance(req, dict) else None,
                  error={"code": -32600, "message": "invalid request"})
            continue
        method = req["method"]
        id_ = req.get("id")
        if id_ is None:  # notification: never respond
            if method == "notifications/initialized":
                initialized = True
            continue
        if method == "ping":
            reply(id_, result={})
        elif method == "initialize":
            initialized = True  # treat as ready; client also sends initialized notification
            reply(id_, result={
                "protocolVersion": PROTOCOL_VERSION,
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {"name": "gbrain-slim", "version": "1.0.0"},
            })
        elif not initialized:
            reply(id_, error={"code": -32002, "message": "server not initialized"})
        elif method == "tools/list":
            reply(id_, result={"tools": TOOLS})
        elif method == "tools/call":
            params = req.get("params")
            if not isinstance(params, dict) or not isinstance(params.get("name"), str):
                reply(id_, error={"code": -32602, "message": "invalid params: expected {name, arguments}"})
                continue
            name = params["name"]
            # `or {}` is not enough: a non-empty non-object (a string or list) is
            # truthy, so it would survive and blow up on args.get() below --
            # OUTSIDE the try, which kills the whole proxy. A dead proxy is a
            # session that silently has no gbrain tools.
            args = params.get("arguments")
            if args is None:
                args = {}
            if not isinstance(args, dict):
                reply(id_, error={"code": -32602,
                                  "message": "invalid params: arguments must be an object"})
                continue
            missing = [k for k in REQUIRED_PARAMS.get(name, []) if not isinstance(args.get(k), str) or (k != "content" and not args.get(k).strip())]
            if name in REQUIRED_PARAMS and missing:
                reply(id_, error={"code": -32602, "message": "invalid params: missing/invalid %s" % ", ".join(missing)})
                continue
            try:
                reply(id_, result=call_tool(name, args))
            except Exception as e:  # never crash the server on a tool bug
                # Diagnostic path: strict scrub. An exception raised inside the
                # CLI/tool layer can carry a connection URI in its message.
                reply(id_, result=tool_result(
                    "internal proxy error: %s" % sanitize(str(e), strict=True), is_error=True))
        else:
            reply(id_, error={"code": -32601, "message": "method not found: %s" % method})


if __name__ == "__main__":
    main()
