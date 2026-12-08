# Large Diff Chunking

Use this workflow for every implementation diff gate before building the Claude request.

## Mandatory preflight

Measure the exact review surface from the recorded base before transport. A
single-commit argument makes `git diff` include both staged and unstaged tracked
changes. Add every non-ignored untracked path to the file, byte, and line totals
instead of relying on the worktree diff alone:

```powershell
$base = '<recorded-base-sha>'
$trackedFiles = @(git diff --name-only --diff-filter=ACDMRTUXB $base --)
$untrackedFiles = @(git ls-files --others --exclude-standard)
$files = @($trackedFiles + $untrackedFiles | Sort-Object -Unique)
$patch = @(git diff --binary $base --)
$trackedBytes = [Text.Encoding]::UTF8.GetByteCount(($patch -join "`n"))
$untrackedBytes = @($untrackedFiles | ForEach-Object {
    [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $_)).Length
} | Measure-Object -Sum).Sum
$bytes = $trackedBytes + $untrackedBytes
$trackedLines = ($patch | Measure-Object -Line).Lines
$untrackedLines = @($untrackedFiles | ForEach-Object {
    [IO.File]::ReadLines((Resolve-Path -LiteralPath $_)).Count
} | Measure-Object -Sum).Sum
$lines = $trackedLines + $untrackedLines
git diff --stat $base --
git diff --numstat $base --
```

Exclude unrelated user-owned files only through the same explicit, recorded
exclusion used by the review fingerprint. Never use plain `git diff` without
the recorded base for this preflight; that would omit staged changes.

Do not send one monolithic diff request when ANY condition is true:

- patch exceeds 100 KB UTF-8;
- patch exceeds 1,500 diff lines;
- patch changes more than 15 files;
- high-risk work spans three or more independent risk surfaces, even if the
  numerical limits pass;
- one request would combine unrelated implementation, migrations, tests, and
  operational evidence in a way that weakens review attention.

These are review-quality limits, not model-context or transport limits. A model
being able to accept the bytes does not make one request appropriate.

## Chunk construction

1. Define coherent risk chunks before invoking Claude. Prefer product/service
   boundaries such as route + service + model + tests + migration, not arbitrary
   equal-sized slices.
2. Target each chunk below 75 KB, 1,000 diff lines, and 10 files. Keep a tightly
   coupled migration and its tests together even if one target is slightly
   exceeded; record the reason.
3. Create `context/chunks/NN-<risk-area>.patch` from the exact final diff. Do not
   summarize away changed hunks. A file may appear in multiple chunks only when
   cross-cutting code genuinely supports multiple surfaces; record overlaps.
4. Record every changed file in `manifest.md` with its owning chunk. Before
   review, mechanically compare the manifest union with the exact changed-file
   list. Missing or unexplained files fail the gate.
5. Give every chunk the shared invariants and exact approval criteria, plus only
   the plan/QA context needed for that risk surface. Ask for findings, not a
   whole-gate approval.
6. Give each disjoint chunk one fresh Opus 5 session and make it
   self-contained. Do not resume one chunk's session for another chunk. This is
   partitioned coverage, not duplicate review: a cleared chunk is not reviewed
   again unless later changes reopen it. Give each chunk a stable, distinct
   runner `SurfaceId`.

## Content-type policy (bounded packet content)

Applies to every chunk and every synthesis packet. Never truncate inside a
changed hunk — hand-written source hunks are only ever split at file or
complete-hunk boundaries, never cut mid-hunk.

- **Lockfiles, generated bundles, snapshots:** summarize to a stat line by
  default — `file, +N/−M, nature of change` (dependency bump, regenerated).
  Include full content only on reviewer request, or when the generated output
  is itself the review subject.
- **Logs and command output:** include head and tail with an explicit inline
  marker `…[truncated — N chars]…`. Never cut silently.
- **Omissions list:** record every omission in `manifest.md` as
  `(file, range/type, original size, reason)` so the reviewer can see what was
  cut and request expansion.
- **Required expansion:** expansion is mandatory, not optional, when omitted
  material is security-sensitive, when generated output is the review subject,
  or when any finding depends on it. Send it as a follow-up shard to the
  affected chunk session.
- **Completion rule:** a gate counts as reviewed only when all required chunks
  AND all required expansions have been reviewed — not when the first packet
  passes.

## Synthesis and approval

After all chunks return:

1. Verify findings against the repo, fix valid issues, and rerun relevant QA.
2. Build a bounded synthesis packet containing:
   - changed-file/chunk coverage table and overlap notes;
   - each chunk's findings and Codex dispositions;
   - cross-chunk invariants and risks;
   - final test/QA evidence and known caveats;
   - diffstat and content hashes or capture timestamps for freshness.
3. Start synthesis in a fresh Opus 5 session. Do not embed the entire original
   diff or any full prior transcript. Claude already reviewed the exact hunks;
   synthesis receives only compact findings, dispositions, coverage, and QA so
   it can check interactions and readiness without paying accumulated context
   again. Use a distinct synthesis `SurfaceId`; never resume a chunk session.
4. Require the final synthesis verdict. Only synthesis can return the Gate 2 or
   Gate 3 `APPROVED`; no individual chunk verdict crosses an owner-held gate.

For round 2+, a correction may resume only the exact affected chunk session.
Send only the newly changed hunks and the specific finding IDs to close or
dispute, followed by a fresh bounded synthesis. Never resend every original
chunk unless the implementation was materially redesigned.
