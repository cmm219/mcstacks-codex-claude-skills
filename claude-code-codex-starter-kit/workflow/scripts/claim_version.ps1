# Claims the next version above origin/main and every open PR's VERSION,
# writes VERSION and seeds a CHANGELOG.md entry. The only way to bump VERSION.
# Usage: pwsh scripts/claim_version.ps1 -Type micro|patch|minor|major -Slug <what> [-DryRun]

[CmdletBinding()]
param(
    [ValidateSet('micro', 'patch', 'minor', 'major')]
    [string]$Type = 'micro',
    [string]$Slug = '',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'version_helpers.ps1')

$repoRoot = Get-RepoRoot
Update-Origin
$branch = (& git rev-parse --abbrev-ref HEAD).Trim()
$base = Get-BaseVersion
$claimed = @(Get-OpenPRVersions -ExcludeHeadRef $branch)
$candidate = Bump-Version -Current (Max-Version -Versions (@($base) + $claimed)) -BumpType $Type

if (-not $DryRun) {
    # Validate and prepare both files before touching either, so a bad CHANGELOG
    # never leaves VERSION changed on its own.
    $versionPath = Join-Path $repoRoot 'VERSION'
    $changelogPath = Join-Path $repoRoot 'CHANGELOG.md'
    if (-not (Test-Path -LiteralPath $changelogPath)) { throw 'CHANGELOG.md not found; create it with a "## [Unreleased]" heading first.' }
    $changelog = Get-Content -LiteralPath $changelogPath -Raw -ErrorAction Stop
    $marker = [regex]::Match($changelog, '(?m)^## \[Unreleased\]\r?\n(\r?\n)?')
    if (-not $marker.Success) { throw 'CHANGELOG.md has no "## [Unreleased]" heading.' }
    $newChangelog = $null
    if ($changelog -notmatch "(?m)^## \[$([regex]::Escape($candidate))\]") {
        $today = Get-Date -Format 'yyyy-MM-dd'
        $text = if ($Slug) { $Slug } else { 'describe the change' }
        $stub = "## [$candidate] - $today`n`n### Changed`n- TODO: $text`n`n"
        $at = $marker.Index + $marker.Length
        $newChangelog = $changelog.Substring(0, $at) + $stub + $changelog.Substring($at)
    }
    # $ErrorActionPreference is 'Stop' above; -ErrorAction Stop is repeated here so the rollback
    # below is reached on any write failure even if that preference is ever changed.
    $previousVersion = if (Test-Path -LiteralPath $versionPath) { Get-Content -LiteralPath $versionPath -Raw -ErrorAction Stop } else { $null }
    Set-Content -LiteralPath $versionPath -Value $candidate -NoNewline -ErrorAction Stop
    if ($null -ne $newChangelog) {
        try {
            Set-Content -LiteralPath $changelogPath -Value $newChangelog -NoNewline -ErrorAction Stop
        } catch {
            if ($null -ne $previousVersion) { Set-Content -LiteralPath $versionPath -Value $previousVersion -NoNewline -ErrorAction Stop } else { Remove-Item -LiteralPath $versionPath -Force -ErrorAction Stop }
            throw
        }
    }
}

Write-Output $candidate
