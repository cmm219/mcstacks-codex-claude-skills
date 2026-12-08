<#
Resolve the Codex CLI that codex-readonly-review runs (Windows).

Candidates are <Root>\<hash>\codex.exe (one level down) plus the -Extra single files
(default: %LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe). The stale copy that sits
directly in <Root> is ignored. The highest `codex --version` wins (not the newest file
time: a recently copied old build must not win). Version order: x.y.z, then
alpha < beta < rc < release, then the prerelease numbers. A candidate whose version
string has any other shape is skipped with a warning. Candidates reporting the identical
version string are the same build, so the newest of those is used; two different builds
tying on version order is ambiguous and stops with a diagnostic.

Returns the chosen path on stdout and prints "resolve-codex: using ..." to the host.
Throws (script-terminating) when nothing usable is found. Never falls back to the
standalone 0.144.3 CLI, which rejects gpt-6-astra with a 400.

-SelfTest checks the version ordering on fixed strings and exits 0 (pass) or 1 (fail).
#>
param(
    [string]$Root = (Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'),
    # Extra single-file candidates. Default: the second self-updating install that both
    # PowerShell and Git Bash find first on PATH (codex-cli 0.162.1 on 2026-10-11).
    [string[]]$Extra = @(Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin\codex.exe'),
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'

function Get-VersionKey([string]$raw) {
    # Accepts the WHOLE string as "[codex-cli ]x.y.z[-alpha|beta|rc[.n[.m]]]", e.g. "codex-cli 0.162.1",
    # "0.162.0-alpha.17.2". Anything else (4-part versions, other prefixes) returns $null.
    if ($raw -notmatch '^(?:codex-cli\s+)?(\d+)\.(\d+)\.(\d+)(?:-(alpha|beta|rc)(?:\.(\d+))?(?:\.(\d+))?)?\s*$') { return $null }
    $g = @($Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5], $Matches[6])
    $rank = switch ($g[3]) { 'alpha' { 1 } 'beta' { 2 } 'rc' { 3 } default { 4 } }
    $n1 = if ($g[4]) { [int]$g[4] } else { 0 }
    $n2 = if ($g[5]) { [int]$g[5] } else { 0 }
    '{0:D6}.{1:D6}.{2:D6}.{3}.{4:D6}.{5:D6}' -f [int]$g[0], [int]$g[1], [int]$g[2], $rank, $n1, $n2
}

if ($SelfTest) {
    $ascending = 'codex-cli 0.9.0', '0.10.0', '0.162.0-alpha.17.1', '0.162.0-alpha.17.2', '0.162.1',
                 '0.163.0-alpha.99', '0.163.0-beta.1', '0.163.0-rc.1', '0.163.0', '0.163.1', '1.0.0'
    $keys = $ascending | ForEach-Object { Get-VersionKey $_ }
    $ok = $true
    for ($i = 1; $i -lt $keys.Count; $i++) {
        if (-not ($keys[$i - 1] -lt $keys[$i])) { $ok = $false; Write-Host "FAIL order: $($ascending[$i - 1]) !< $($ascending[$i])" }
    }
    foreach ($bad in '0.163', '0.163.0-nightly.3', 'codex-cli', '', '0.163.0.1', 'codex 0.163.0', 'v0.163.0') {
        if ($null -ne (Get-VersionKey $bad)) { $ok = $false; Write-Host "FAIL: '$bad' should be rejected" }
    }
    Write-Host ($(if ($ok) { 'SELFTEST PASS' } else { 'SELFTEST FAIL' }))
    exit ([int](-not $ok))
}

$paths = @()
if (Test-Path -LiteralPath $Root -PathType Container) {
    $paths += Get-ChildItem -LiteralPath $Root -Directory |
        ForEach-Object { Join-Path $_.FullName 'codex.exe' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
}
$paths += $Extra | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }
if (-not $paths) {
    throw "resolve-codex: no Codex CLI found under $Root\<hash>\ or in: $($Extra -join ', '). Open the Codex app so it installs its CLI."
}

$found = foreach ($exe in $paths) {
    try { $raw = "$(& $exe --version 2>$null | Select-Object -First 1)".Trim() }
    catch { Write-Warning "resolve-codex: skipping $exe (cannot run: $($_.Exception.Message))"; continue }
    $key = Get-VersionKey $raw
    if (-not $key) { Write-Warning "resolve-codex: skipping $exe (unsupported version string '$raw')"; continue }
    [pscustomobject]@{ Path = $exe; Raw = $raw; Key = $key; Mtime = (Get-Item -LiteralPath $exe).LastWriteTime }
}

if (-not $found) {
    throw "resolve-codex: no runnable Codex CLI among: $($paths -join ', '). Do NOT fall back to the standalone 0.144.3: it rejects gpt-6-astra."
}

$topKey = ($found | Sort-Object Key -Descending | Select-Object -First 1).Key
$top = @($found | Where-Object Key -eq $topKey)
if (@($top.Raw | Sort-Object -Unique).Count -gt 1) {
    throw "resolve-codex: ambiguous top version among: $(($top | ForEach-Object { "$($_.Path) [$($_.Raw)]" }) -join '; ')"
}
$pick = $top | Sort-Object Mtime -Descending | Select-Object -First 1

if (-not (Test-Path -LiteralPath $pick.Path -PathType Leaf)) {
    throw "resolve-codex: $($pick.Path) vanished after selection (app update in progress?). Re-run once."
}
Write-Host "resolve-codex: using $($pick.Path) [$($pick.Raw)]"
$pick.Path
