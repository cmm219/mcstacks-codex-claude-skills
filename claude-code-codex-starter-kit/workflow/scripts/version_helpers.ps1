# Version helpers shared by claim_version.ps1 and check_version_unique.ps1.
# Local-only (no hosted CI). Adapted from the author's project template. Every lookup fails closed:
# an unreadable base, PR list or
# changed-file list is an error, never "no claims".

$ErrorActionPreference = 'Stop'
$script:DefaultBranch = 'main'

function Assert-Version {
    param([string]$Version)
    if ($Version -notmatch '^\d+\.\d+\.\d+\.\d+$') {
        throw "Invalid VERSION '$Version'. Expected MAJOR.MINOR.PATCH.MICRO."
    }
}

function Compare-Versions {
    param([string]$A, [string]$B)
    Assert-Version $A
    Assert-Version $B
    $pa = $A -split '\.' | ForEach-Object { [int]$_ }
    $pb = $B -split '\.' | ForEach-Object { [int]$_ }
    for ($i = 0; $i -lt 4; $i++) {
        if ($pa[$i] -lt $pb[$i]) { return -1 }
        if ($pa[$i] -gt $pb[$i]) { return 1 }
    }
    return 0
}

function Bump-Version {
    param([string]$Current, [ValidateSet('micro', 'patch', 'minor', 'major')][string]$BumpType)
    Assert-Version $Current
    $parts = $Current -split '\.' | ForEach-Object { [int]$_ }
    switch ($BumpType) {
        'micro' { $parts[3] += 1 }
        'patch' { $parts[2] += 1; $parts[3] = 0 }
        'minor' { $parts[1] += 1; $parts[2] = 0; $parts[3] = 0 }
        'major' { $parts[0] += 1; $parts[1] = 0; $parts[2] = 0; $parts[3] = 0 }
    }
    return ($parts -join '.')
}

function Max-Version {
    param([string[]]$Versions)
    $max = $null
    foreach ($version in $Versions) {
        if ([string]::IsNullOrWhiteSpace($version)) { continue }
        $trimmed = $version.Trim()
        if ($null -eq $max -or (Compare-Versions $trimmed $max) -gt 0) { $max = $trimmed }
    }
    if ($null -eq $max) { throw 'No VERSION values found.' }
    return $max
}

function Get-RepoRoot {
    $root = (& git rev-parse --show-toplevel 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($root)) { throw 'Not inside a git repository.' }
    return $root.Trim()
}

function Update-Origin {
    & git fetch origin --quiet --prune 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'git fetch origin failed; cannot resolve versions.' }
}

function Read-VersionAt {
    # VERSION at a commit-ish. Returns $null only when the file does not exist
    # there; any other git failure throws.
    param([string]$Ref)
    $tree = @(& git ls-tree --name-only $Ref -- VERSION 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "git ls-tree failed for '$Ref'." }
    if ($tree.Count -eq 0) { return $null }
    $raw = @(& git show "${Ref}:VERSION" 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "git show ${Ref}:VERSION failed." }
    $version = (@($raw) -join '').Trim()
    Assert-Version $version
    return $version
}

function Get-BaseVersion {
    # origin/main VERSION. Before VERSION existed on main, the base is 0.0.0.0
    # (never the working-tree file, which would compare equal to itself).
    $v = Read-VersionAt "origin/$script:DefaultBranch"
    if ($null -eq $v) { return '0.0.0.0' }
    return $v
}

function Get-ChangedFiles {
    # Files changed by <Sha> relative to its merge base with origin/main.
    # --no-renames lists both sides of a rename so a code file renamed to .md
    # cannot pass the docs-only exemption.
    # Returns @{ Ok; Files }; Ok = $false means unknown, so callers fail closed.
    param([string]$Sha)
    $raw = @(& git diff --name-only --no-renames "origin/$script:DefaultBranch...$Sha" 2>$null)
    if ($LASTEXITCODE -ne 0) { return @{ Ok = $false; Files = @() } }
    $files = @($raw | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
    if ($files.Count -eq 0) { return @{ Ok = $false; Files = @() } }
    return @{ Ok = $true; Files = $files }
}

function Test-DocsOnlyChange {
    # $true only if every path is a plausible repo-relative file ending in .md.
    param([string[]]$Files)
    if (-not $Files -or $Files.Count -eq 0) { return $false }
    foreach ($file in $Files) {
        $path = ([string]$file).Trim()
        if (-not $path) { return $false }
        if ($path -match '^[A-Za-z]:' -or $path.StartsWith('/') -or $path -match '(^|/)\.\.(/|$)') { return $false }
        if (-not $path.ToLowerInvariant().EndsWith('.md')) { return $false }
    }
    return $true
}

function Get-OpenPRVersions {
    # VERSIONs claimed by other open PRs. A PR branch without a VERSION file
    # claims nothing; any lookup failure throws.
    param([string]$ExcludeHeadRef)
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'gh CLI not found; cannot list open PRs.' }
    $json = (@(& gh pr list --state open --json number,headRefName --limit 100 2>$null) -join "`n").Trim()
    if ($LASTEXITCODE -ne 0 -or -not $json) { throw 'gh pr list failed; refusing to treat an unavailable PR list as no claims.' }
    $prs = @($json | ConvertFrom-Json)
    if ($prs.Count -ge 100) { throw 'gh pr list hit the 100-PR cap; uniqueness cannot be proven.' }
    $versions = @()
    foreach ($pr in $prs) {
        if ($ExcludeHeadRef -and $pr.headRefName -eq $ExcludeHeadRef) { continue }
        $ref = "origin/$($pr.headRefName)"
        & git rev-parse --verify --quiet "$ref^{commit}" 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Open PR #$($pr.number) head '$ref' is not fetched; run git fetch origin and retry." }
        $v = Read-VersionAt $ref
        if ($null -ne $v) { $versions += $v }
    }
    return $versions
}
