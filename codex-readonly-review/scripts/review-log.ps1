<#
review-log.ps1 - record one Codex review round (codex-readonly-review 2.0.0) and decide, fail closed,
whether the round's record lets the gate close.

Role: Claude reads the Codex output, verifies each finding and passes its inventory here. The script checks what
it mechanically can and NEVER lets a round close on a missing or contradictory record:
  unverified when ANY of:
    - exit code non-zero, or empty output
    - the last non-empty output line is not exactly one verdict, or more than one standalone verdict line exists
    - -Coverage is not 'complete' (required shards/expansions not all reviewed)
    - -UntaggedFindings > 0
    - verdict APPROVED / APPROVED WITH CHANGES while BLOCKING IDs are open
    - verdict CHANGES REQUIRED while no BLOCKING ID is open
    - a disposition is NOT FIXED / OPEN but its ID is not in -Blocking
    - a disposition is DISPUTED or DOWNGRADED without an evidence reference for that ID (ID=... in -Evidence)
    - the output tags a finding BLOCKING but no -Blocking ID and no disposition was given
    - -Evidence is empty or has an empty reference (ID=), or -EvidenceRevision is missing or differs from -Revision
    - -Reviewer is missing, or is not the complete successful REVIEWED-BY line codex-review-run.ps1 printed
      (the two lane models, medium|high, tier=fast, a known route, fallback, reason, seconds, tokens, header=ok,
      label=, round=, rev=, packet=, out=), or its fallback and reason disagree, or it does not belong to this
      round: round= must equal -Round, rev= must equal -Revision, -OutputFile must be named <label>.stdout.md
      and hash (SHA-256, first 12 hex) to out=, and -PacketFile must hash to packet=. A line that passes
      therefore states a true fact about the round being logged: that model reviewed exactly this packet, as
      this round of this revision, and gave exactly this answer. A call without -Reviewer still runs and is
      logged, as unverified (2.3.0).
      Only the wrapper's own line counts: there is no hand-written form. A raw `codex exec` run made without
      the wrapper is logged without -Reviewer and is therefore unverified.
  closed also needs: on a HIGH diff gate (-Risk HIGH with -GateKind diff, or no -GateKind), the reviewer is
  gpt-6.2-astra with fallback=no. A Sol round there is valid but leaves the gate held open.
  closed = valid AND no BLOCKING open.
HIGH gates must pass -StatusFile (a STATUS.md row per round). -Revision is required for every round.

Lists: pass comma-separated strings, e.g. -Blocking 'F-3,F-4' -Dispositions 'F-1=FIXED,F-2=DISPUTED'
       -Evidence 'F-1=pytest tests/x.py 12 passed,F-2=cited app/y.py:40'.
Example:
  pwsh scripts\review-log.ps1 -PacketRoot artifacts -Gate 2026-11-14-foo-diff -Round 2 -Risk MEDIUM `
    -Revision abc1234 -EvidenceRevision abc1234 -OutputFile <folder>\stdout-r2.stdout.md -ExitCode 0 -Coverage complete `
    -Blocking 'F-3' -Dispositions 'F-1=FIXED,F-2=DISPUTED' -Evidence 'F-1=pytest 12 passed,F-2=foo.py:40' `
    -Tokens 9241 -RerunReason blocker `
    -GateKind diff `
    -Reviewer 'REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=delta fallback=no reason=none seconds=41 tokens=9,241 header=ok label=stdout-r2 round=2 rev=abc1234 packet=77aa01bc9d3e out=3fa9c0d1e2b4' `
    -PacketFile <folder>\prompt-r2.md
  pwsh scripts\review-log.ps1 -SelfTest
#>
param(
    [string]$PacketRoot,
    [string]$LogFile,
    [string]$Gate,
    [int]$Round,
    [ValidateSet('LOW', 'MEDIUM', 'HIGH')][string]$Risk = 'MEDIUM',
    [string]$Revision,
    [string]$EvidenceRevision,
    [string]$OutputFile,
    [int]$ExitCode = 0,
    [ValidateSet('', 'complete', 'incomplete')][string]$Coverage = '',
    [string[]]$Blocking = @(),
    [string[]]$NonBlocking = @(),
    [string[]]$Dispositions = @(),
    [string[]]$Evidence = @(),
    [int]$UntaggedFindings = 0,
    [int]$Tokens = 0,
    # Who reviewed: paste the REVIEWED-BY line that codex-review-run.ps1 printed (model, effort, fallback, reason).
    [string]$Reviewer,
    # The packet that round reviewed (prompt-rN.md). Its SHA-256 must match packet= in -Reviewer.
    [string]$PacketFile,
    # plan | diff | docs. A HIGH gate with no -GateKind is treated as a diff gate (closes only on an Astra round).
    [ValidateSet('', 'plan', 'diff', 'docs')][string]$GateKind = '',
    [ValidateSet('', 'blocker', 'incomplete_fix', 'fix_induced', 'scope_change', 'invalid_run')][string]$RerunReason = '',
    [string]$StatusFile,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'
$VerdictLine = '^\s*\**\s*(APPROVED WITH CHANGES|CHANGES REQUIRED|APPROVED)\s*\**\s*\.?\s*$'
# Exactly what codex-review-run.ps1 can print for a successful review: the two lane models, medium|high, fast tier.
$ReviewerLine = '^REVIEWED-BY model=(?<model>gpt-6\.2-astra|gpt-6\.2-sol) effort=(?<effort>medium|high) tier=fast route=(?<route>round1|high-closing|delta|verify-only|docs|low-risk|owner-ask) fallback=(?<fb>yes|no) reason=(?<reason>none|(?:stall>\d+s|rate-limit|exit-\d+)-on-gpt-6\.2-astra) seconds=\d+ tokens=\S+ header=ok label=(?<label>[A-Za-z0-9._-]+) round=(?<round>\d+) rev=(?<rev>[A-Za-z0-9._-]+) packet=(?<packet>[0-9a-f]{12}) out=(?<out>[0-9a-f]{12})$'

# `pwsh -File` passes "a,b" or "'a','b'" as ONE string: split lists on commas and strip quotes.
function Split-List([string[]]$v) { @($v | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().Trim("'").Trim('"') } | Where-Object { $_ }) }

function Get-Verdict([string]$text) {
    if (-not $text -or -not $text.Trim()) { return @{ verdict = $null; why = 'empty output' } }
    $lines = @($text -split "`r?`n" | Where-Object { $_.Trim() })
    $standalone = @($lines | Where-Object { $_ -match $VerdictLine })
    if ($lines[-1] -notmatch $VerdictLine) { return @{ verdict = $null; why = 'last line is not a verdict' } }
    $v = ([regex]::Match($lines[-1], $VerdictLine)).Groups[1].Value
    $distinct = @($standalone | ForEach-Object { ([regex]::Match($_, $VerdictLine)).Groups[1].Value } | Select-Object -Unique)
    if ($distinct.Count -gt 1) { return @{ verdict = $v; why = 'conflicting verdict lines' } }
    return @{ verdict = $v; why = '' }
}

function Get-RoundRecord {
    param([string]$Text, [int]$Exit, [string]$Cov, [int]$Untagged, [string[]]$Blk, [string[]]$Disp,
          [string[]]$Ev, [string]$Rev, [string]$EvRev, [string]$Who, [string]$OutFile, [string]$Risk, [string]$Kind, [string]$PkFile, [int]$RoundN)
    $why = @()
    if ($Exit -ne 0) { $why += "exit $Exit" }
    # Who reviewed (2.3.0): a round counts only with the WHOLE successful REVIEWED-BY line that codex-review-run.ps1
    # printed for THIS answer: its out= must be the SHA-256 (first 12 hex) of -OutputFile.
    $who = "$Who".Trim(); $whoModel = ''; $whoFallback = ''
    if (-not $who) { $why += 'no reviewer evidence (-Reviewer: paste the REVIEWED-BY line from codex-review-run.ps1)' }
    elseif ($who -notmatch $ReviewerLine) { $why += 'reviewer evidence is not a complete successful REVIEWED-BY line' }
    else {
        $whoModel = $Matches.model; $whoFallback = $Matches.fb
        $mm = $Matches
        if (($mm.fb -eq 'yes') -ne ($mm.reason -ne 'none')) { $why += 'reviewer evidence: fallback and reason disagree' }
        if ($mm.fb -eq 'yes' -and -not ($mm.model -eq 'gpt-6.2-sol' -and $mm.effort -eq 'high')) { $why += 'reviewer evidence: a fallback is always gpt-6.2-sol high' }
        # The line belongs to ONE round of ONE revision: the wrapper printed the -Round and -Revision it was
        # started with, and they must be the round and revision being logged here.
        if ([int]$mm.round -ne $RoundN) { $why += "reviewer evidence is for round $($mm.round), logging round $RoundN" }
        if ($mm.rev -cne $Rev) { $why += "reviewer evidence is for revision $($mm.rev), logging revision $Rev" }
        # ...and to ONE run: its label names the answer file, and out= is that file's hash.
        $leaf = if ($OutFile) { [IO.Path]::GetFileName($OutFile) } else { '' }
        if ($leaf -ne "$($mm.label).stdout.md") { $why += "reviewer evidence is for another run (label=$($mm.label), -OutputFile is $leaf)" }
        $have = if ($OutFile -and (Test-Path -LiteralPath $OutFile -PathType Leaf)) {
            ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes((Get-Item -LiteralPath $OutFile).FullName))) -replace '-', '').Substring(0, 12).ToLowerInvariant()
        } else { '' }
        if ($mm.out -ne $have) { $why += "reviewer evidence is for another answer (out=$($mm.out), -OutputFile is $have)" }
        # ...and to ONE packet: the line says which packet that model reviewed. With label, packet and answer all
        # matching, the line states a true fact about this round whatever folder it came from.
        if (-not $PkFile -or -not (Test-Path -LiteralPath $PkFile -PathType Leaf)) { $why += 'no -PacketFile (the packet this round reviewed) to check packet= against' }
        else {
            $havePk = ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes((Get-Item -LiteralPath $PkFile).FullName))) -replace '-', '').Substring(0, 12).ToLowerInvariant()
            if ($mm.packet -ne $havePk) { $why += "reviewer evidence is for another packet (packet=$($mm.packet), -PacketFile is $havePk)" }
        }
    }
    $vr = Get-Verdict $Text
    if ($vr.why) { $why += $vr.why }
    $verdict = $vr.verdict
    if ($Cov -ne 'complete') { $why += "coverage '$Cov' (must be complete)" }
    if ($Untagged -gt 0) { $why += "$Untagged untagged finding(s)" }
    $blk = @($Blk | Where-Object { $_ })
    if ($verdict -in 'APPROVED', 'APPROVED WITH CHANGES' -and $blk.Count) { $why += "$verdict with BLOCKING open" }
    if ($verdict -eq 'CHANGES REQUIRED' -and -not $blk.Count) { $why += 'CHANGES REQUIRED with no BLOCKING recorded' }
    $evIds = @($Ev | ForEach-Object { if ($_ -match '^([^=]+)=\s*\S') { $Matches[1].Trim() } })
    foreach ($d in $Disp) {
        if ($d -notmatch '^([^=]+)=(.+)$') { $why += "bad disposition '$d'"; continue }
        $id = $Matches[1].Trim(); $st = $Matches[2].Trim().ToUpper()
        if ($st -in 'NOT FIXED', 'NOT_FIXED', 'OPEN' -and $id -notin $blk) { $why += "$id is $st but not in -Blocking" }
        if ($st -in 'DISPUTED', 'DOWNGRADED' -and $id -notin $evIds) { $why += "$id $st without evidence" }
    }
    $taggedBlocking = [regex]::Matches(($Text -replace 'NON-BLOCKING', ''), '\bBLOCKING\b').Count
    if ($taggedBlocking -gt 0 -and -not $blk.Count -and -not $Disp.Count) { $why += 'output tags BLOCKING findings but none recorded' }
    if (-not @($Ev | Where-Object { $_ -match '\S' -and $_ -notmatch '^[^=]+=\s*$' }).Count) { $why += 'no evidence references' }
    if (@($Ev | Where-Object { $_ -match '^[^=]+=\s*$' }).Count) { $why += 'empty evidence reference' }
    if (-not $Rev) { $why += 'no revision' }
    elseif (-not $EvRev) { $why += 'no evidence revision' }
    elseif ($EvRev -ne $Rev) { $why += "evidence from $EvRev, reviewed $Rev" }
    $validity = if ($why.Count) { 'unverified' } else { 'valid' }
    # A HIGH diff gate closes only on an Astra round (2.3.0). A Sol round there, routed or fallback, is a valid
    # round that keeps the gate open until the closing Astra round. HIGH with no -GateKind is treated as diff.
    $held = ''
    if ($Risk -eq 'HIGH' -and $Kind -in '', 'diff' -and -not ($whoModel -eq 'gpt-6.2-astra' -and $whoFallback -eq 'no')) {
        $held = 'HIGH diff gate closes only on a gpt-6.2-astra round (send the closing round, -Route high-closing)'
    }
    [ordered]@{ verdict = $verdict; validity = $validity; why = ($why -join '; '); held = $held
        closed = ($validity -eq 'valid' -and -not $blk.Count -and -not $held) }
}

function Write-Round {
    param($P)
    if ($P.Risk -eq 'HIGH' -and -not $P.StatusFile) { throw 'HIGH gates must pass -StatusFile' }
    if (-not $P.Revision) { throw 'missing -Revision (sha or content hash)' }
    $text = if ($P.OutputFile -and (Test-Path -LiteralPath $P.OutputFile)) { Get-Content -LiteralPath $P.OutputFile -Raw } else { '' }
    $rec = Get-RoundRecord $text $P.ExitCode $P.Coverage $P.UntaggedFindings $P.Blocking $P.Dispositions $P.Evidence $P.Revision $P.EvidenceRevision "$($P.Reviewer)" "$($P.OutputFile)" "$($P.Risk)" "$($P.GateKind)" "$($P.PacketFile)" ([int]$P.Round)
    $entry = [ordered]@{
        ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        gate = $P.Gate; round = $P.Round; risk = $P.Risk; revision = $P.Revision; evidence_revision = $P.EvidenceRevision
        validity = $rec.validity; invalid_why = $rec.why; verdict = $rec.verdict; closed = $rec.closed; coverage = $P.Coverage
        blocking_open = @($P.Blocking); non_blocking = @($P.NonBlocking); dispositions = @($P.Dispositions)
        evidence = @($P.Evidence); tokens = $P.Tokens; rerun_reason = $P.RerunReason; output_file = $P.OutputFile
        reviewer = "$($P.Reviewer)"; packet_file = "$($P.PacketFile)"; gate_kind = "$($P.GateKind)"; held = $rec.held
    }
    $dir = Split-Path -Parent $P.LogFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Add-Content -LiteralPath $P.LogFile -Value ($entry | ConvertTo-Json -Compress -Depth 4) -Encoding utf8
    if ($P.StatusFile) {
        if (-not (Test-Path -LiteralPath $P.StatusFile)) {
            Set-Content -LiteralPath $P.StatusFile -Encoding utf8 -Value @("# STATUS: $($P.Gate)", '',
                '| Round | UTC | Revision | Validity | Verdict | BLOCKING open | Tokens | Rerun reason |',
                '|---|---|---|---|---|---|---|---|')
        }
        $blk = if ($entry.blocking_open.Count) { $entry.blocking_open -join ', ' } else { 'none' }
        $val = if ($rec.why) { "unverified ($($rec.why))" } elseif ($rec.held) { 'valid; gate held open: needs the closing Astra round' } else { 'valid' }
        # The Verdict cell names the reviewer: model + effort, why that lane, and the fallback reason when one fired.
        $who = ' [reviewer not recorded]'
        if ("$($P.Reviewer)".Trim()) {
            $who = if ("$($P.Reviewer)" -match 'model=(\S+)\s+effort=(\S+)') { "$($Matches[1]) $($Matches[2])" } else { "$($P.Reviewer)" }
            if ("$($P.Reviewer)" -match '\broute=(\S+)') { $who += "; route: $($Matches[1])" }
            if ("$($P.Reviewer)" -match 'fallback=yes\s+reason=(\S+)') { $who += "; fallback: $($Matches[1])" }
            $who = ' [' + ($who -replace '\|', '/') + ']'
        }
        Add-Content -LiteralPath $P.StatusFile -Encoding utf8 -Value "| $($P.Round) | $($entry.ts) | $($P.Revision) | $val | $($rec.verdict)$who | $blk | $($P.Tokens) | $($P.RerunReason) |"
    }
    return $entry
}

if ($SelfTest) {
    $script:fail = 0
    function Check($name, $cond) { if ($cond) { "PASS $name" } else { "FAIL $name"; $script:fail++ } }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("review-log-selftest-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    function Run($name, $out, $over) {
        $dir = if ($over.Dir) { $over.Dir } else { $tmp }; $lab = if ($over.Label) { $over.Label } else { $name }
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        $f = Join-Path $dir "$lab.stdout.md"; Set-Content -LiteralPath $f -Value $out -Encoding utf8
        $pkf = Join-Path $dir "$lab.packet.md"; Set-Content -LiteralPath $pkf -Value $(if ($over.PacketText) { $over.PacketText } else { "packet of $name" }) -Encoding utf8
        $p = @{ Gate = 'g'; Round = 1; Risk = 'MEDIUM'; Revision = 'r1'; EvidenceRevision = 'r1'; OutputFile = $f; ExitCode = 0
                Coverage = 'complete'; UntaggedFindings = 0; Blocking = @(); NonBlocking = @(); Dispositions = @()
                Evidence = @('all=tests ok'); Tokens = 1; RerunReason = ''; StatusFile = ''; PacketFile = $pkf; LogFile = (Join-Path $tmp 'log.jsonl')
                Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=none seconds=20 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}' }
        foreach ($k in $over.Keys) { if ($k -notin 'Dir', 'Label', 'PacketText') { $p[$k] = $over[$k] } }
        # {out} = the hash of THIS run's answer file, as codex-review-run.ps1 would print it.
        $h = ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($f))) -replace '-', '').Substring(0, 12).ToLowerInvariant()
        $hp = ([BitConverter]::ToString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($pkf))) -replace '-', '').Substring(0, 12).ToLowerInvariant()
        $p.Reviewer = "$($p.Reviewer)".Replace('{out}', $h).Replace('{label}', $lab).Replace('{packet}', $hp).Replace('{round}', "$($p.Round)").Replace('{rev}', "$($p.Revision)")
        Write-Round $p
    }
    $e = Run 'nb' "- F-1 NON-BLOCKING wording`nAPPROVED WITH CHANGES" @{ NonBlocking = @('F-1') }
    Check 'non-blocker-only closes' ($e.validity -eq 'valid' -and $e.closed)
    $e = Run 'prose' "Do not mark this APPROVED yet" @{}
    Check 'verdict inside prose is unverified' ($e.validity -eq 'unverified')
    $e = Run 'conflict' "APPROVED`nmore text`nCHANGES REQUIRED" @{ Blocking = @('F-1') }
    Check 'conflicting verdict lines are unverified' ($e.validity -eq 'unverified')
    $e = Run 'contra' "- F-1 BLOCKING bug`nAPPROVED" @{ Blocking = @('F-1') }
    Check 'APPROVED with BLOCKING open is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'crnone' "CHANGES REQUIRED" @{}
    Check 'CHANGES REQUIRED with no blocker is unverified' ($e.validity -eq 'unverified')
    $e = Run 'omitted' "- F-7 BLOCKING race`nAPPROVED WITH CHANGES" @{}
    Check 'BLOCKING in output but not recorded is unverified' ($e.validity -eq 'unverified')
    $e = Run 'empty' '' @{}
    Check 'empty output is unverified' ($e.validity -eq 'unverified')
    $e = Run 'exit' "CHANGES REQUIRED" @{ ExitCode = 124; Blocking = @('F-1') }
    Check 'non-zero exit is unverified' ($e.validity -eq 'unverified')
    $e = Run 'untag' "APPROVED" @{ UntaggedFindings = 2 }
    Check 'untagged findings are unverified' ($e.validity -eq 'unverified')
    $e = Run 'incomp' "APPROVED" @{ Coverage = 'incomplete' }
    Check 'incomplete coverage is unverified' ($e.validity -eq 'unverified')
    $e = Run 'nocov' "APPROVED" @{ Coverage = '' }
    Check 'unstated coverage is unverified' ($e.validity -eq 'unverified')
    $e = Run 'noev' "APPROVED" @{ Evidence = @() }
    Check 'missing evidence is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'staleev' "APPROVED" @{ EvidenceRevision = 'r0' }
    Check 'evidence from another revision is unverified' ($e.validity -eq 'unverified')
    $e = Run 'noevrev' "APPROVED" @{ EvidenceRevision = '' }
    Check 'omitted evidence revision is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'emptyref' "- F-2 BLOCKING`nAPPROVED WITH CHANGES" @{ Dispositions = @('F-2=DISPUTED'); Evidence = @('F-2=') }
    Check 'empty evidence reference is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'nf' "- F-2 BLOCKING`nCHANGES REQUIRED" @{ Blocking = @('F-3'); Dispositions = @('F-2=NOT FIXED') }
    Check 'NOT FIXED outside -Blocking is unverified' ($e.validity -eq 'unverified')
    $e = Run 'disp' "- F-2 BLOCKING`nAPPROVED WITH CHANGES" @{ Dispositions = @('F-2=DISPUTED') }
    Check 'DISPUTED without evidence is unverified' ($e.validity -eq 'unverified')
    $e = Run 'dispok' "- F-2 BLOCKING`nAPPROVED WITH CHANGES" @{ Dispositions = @('F-2=DISPUTED'); Evidence = @('F-2=app/x.py:40 guards it') }
    Check 'DISPUTED with evidence can close' ($e.validity -eq 'valid' -and $e.closed)
    $e = Run 'budget' "- F-9 BLOCKING`nCHANGES REQUIRED" @{ Round = 6; Blocking = @('F-9') }
    Check 'open blocker past budget keeps looping' ($e.validity -eq 'valid' -and -not $e.closed)
    $threw = $false; try { Run 'high' "APPROVED" @{ Risk = 'HIGH' } | Out-Null } catch { $threw = $true }
    Check 'HIGH without -StatusFile refuses' $threw
    $threw = $false; try { Run 'norev' "APPROVED" @{ Revision = '' } | Out-Null } catch { $threw = $true }
    Check 'missing revision refuses' $threw
    $st = Join-Path $tmp 'STATUS.md'
    Run 'hi' "- F-1 BLOCKING`nCHANGES REQUIRED" @{ Risk = 'HIGH'; StatusFile = $st; Blocking = @('F-1'); Dispositions = @('F-0=FIXED') } | Out-Null
    $last = (Get-Content -LiteralPath (Join-Path $tmp 'log.jsonl'))[-1] | ConvertFrom-Json
    Check 'logger writes validity, dispositions, evidence, revision' ($last.validity -eq 'valid' -and $last.dispositions[0] -eq 'F-0=FIXED' -and $last.evidence[0] -eq 'all=tests ok' -and $last.revision -eq 'r1')
    Check 'HIGH writes a STATUS row' ((Get-Content -LiteralPath $st)[-1] -match '^\| 1 \|.*\| F-1 \|')
    Check 'STATUS Verdict cell names the routed reviewer' ((Get-Content -LiteralPath $st)[-1] -match '\| CHANGES REQUIRED \[gpt-6\.2-astra medium; route: round1\] \| F-1 \|')
    $rb = 'REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=round1 fallback=yes reason=stall>180s-on-gpt-6.2-astra seconds=21 tokens=9,412 header=ok label={label} round={round} rev={rev} packet={packet} out={out}'
    Run 'who' "- F-1 BLOCKING`nCHANGES REQUIRED" @{ Risk = 'HIGH'; StatusFile = $st; Blocking = @('F-1'); Reviewer = $rb } | Out-Null
    $last = (Get-Content -LiteralPath (Join-Path $tmp 'log.jsonl'))[-1] | ConvertFrom-Json
    Check 'logger records the reviewer line' ($last.reviewer -match '^REVIEWED-BY model=gpt-6\.2-sol .* out=[0-9a-f]{12}$' -and $last.validity -eq 'valid')
    Check 'STATUS Verdict cell names model, effort, route and fallback reason' ((Get-Content -LiteralPath $st)[-1] -match '\| CHANGES REQUIRED \[gpt-6\.2-sol high; route: round1; fallback: stall>180s-on-gpt-6\.2-astra\] \| F-1 \|')
    $e = Run 'nowho' "APPROVED" @{ Reviewer = '' }
    Check 'no reviewer evidence is unverified (legacy call still runs)' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'no reviewer evidence')
    $e = Run 'unvwho' "APPROVED" @{ Reviewer = 'UNVERIFIED model=gpt-6.2-sol effort=high tier=fast route=delta fallback=no reason=none seconds=180 tokens=unavailable header=ok label={label} round={round} rev={rev} packet={packet} out={out} why=stall>180s' }
    Check 'an UNVERIFIED wrapper line is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'textwho' "APPROVED" @{ Reviewer = 'astra reviewed it' }
    Check 'arbitrary reviewer text is unverified' ($e.validity -eq 'unverified')
    $e = Run 'minimal' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=x effort=x route=x fallback=no header=ok' }
    Check 'a minimal look-alike reviewer record is unverified' ($e.validity -eq 'unverified' -and -not $e.closed)
    $e = Run 'badhdr' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=none seconds=9 tokens=1 header=MISMATCH(got=x/y) label={label} round={round} rev={rev} packet={packet} out={out}' }
    Check 'reviewer line without header=ok is unverified' ($e.validity -eq 'unverified')
    $e = Run 'noroute' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}' }
    Check 'reviewer line without a route is unverified' ($e.validity -eq 'unverified')
    $e = Run 'fbnoreason' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=round1 fallback=yes reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}' }
    Check 'fallback with no reason is unverified' ($e.validity -eq 'unverified')
    $e = Run 'reasonnofb' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=stall>9s-on-gpt-6.2-astra seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}' }
    Check 'a reason with fallback=no is unverified' ($e.validity -eq 'unverified')
    $e = Run 'swapped' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out=0123456789ab' }
    Check 'a genuine line from ANOTHER answer (out= differs) is unverified' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'another answer')
    Run 'hinowho' "APPROVED" @{ Risk = 'HIGH'; StatusFile = $st; Reviewer = '' } | Out-Null
    Check 'STATUS row never shows a bare verdict' ((Get-Content -LiteralPath $st)[-1] -match '\| APPROVED \[reviewer not recorded\] \|')
    $std = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}'
    $e = Run 'twin-a' "APPROVED" @{ Reviewer = $std }
    $lineA = ((Get-Content -LiteralPath (Join-Path $tmp 'log.jsonl'))[-1] | ConvertFrom-Json).reviewer
    $e = Run 'twin-b' "APPROVED" @{ Reviewer = $lineA }
    Check 'genuine line from another run is unverified even when both answers are byte-identical' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'another run' -and $e.invalid_why -notmatch 'another answer')
    $e = Run 'tierstd' "APPROVED" @{ Reviewer = $std.Replace('tier=fast', 'tier=standard') }
    Check 'a tier the wrapper cannot print is unverified' ($e.validity -eq 'unverified')
    $e = Run 'efflow' "APPROVED" @{ Reviewer = $std.Replace('effort=medium', 'effort=low') }
    Check 'an effort the wrapper cannot print is unverified' ($e.validity -eq 'unverified')
    $e = Run 'othermodel' "APPROVED" @{ Reviewer = $std.Replace('gpt-6.2-astra', 'gpt-5.6-terra') }
    Check 'a model outside the two lanes is unverified' ($e.validity -eq 'unverified')
    $e = Run 'fbastra' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=yes reason=stall>9s-on-gpt-6.2-astra seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}' }
    Check 'a fallback that claims to be Astra is unverified' ($e.validity -eq 'unverified')
    # Replay across folders: same label, byte-identical answers, different packets.
    $e = Run 'xa' "APPROVED" @{ Dir = (Join-Path $tmp 'gateA'); Label = 'response-r1'; PacketText = 'packet of gate A'; Reviewer = $std }
    $lineXA = ((Get-Content -LiteralPath (Join-Path $tmp 'log.jsonl'))[-1] | ConvertFrom-Json).reviewer
    Check 'a round in its own folder with matching label, packet and answer is valid' ($e.validity -eq 'valid')
    $e = Run 'xb' "APPROVED" @{ Dir = (Join-Path $tmp 'gateB'); Label = 'response-r1'; PacketText = 'packet of gate B'; Reviewer = $lineXA }
    Check 'replay across folders with the same label and answer bytes is unverified (another packet)' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'another packet' -and $e.invalid_why -notmatch 'another run|another answer')
    $e = Run 'nopk' "APPROVED" @{ PacketFile = '' }
    Check 'no -PacketFile is unverified' ($e.validity -eq 'unverified' -and $e.invalid_why -match 'no -PacketFile')
    $e = Run 'nopkfield' "APPROVED" @{ Reviewer = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=round1 fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} out={out}' }
    Check 'a reviewer line with no packet= field is unverified' ($e.validity -eq 'unverified')
    # The round and the revision claimed to the logger must be the ones the wrapper ran with.
    $e = Run 'rr-ok' "APPROVED" @{ Round = 3; Revision = 'sha3'; EvidenceRevision = 'sha3'; Reviewer = $std }
    $lineR3 = ((Get-Content -LiteralPath (Join-Path $tmp 'log.jsonl'))[-1] | ConvertFrom-Json).reviewer
    Check 'a line for round 3 of revision sha3 logs as valid for round 3 of sha3' ($e.validity -eq 'valid' -and $e.closed -and $lineR3 -match ' round=3 rev=sha3 ')
    $e = Run 'rr-ok' "APPROVED" @{ Round = 4; Revision = 'sha3'; EvidenceRevision = 'sha3'; Reviewer = $lineR3 }
    Check 'same line, same packet and answer, but claimed as round 4: unverified, gate stays open' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'for round 3, logging round 4' -and $e.invalid_why -notmatch 'another')
    $e = Run 'rr-ok' "APPROVED" @{ Round = 3; Revision = 'sha9'; EvidenceRevision = 'sha9'; Reviewer = $lineR3 }
    Check 'same line, same packet and answer, but claimed for revision sha9: unverified, gate stays open' ($e.validity -eq 'unverified' -and -not $e.closed -and $e.invalid_why -match 'for revision sha3, logging revision sha9' -and $e.invalid_why -notmatch 'another')
    # HIGH diff gates close only on an Astra round.
    $sol = 'REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=delta fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}'
    $fb = 'REVIEWED-BY model=gpt-6.2-sol effort=high tier=fast route=high-closing fallback=yes reason=stall>210s-on-gpt-6.2-astra seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}'
    $closing = 'REVIEWED-BY model=gpt-6.2-astra effort=medium tier=fast route=high-closing fallback=no reason=none seconds=9 tokens=1 header=ok label={label} round={round} rev={rev} packet={packet} out={out}'
    $e = Run 'hd-sol' "APPROVED" @{ Risk = 'HIGH'; GateKind = 'diff'; StatusFile = $st; Reviewer = $sol }
    Check 'HIGH diff: a clean Sol delta is valid but leaves the gate open' ($e.validity -eq 'valid' -and -not $e.closed -and $e.held)
    Check 'STATUS row says the gate is held open' ((Get-Content -LiteralPath $st)[-1] -match 'valid; gate held open')
    $e = Run 'hd-fb1' "APPROVED" @{ Risk = 'HIGH'; GateKind = 'diff'; StatusFile = $st; Reviewer = $fb }
    Check 'HIGH diff: a clean first closing fallback leaves the gate open' ($e.validity -eq 'valid' -and -not $e.closed -and $e.held)
    $e = Run 'hd-fb2' "APPROVED" @{ Risk = 'HIGH'; GateKind = 'diff'; StatusFile = $st; Round = 2; Reviewer = $fb }
    Check 'HIGH diff: a second closing fallback on the same revision still leaves it open' ($e.validity -eq 'valid' -and -not $e.closed -and $e.held)
    $e = Run 'hd-astra' "APPROVED" @{ Risk = 'HIGH'; GateKind = 'diff'; StatusFile = $st; Round = 3; Reviewer = $closing }
    Check 'HIGH diff: a clean Astra closing round closes it' ($e.validity -eq 'valid' -and $e.closed -and -not $e.held)
    $e = Run 'hd-nokind' "APPROVED" @{ Risk = 'HIGH'; StatusFile = $st; Reviewer = $sol }
    Check 'HIGH with no -GateKind is treated as a diff gate' ($e.validity -eq 'valid' -and -not $e.closed)
    $e = Run 'hp-sol' "APPROVED" @{ Risk = 'HIGH'; GateKind = 'plan'; StatusFile = $st; Reviewer = $sol }
    Check 'HIGH plan gate may close on a Sol round' ($e.validity -eq 'valid' -and $e.closed)
    $e = Run 'md-sol' "APPROVED" @{ Risk = 'MEDIUM'; GateKind = 'diff'; Reviewer = $sol }
    Check 'MEDIUM diff gate may close on a Sol round' ($e.validity -eq 'valid' -and $e.closed)
    Remove-Item -LiteralPath $tmp -Recurse -Force
    if ($script:fail) { "SELFTEST FAILED ($script:fail)"; exit 1 } else { 'SELFTEST OK'; exit 0 }
}

foreach ($req in 'Gate', 'Round', 'OutputFile') { if (-not $PSBoundParameters.ContainsKey($req)) { throw "missing -$req" } }
if (-not $LogFile) {
    if (-not $PacketRoot) { throw 'pass -PacketRoot or -LogFile' }
    $LogFile = Join-Path $PacketRoot 'codex-packets\review-log.jsonl'
}
$e = Write-Round @{ Gate = $Gate; Round = $Round; Risk = $Risk; Revision = $Revision; EvidenceRevision = $EvidenceRevision
    OutputFile = $OutputFile; ExitCode = $ExitCode; Coverage = $Coverage; UntaggedFindings = $UntaggedFindings
    Blocking = (Split-List $Blocking); NonBlocking = (Split-List $NonBlocking); Dispositions = (Split-List $Dispositions)
    Evidence = (Split-List $Evidence); Tokens = $Tokens; Reviewer = $Reviewer; PacketFile = $PacketFile; GateKind = $GateKind; RerunReason = $RerunReason
    StatusFile = $StatusFile; LogFile = $LogFile }
$by = if ("$Reviewer" -match 'model=(\S+)\s+effort=(\S+)') { "$($Matches[1])/$($Matches[2])" } else { 'not-recorded' }
if ("$Reviewer" -match '\broute=(\S+)') { $by += " route=$($Matches[1])" }
if ("$Reviewer" -match 'fallback=yes\s+reason=(\S+)') { $by += " fallback=$($Matches[1])" }
"review-log: gate=$Gate round=$Round validity=$($e.validity) verdict=$($e.verdict) reviewer=$by closed=$($e.closed)$(if ($e.invalid_why) { " why=$($e.invalid_why)" })$(if ($e.held) { " held=$($e.held)" })"
