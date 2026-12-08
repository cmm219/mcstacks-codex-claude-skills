# Keeps startup-loaded control files small (they load into every session).
# Budgets: STATE <= 50, TASKS <= 35 (3-5 items under "## Current Focus"),
# CODEX_GUARDRAILS <= 80, repo CLAUDE.md <= 150 physical lines; STATE
# "## Handoffs" holds exactly one Latest and one Prior link.
# -NotesRoot is the project's notes folder (the one that holds control/). If it
# is omitted, the script reads `write_path:` from the repo CLAUDE.md and expands
# `<vault_path>` from the NOTES_VAULT environment variable.
# Exit: 0 pass, 1 over budget, 3 notes folder not found (unavailable).

[CmdletBinding()]
param(
    [string]$NotesRoot = '',
    [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'

if (-not $NotesRoot) {
    $claudeMd = Join-Path $RepoRoot 'CLAUDE.md'
    if (Test-Path -LiteralPath $claudeMd) {
        $line = Get-Content -LiteralPath $claudeMd | Where-Object { $_ -match '^\s*write_path:\s*(.+)$' } | Select-Object -First 1
        if ($line -and $line -match '^\s*write_path:\s*(.+)$') {
            $candidate = $Matches[1].Trim()
            if ($env:NOTES_VAULT) { $candidate = $candidate.Replace('<vault_path>', $env:NOTES_VAULT) }
            if ($candidate -notmatch '<vault_path>' -and (Test-Path -LiteralPath $candidate)) { $NotesRoot = $candidate }
        }
    }
    if (-not $NotesRoot) {
        Write-Output 'UNAVAILABLE: notes folder not found; pass -NotesRoot or set NOTES_VAULT'
        exit 3
    }
}

$state = Join-Path $NotesRoot 'control/STATE.md'
$tasks = Join-Path $NotesRoot 'control/TASKS.md'
$checks = @(
    @{ Path = $state; Name = 'STATE.md'; Max = 50 },
    @{ Path = $tasks; Name = 'TASKS.md'; Max = 35 },
    @{ Path = (Join-Path $NotesRoot 'control/CODEX_GUARDRAILS.md'); Name = 'CODEX_GUARDRAILS.md'; Max = 80 },
    @{ Path = (Join-Path $RepoRoot 'CLAUDE.md'); Name = 'CLAUDE.md'; Max = 150 }
)

$failed = $false
foreach ($c in $checks) {
    if (-not (Test-Path -LiteralPath $c.Path)) {
        Write-Output "FAIL: $($c.Name) missing at $($c.Path)"
        $failed = $true
        continue
    }
    # Physical lines, blanks and frontmatter included.
    $count = @(Get-Content -LiteralPath $c.Path).Count
    if ($count -gt $c.Max) {
        Write-Output "FAIL: $($c.Name) has $count lines (limit $($c.Max)); move detail out and link it"
        $failed = $true
    } else {
        Write-Output "OK $($c.Name): $count/$($c.Max)"
    }
}

function Get-Section([string]$Path, [string]$Heading) {
    # Lines under "## <Heading>" up to the next "## " heading; $null if absent.
    $lines = @(Get-Content -LiteralPath $Path)
    $start = [array]::IndexOf($lines, "## $Heading")
    if ($start -lt 0) { return $null }
    $out = @()
    for ($i = $start + 1; $i -lt $lines.Count -and -not $lines[$i].StartsWith('## '); $i++) { $out += $lines[$i] }
    return , $out
}

if (Test-Path -LiteralPath $tasks) {
    $section = Get-Section $tasks 'Current Focus'
    if ($null -eq $section) {
        Write-Output "FAIL: TASKS.md has no '## Current Focus' section"
        $failed = $true
    } else {
        $focus = @($section | Where-Object { $_ -match '^- ' }).Count
        if ($focus -lt 3 -or $focus -gt 5) {
            Write-Output "FAIL: TASKS.md Current Focus has $focus items; keep 3-5"
            $failed = $true
        } else {
            Write-Output "OK TASKS.md focus items: $focus"
        }
    }
}

if (Test-Path -LiteralPath $state) {
    # Exactly two handoff links: one Latest, one Prior, nothing else in the section.
    $section = Get-Section $state 'Handoffs'
    $items = @($section | Where-Object { $_ -match '^\s*- ' })
    $other = @($section | Where-Object { $_.Trim() -ne '' -and $_ -notmatch '^\s*- ' })
    $latestMatch = [regex]::Match((($items | Where-Object { $_ -match '^- Latest: ' }) -join "`n"), '^- Latest: \[\[([^\]]+)\]\]\s*$')
    $priorMatch = [regex]::Match((($items | Where-Object { $_ -match '^- Prior: ' }) -join "`n"), '^- Prior: \[\[([^\]]+)\]\]\s*$')
    if ($null -eq $section -or -not $latestMatch.Success -or -not $priorMatch.Success -or $items.Count -ne 2 -or $other.Count -gt 0) {
        Write-Output "FAIL: STATE.md '## Handoffs' must hold exactly '- Latest: [[...]]' and '- Prior: [[...]]' and nothing else (found $($items.Count) items, $($other.Count) other lines)"
        $failed = $true
    } elseif ($latestMatch.Groups[1].Value -eq $priorMatch.Groups[1].Value) {
        # Two distinct notes; '[[none-yet]]' is the one bootstrap placeholder for Prior before a second session exists.
        Write-Output "FAIL: STATE.md handoffs Latest and Prior point at the same note; Prior is '[[none-yet]]' until a second session note exists"
        $failed = $true
    } else {
        Write-Output 'OK STATE.md handoffs: Latest + Prior'
    }
}

foreach ($file in @($state, $tasks)) {
    if (-not (Test-Path -LiteralPath $file)) { continue }
    $text = Get-Content -LiteralPath $file -Raw
    foreach ($heading in @('## Recent Notes', '## Recently Done')) {
        if ($text.Contains($heading)) {
            Write-Output "FAIL: $(Split-Path $file -Leaf) contains '$heading'; control files point to history, they don't hold it"
            $failed = $true
        }
    }
}

if ($failed) { exit 1 }
Write-Output 'Control hygiene passed.'
exit 0
