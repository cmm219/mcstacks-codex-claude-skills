# Fails if VERSION at -Sha is not above origin/main, collides with another open
# PR, or has no filled-in CHANGELOG.md entry. A PR whose every changed file
# ends in .md may keep main's VERSION.
# Reads everything at -Sha through git, never the working tree. Run from the
# repo root (run_tests.ps1 -Ship does). Exit: 0 unique, 2 not bumped, 3 claimed, 1 error.

[CmdletBinding()]
param(
    [string]$Sha = 'HEAD',
    [string]$HeadRef = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'version_helpers.ps1')

try {
    $null = Get-RepoRoot
    Update-Origin
    $commit = (& git rev-parse --verify "$Sha^{commit}" 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "Unknown commit '$Sha'." }
    $commit = $commit.Trim()
    if (-not $HeadRef) { $HeadRef = (& git rev-parse --abbrev-ref HEAD).Trim() }

    $local = Read-VersionAt $commit
    if ($null -eq $local) { throw "No VERSION file at $commit." }
    $changelog = (@(& git show "${commit}:CHANGELOG.md" 2>$null) -join "`n")
    if ($LASTEXITCODE -ne 0) { throw "No CHANGELOG.md at $commit." }
    $base = Get-BaseVersion
    $claimed = @(Get-OpenPRVersions -ExcludeHeadRef $HeadRef)
} catch {
    Write-Output "ERROR: $($_.Exception.Message)"
    exit 1
}

# The version must have its own, filled-in CHANGELOG entry (claim_version seeds a TODO stub).
$entry = [regex]::Match($changelog, "(?ms)^## \[$([regex]::Escape($local))\][^\n]*\n(.*?)(?=^## \[|\z)")
if (-not $entry.Success) {
    Write-Output "FAIL: CHANGELOG.md has no '## [$local]' entry"
    exit 2
}
if ($entry.Groups[1].Value -match 'TODO:') {
    Write-Output "FAIL: CHANGELOG.md entry for $local still has the claim_version TODO stub"
    exit 2
}
# "Filled in" means at least one bullet with real text, not just headings or blank lines.
$bullets = @($entry.Groups[1].Value -split "`n" | Where-Object { $_ -match '^\s*[-*]\s+\S' })
if ($bullets.Count -eq 0) {
    Write-Output "FAIL: CHANGELOG.md entry for $local has no bullet describing the change"
    exit 2
}

$comparison = Compare-Versions $local $base
if ($comparison -eq 0) {
    $changed = Get-ChangedFiles -Sha $commit
    if ($changed.Ok -and (Test-DocsOnlyChange $changed.Files)) {
        Write-Output "VERSION $local unchanged - docs-only change, bump exempt"
        exit 0
    }
    Write-Output "FAIL: VERSION ($local) equals origin/main - claim one with scripts/claim_version.ps1 (only all-.md changes are exempt)"
    exit 2
}
if ($comparison -lt 0) {
    Write-Output "FAIL: VERSION ($local) is below origin/main ($base) - re-run scripts/claim_version.ps1"
    exit 2
}
if ($claimed -contains $local) {
    Write-Output "FAIL: VERSION ($local) is already claimed by another open PR - re-run scripts/claim_version.ps1"
    exit 3
}

Write-Output "VERSION $local is unique (origin/main $base; other open PRs: $(if ($claimed) { $claimed -join ', ' } else { 'none' }))"
exit 0
