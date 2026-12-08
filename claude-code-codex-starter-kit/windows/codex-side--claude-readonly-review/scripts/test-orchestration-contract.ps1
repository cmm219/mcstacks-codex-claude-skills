[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$EXPECTED_EXACT = 82
$script:Passed = 0
$script:Failed = 0
$skillRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$skillPath = Join-Path $skillRoot 'SKILL.md'
$chunkingPath = Join-Path $skillRoot 'references\large-diff-chunking.md'
$contractPath = Join-Path $skillRoot 'references\orchestration-contract.json'
$runnerPath = Join-Path $skillRoot 'scripts\invoke-review.ps1'
$refreshPath = Join-Path $skillRoot 'scripts\refresh-safety-receipt.ps1'

function Write-Pass {
    param([Parameter(Mandatory = $true)][string]$Name)
    $script:Passed++
    Write-Output "PASS $Name"
}

function Write-Failure {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Detail
    )
    $script:Failed++
    Write-Output "FAIL $Name - $Detail"
}

function Assert-True {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][bool]$Condition,
        [string]$Detail = 'condition was false'
    )
    if ($Condition) { Write-Pass $Name } else { Write-Failure $Name $Detail }
}

function Assert-Equal {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        $Expected,
        $Actual
    )
    if ($Expected -ceq $Actual) {
        Write-Pass $Name
    } else {
        Write-Failure $Name "expected '$Expected', got '$Actual'"
    }
}

function Read-Utf8File {
    param([Parameter(Mandatory = $true)][string]$PathValue)
    $strictUtf8 = New-Object Text.UTF8Encoding($false, $true)
    return [IO.File]::ReadAllText($PathValue, $strictUtf8)
}

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$PathValue,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value
    )
    [IO.File]::WriteAllText(
        $PathValue,
        $Value,
        (New-Object Text.UTF8Encoding($false))
    )
}

function Get-MarkdownSection {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][string]$Heading
    )
    $pattern = '(?ms)^' + [regex]::Escape($Heading) +
        '\s*\r?\n(?<body>.*?)(?=^#{2,3}\s|\z)'
    $match = [regex]::Match($Text, $pattern)
    if (-not $match.Success) { return '' }
    return $match.Groups['body'].Value
}

function Normalize-Prose {
    param([AllowEmptyString()][string]$Text)
    return ([regex]::Replace($Text, '\s+', ' ')).Trim()
}

function Test-ExactKeys {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string[]]$Expected
    )
    $actual = @(
        $Object.PSObject.Properties.Name |
            Sort-Object
    )
    $wanted = @($Expected | Sort-Object)
    return (($actual -join '|') -ceq ($wanted -join '|'))
}

function Test-BooleanProperty {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][bool]$Expected
    )
    $property = $Object.PSObject.Properties[$Name]
    return (
        $null -ne $property -and
        $property.Value -is [bool] -and
        $property.Value -ceq $Expected
    )
}

function Test-IntegerProperty {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][long]$Expected
    )
    $property = $Object.PSObject.Properties[$Name]
    return (
        $null -ne $property -and
        ($property.Value -is [int] -or $property.Value -is [long]) -and
        [long]$property.Value -eq $Expected
    )
}

function Test-NumberProperty {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][double]$Expected
    )
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { return $false }
    try {
        return [Math]::Abs(([double]$property.Value) - $Expected) -lt 0.000001
    }
    catch {
        return $false
    }
}

function Test-ContractObject {
    param([Parameter(Mandatory = $true)]$Contract)
    $failures = New-Object Collections.Generic.List[string]

    if (-not (Test-ExactKeys $Contract @(
        'schemaVersion',
        'authoritativeClaudeReviewersPerGate',
        'maximumCodexHelpersPerGate',
        'launchOrder',
        'helperPermissions',
        'helperCoverageRole',
        'reviewExecution',
        'convergence',
        'fingerprint',
        'safetyReceiptRefresh'
    ))) {
        $failures.Add('JSON-TOP-LEVEL-SHAPE')
    }
    if (-not (Test-ExactKeys $Contract.helperPermissions @(
        'readOnly',
        'mayWriteRepositoryOrPackets',
        'mayCallClaude',
        'mayDelegate',
        'mayCreateVerdict',
        'mayDuplicateBroadRead'
    ))) {
        $failures.Add('JSON-HELPER-SHAPE')
    }
    if (-not (Test-ExactKeys $Contract.convergence @(
        'correctionCallsBeforeCheckpoint',
        'plannedChunksCountTowardThreshold',
        'plannedSynthesisCountsTowardThreshold'
    ))) {
        $failures.Add('JSON-CONVERGENCE-SHAPE')
    }
    if (-not (Test-ExactKeys $Contract.reviewExecution @(
        'defaultEffort',
        'defaultMaxBudgetUsd',
        'maximumResultCharacters',
        'cacheReadResetTokens',
        'surfaceIdRequired',
        'oneAuthoritativeReviewPerSurface',
        'duplicatePassRequired',
        'largeDiffSessionPolicy',
        'resumeScope'
    ))) {
        $failures.Add('JSON-REVIEW-EXECUTION-SHAPE')
    }
    if (-not (Test-ExactKeys $Contract.fingerprint @(
        'includeTrackedChangesFromBase',
        'includeNonIgnoredUntracked',
        'allowRecordedStableExclusions',
        'ignoredOrExcludedArtifactsInvalidate'
    ))) {
        $failures.Add('JSON-FINGERPRINT-SHAPE')
    }
    if (-not (Test-ExactKeys $Contract.safetyReceiptRefresh @(
        'manualOnly',
        'requiresExplicitConfirmation',
        'requiresFromAndExpectedHashes',
        'exactExecutableRequired',
        'pathFallbackForbidden',
        'liveHiddenMarkerProbeRequired',
        'atomicReplaceWithBackup',
        'failurePreservesPriorReceipt',
        'startMayAutoRefresh'
    ))) {
        $failures.Add('JSON-RECEIPT-REFRESH-SHAPE')
    }

    if (-not (
        (Test-IntegerProperty $Contract 'schemaVersion' 2) -and
        (Test-IntegerProperty $Contract 'authoritativeClaudeReviewersPerGate' 1) -and
        (Test-IntegerProperty $Contract 'maximumCodexHelpersPerGate' 2) -and
        $Contract.helperCoverageRole -is [string] -and
        $Contract.helperCoverageRole -ceq 'supplementary-recheck'
    )) {
        $failures.Add('JSON-TOP-LEVEL-VALUES')
    }

    $launchOrder = @($Contract.launchOrder)
    if (-not (
        $launchOrder.Count -eq 3 -and
        @($launchOrder | Where-Object { $_ -isnot [string] }).Count -eq 0 -and
        ($launchOrder -join '|') -ceq
            'owner-freezes-manifest-and-fingerprint|claude-reviewer|codex-helpers'
    )) {
        $failures.Add('JSON-LAUNCH-ORDER')
    }

    if (-not (
        (Test-BooleanProperty $Contract.helperPermissions 'readOnly' $true) -and
        (Test-BooleanProperty $Contract.helperPermissions 'mayWriteRepositoryOrPackets' $false) -and
        (Test-BooleanProperty $Contract.helperPermissions 'mayCallClaude' $false) -and
        (Test-BooleanProperty $Contract.helperPermissions 'mayDelegate' $false) -and
        (Test-BooleanProperty $Contract.helperPermissions 'mayCreateVerdict' $false) -and
        (Test-BooleanProperty $Contract.helperPermissions 'mayDuplicateBroadRead' $false)
    )) {
        $failures.Add('JSON-HELPER-VALUES')
    }

    if (-not (
        (Test-IntegerProperty $Contract.convergence 'correctionCallsBeforeCheckpoint' 2) -and
        (Test-BooleanProperty $Contract.convergence 'plannedChunksCountTowardThreshold' $false) -and
        (Test-BooleanProperty $Contract.convergence 'plannedSynthesisCountsTowardThreshold' $false)
    )) {
        $failures.Add('JSON-CONVERGENCE-VALUES')
    }

    if (-not (
        $Contract.reviewExecution.defaultEffort -is [string] -and
        $Contract.reviewExecution.defaultEffort -ceq 'high' -and
        (Test-NumberProperty $Contract.reviewExecution 'defaultMaxBudgetUsd' 1.0) -and
        (Test-IntegerProperty $Contract.reviewExecution 'maximumResultCharacters' 16000) -and
        (Test-IntegerProperty $Contract.reviewExecution 'cacheReadResetTokens' 80000) -and
        (Test-BooleanProperty $Contract.reviewExecution 'surfaceIdRequired' $true) -and
        (Test-BooleanProperty $Contract.reviewExecution 'oneAuthoritativeReviewPerSurface' $true) -and
        (Test-BooleanProperty $Contract.reviewExecution 'duplicatePassRequired' $false) -and
        $Contract.reviewExecution.largeDiffSessionPolicy -is [string] -and
        $Contract.reviewExecution.largeDiffSessionPolicy -ceq 'fresh-per-chunk-and-synthesis' -and
        $Contract.reviewExecution.resumeScope -is [string] -and
        $Contract.reviewExecution.resumeScope -ceq 'same-surface-correction-only'
    )) {
        $failures.Add('JSON-REVIEW-EXECUTION-VALUES')
    }

    if (-not (
        (Test-BooleanProperty $Contract.fingerprint 'includeTrackedChangesFromBase' $true) -and
        (Test-BooleanProperty $Contract.fingerprint 'includeNonIgnoredUntracked' $true) -and
        (Test-BooleanProperty $Contract.fingerprint 'allowRecordedStableExclusions' $true) -and
        (Test-BooleanProperty $Contract.fingerprint 'ignoredOrExcludedArtifactsInvalidate' $false)
    )) {
        $failures.Add('JSON-FINGERPRINT-VALUES')
    }

    if (-not (
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'manualOnly' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'requiresExplicitConfirmation' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'requiresFromAndExpectedHashes' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'exactExecutableRequired' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'pathFallbackForbidden' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'liveHiddenMarkerProbeRequired' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'atomicReplaceWithBackup' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'failurePreservesPriorReceipt' $true) -and
        (Test-BooleanProperty $Contract.safetyReceiptRefresh 'startMayAutoRefresh' $false)
    )) {
        $failures.Add('JSON-RECEIPT-REFRESH-VALUES')
    }

    return [string[]]$failures.ToArray()
}

function Test-DocumentationContract {
    param(
        [Parameter(Mandatory = $true)][string]$SkillText,
        [Parameter(Mandatory = $true)][string]$ChunkingText
    )
    $failures = New-Object Collections.Generic.List[string]
    $helper = Normalize-Prose (Get-MarkdownSection $SkillText '### Codex helper-agent parallelism')
    $packet = Normalize-Prose (Get-MarkdownSection $SkillText '## Review Packet Convention')
    $convergence = Normalize-Prose (Get-MarkdownSection $SkillText '### Convergence checkpoint')
    $selfTest = Normalize-Prose (Get-MarkdownSection $SkillText '### Orchestration contract self-test')
    $session = Normalize-Prose (Get-MarkdownSection $SkillText '## Session Strategy')
    $chunking = Normalize-Prose $ChunkingText

    if (-not $helper.Contains('single authoritative Claude reviewer role for this gate')) {
        $failures.Add('ORCH-SINGLE-REVIEWER')
    }
    $reviewerFirst = $helper.IndexOf('start the reviewer first', [StringComparison]::Ordinal)
    $assignAfter = $helper.IndexOf('then assign at least one bounded', [StringComparison]::Ordinal)
    if ($reviewerFirst -lt 0 -or $assignAfter -le $reviewerFirst) {
        $failures.Add('ORCH-LAUNCH')
    }
    if (-not (
        $helper.Contains('supplementarily rechecking the manifest/diff coverage') -and
        $helper.Contains('owner completed before launch')
    )) {
        $failures.Add('ORCH-MANIFEST-TIMING')
    }
    if (-not $helper.Contains('owner-captured frozen review fingerprint') -or
        [regex]::IsMatch(
            $helper,
            '(?i)\bhelper(?:s)?[- ](?:captured|owned)|\bhelpers?\s+(?:capture|own)\s+the\s+(?:review\s+)?fingerprint'
        )) {
        $failures.Add('ORCH-FINGERPRINT-TIMING')
    }

    $contradictoryGrant = [regex]::IsMatch(
        $helper,
        '(?i)\bhelpers?\s+(?:may|can|should|are allowed to)\s+' +
            '(?:(?!\b(?:not|never)\b)[^.]){0,50}' +
            '(?:write|edit|modify|call\s+Claude|delegate|create\s+(?:a\s+)?(?:competing\s+)?verdict)'
    )
    if (-not (
        $helper.Contains('no repository writes of any kind') -and
        $helper.Contains('Helpers must not call Claude, delegate to further agents, create competing verdicts') -and
        [regex]::IsMatch($helper, 'duplicate\s+the same broad repo read') -and
        $helper.Contains('Use at most two helpers per gate')
    ) -or $contradictoryGrant) {
        $failures.Add('ORCH-HELPER-PERMS')
    }

    if (-not (
        $convergence.Contains('Planned initial chunk calls and their required synthesis') -and
        $convergence.Contains('do not count as non-convergence') -and
        $convergence.Contains('After two correction or re-review calls beyond that planned initial sequence')
    ) -or [regex]::IsMatch($convergence, '(?i)after two calls without closure')) {
        $failures.Add('CONVERGENCE')
    }

    if (-not (
        $packet.Contains('every tracked path that differs from the recorded base SHA') -and
        $packet.Contains('plus every non-ignored untracked path') -and
        $packet.Contains('Explicitly justified out-of-scope paths may be excluded only when the same recorded exclusion is applied at both captures') -and
        $packet.Contains('relevant non-ignored and non-excluded untracked path changes') -and
        $packet.Contains('make it ignored/generated')
    ) -or [regex]::IsMatch($packet, '(?i)any untracked files? (?:changing|changes) invalidates')) {
        $failures.Add('FRESHNESS')
    }

    if (-not (
        $selfTest.Contains('references/orchestration-contract.json') -and
        $selfTest.Contains('scripts\test-orchestration-contract.ps1')
    )) {
        $failures.Add('SELF-TEST-DISCOVERY')
    }

    if (-not (
        $session.Contains('exactly one review per preflight-defined disjoint chunk') -and
        $session.Contains('passing one chunk never triggers a second review of that same unchanged surface') -and
        $session.Contains('never resume one chunk for another chunk or for synthesis')
    )) {
        $failures.Add('NO-DUPLICATE-REVIEWS')
    }

    if (-not (
        $session.Contains('`--effort high`') -and
        $session.Contains('$1.00 per-call maximum-budget guard') -and
        $session.Contains('16,000-character absolute result ceiling')
    )) {
        $failures.Add('BOUNDED-RUNNER-DEFAULTS')
    }

    if (-not (
        $session.Contains('Every `Start` requires `-SurfaceId <stable-id>`') -and
        $session.Contains('fails closed on an unregistered, cross-surface, or non-reusable resume') -and
        $session.Contains('80k tokens is a machine-enforced reset signal')
    )) {
        $failures.Add('SURFACE-BOUNDARY')
    }

    if (-not (
        $session.Contains('Receipt refresh is manual and fail-closed') -and
        $session.Contains('`Start` never invokes it') -and
        $session.Contains('-ConfirmSafetyReceiptRefresh') -and
        $session.Contains('-FromSha256') -and
        $session.Contains('-ExpectedSha256') -and
        $session.Contains('atomically replaces the receipt with backup restoration on failure')
    )) {
        $failures.Add('RECEIPT-REFRESH')
    }

    if (-not (
        $chunking.Contains('one fresh Opus 5 session') -and
        $chunking.Contains('partitioned coverage, not duplicate review') -and
        $chunking.Contains('Start synthesis in a fresh Opus 5 session') -and
        $chunking.Contains('without paying accumulated context again')
    )) {
        $failures.Add('SESSION-ISOLATION')
    }

    if (-not (
        $chunking.Contains('git diff --binary $base --') -and
        $chunking.Contains('git ls-files --others --exclude-standard') -and
        $chunking.Contains('Never use plain `git diff` without the recorded base for this preflight') -and
        $chunking.Contains('Before review, mechanically compare the manifest union with the exact changed-file list. Missing or unexplained files fail the gate.')
    ) -or [regex]::IsMatch($chunking, '(?i)missing or unexplained files may be ignored')) {
        $failures.Add('PREFLIGHT-MANIFEST')
    }

    return [string[]]$failures.ToArray()
}

function Copy-JsonObject {
    param([Parameter(Mandatory = $true)]$Object)
    return ($Object | ConvertTo-Json -Depth 20 | ConvertFrom-Json)
}

function Count-ExactArgument {
    param(
        [Parameter(Mandatory = $true)][object[]]$Arguments,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value
    )
    return @($Arguments | Where-Object { [string]$_ -ceq $Value }).Count
}

function Invoke-RunnerBehaviorProbe {
    param(
        [Parameter(Mandatory = $true)][string]$Runner,
        [Parameter(Mandatory = $true)][string]$ProbeRoot,
        [Parameter(Mandatory = $true)][string]$ProbeName,
        [string]$SurfaceId = 'surface-a',
        [string]$ResumeSessionId,
        [string]$SessionRegistryDirectory
    )
    $probePath = Join-Path $ProbeRoot $ProbeName
    $runPath = Join-Path $probePath 'run'
    $packetPath = Join-Path $probePath 'packet.md'
    $fakeClaudePath = Join-Path $probePath 'fake-claude.cmd'
    $fakeNativePath = Join-Path $probePath 'fake-claude.js'
    $safetyReceiptPath = Join-Path $probePath 'claude-cli-safety-receipt.json'
    $argsPath = Join-Path $probePath 'args.json'
    $stdinPath = Join-Path $probePath 'stdin.txt'
    $unicodeSample = (
        [string][char]0x2014 + ' caf' + [string][char]0x00E9 + ' ' +
        [string][char]0x2713
    )
    $packetText = "behavior probe $ProbeName $unicodeSample`nsecond line"
    New-Item -ItemType Directory -Force -Path $probePath | Out-Null

    Write-Utf8NoBom $packetPath $packetText
    Write-Utf8NoBom $fakeNativePath @'
const fs = require("fs");
const args = process.argv.slice(2);
if (args.includes("--help")) {
  process.stdout.write(
    "  --tools <tools...> Specify tools. Use \"\" to disable all tools.\n" +
    "  --permission-mode <mode> choices: default, dontAsk, plan\n"
  );
  process.exit(0);
}
if (args.includes("--tools-nonexistent=")) {
  process.stderr.write("error: unknown option '--tools-nonexistent='\n");
  process.exit(1);
}
const permissionIndex = args.indexOf("--permission-mode");
if (permissionIndex >= 0 && args[permissionIndex + 1] === "crewchief-invalid-mode") {
  process.stderr.write("error: permission mode is invalid\n");
  process.exit(1);
}
const stdin = fs.readFileSync(0);
fs.writeFileSync(process.env.CLAUDE_CONTRACT_ARGS_PATH, JSON.stringify(args));
fs.writeFileSync(process.env.CLAUDE_CONTRACT_STDIN_PATH, stdin);
const resultText = process.env.CLAUDE_CONTRACT_RESULT_TEXT ||
  ("APPROVED " + String.fromCodePoint(0x2014) + " caf" +
   String.fromCodePoint(0x00e9) + " " + String.fromCodePoint(0x2713));
const isError = process.env.CLAUDE_CONTRACT_IS_ERROR === "true";
const subtype = process.env.CLAUDE_CONTRACT_SUBTYPE || "success";
const cacheRead = Number(process.env.CLAUDE_CONTRACT_CACHE_READ || "0");
const sessionId = process.env.CLAUDE_CONTRACT_SESSION_ID || "contract-session";
process.stdout.write(JSON.stringify({
  type: "result",
  subtype,
  is_error: isError,
  session_id: sessionId,
  result: resultText,
  modelUsage: { "claude-opus-5": { inputTokens: 1, outputTokens: 1 } },
  usage: {
    input_tokens: 1,
    output_tokens: 1,
    cache_read_input_tokens: cacheRead
  },
  total_cost_usd: 0
}));
'@
    Write-Utf8NoBom $fakeClaudePath @'
@echo off
"%CLAUDE_CONTRACT_NODE_PATH%" "%CLAUDE_CONTRACT_NATIVE_PATH%" %*
exit /b %ERRORLEVEL%
'@
    $fakeClaudeFileHash = Get-FileHash `
        -LiteralPath $fakeClaudePath `
        -Algorithm SHA256
    $fakeClaudeHash = ([string]$fakeClaudeFileHash.Hash).ToLowerInvariant()
    $fakeReceipt = [ordered]@{
        schema_version = 1
        executable_sha256 = $fakeClaudeHash
        unknown_flag_rejected = $true
        invalid_permission_mode_rejected = $true
        tools_empty_documented_as_disable_all = $true
        live_tool_denial_probe = [ordered]@{
            marker_observed = $false
            exit_code = 0
        }
    }
    Write-Utf8NoBom $safetyReceiptPath (
        $fakeReceipt | ConvertTo-Json -Depth 4
    )

    $oldArgsPath = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_ARGS_PATH', 'Process')
    $oldStdinPath = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_STDIN_PATH', 'Process')
    $oldResultText = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_RESULT_TEXT', 'Process')
    $oldNodePath = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_NODE_PATH', 'Process')
    $oldNativePath = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_NATIVE_PATH', 'Process')
    $oldIsError = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_IS_ERROR', 'Process')
    $oldSubtype = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_SUBTYPE', 'Process')
    $oldCacheRead = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_CACHE_READ', 'Process')
    $oldSessionId = [Environment]::GetEnvironmentVariable('CLAUDE_CONTRACT_SESSION_ID', 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_ARGS_PATH', $argsPath, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_STDIN_PATH', $stdinPath, 'Process')
    $nodeCommand = Get-Command node -CommandType Application -ErrorAction Stop |
        Select-Object -First 1
    [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_NODE_PATH', $nodeCommand.Source, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_NATIVE_PATH', $fakeNativePath, 'Process')
    $probeResultText = if ($ProbeName -ceq 'oversized') {
        'x' * 16001
    } elseif ($ProbeName -ceq 'empty-result' -or $ProbeName -ceq 'error-result') {
        '   '
    } else {
        (
            'APPROVED ' + [string][char]0x2014 + ' caf' +
            [string][char]0x00E9 + ' ' + [string][char]0x2713
        )
    }
    [Environment]::SetEnvironmentVariable(
        'CLAUDE_CONTRACT_RESULT_TEXT',
        $probeResultText,
        'Process'
    )
    [Environment]::SetEnvironmentVariable(
        'CLAUDE_CONTRACT_IS_ERROR',
        ([string]($ProbeName -in @('error-result', 'cache-error'))).ToLowerInvariant(),
        'Process'
    )
    [Environment]::SetEnvironmentVariable(
        'CLAUDE_CONTRACT_SUBTYPE',
        $(if ($ProbeName -in @('error-result', 'cache-error')) {
            'error_max_budget'
        } else {
            'success'
        }),
        'Process'
    )
    [Environment]::SetEnvironmentVariable(
        'CLAUDE_CONTRACT_CACHE_READ',
        $(if ($ProbeName -in @('cache-high', 'cache-error')) { '80001' } else { '0' }),
        'Process'
    )
    $expectedSessionId = if ($ResumeSessionId) {
        $ResumeSessionId
    } elseif ($ProbeName -ceq 'bad-session-id') {
        '..\escape'
    } else {
        'contract-' + $ProbeName
    }
    [Environment]::SetEnvironmentVariable(
        'CLAUDE_CONTRACT_SESSION_ID',
        $expectedSessionId,
        'Process'
    )

    try {
        $hostPath = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $registryPath = if ($SessionRegistryDirectory) {
            $SessionRegistryDirectory
        } else {
            Join-Path $ProbeRoot 'session-surfaces'
        }
        if ($ResumeSessionId) {
            $startOutput = @(
                & $hostPath -NoProfile -ExecutionPolicy Bypass -File $Runner `
                    -Mode Start `
                    -Packet $packetPath `
                    -RunDirectory $runPath `
                    -Model 'claude-opus-5' `
                    -SurfaceId $SurfaceId `
                    -SessionRegistryDirectory $registryPath `
                    -ResumeSessionId $ResumeSessionId `
                    -ClaudePath $fakeClaudePath `
                    -SafetyReceiptPath $safetyReceiptPath 2>&1
            )
        } else {
            $startOutput = @(
                & $hostPath -NoProfile -ExecutionPolicy Bypass -File $Runner `
                    -Mode Start `
                    -Packet $packetPath `
                    -RunDirectory $runPath `
                    -Model 'claude-opus-5' `
                    -SurfaceId $SurfaceId `
                    -SessionRegistryDirectory $registryPath `
                    -ClaudePath $fakeClaudePath `
                    -SafetyReceiptPath $safetyReceiptPath 2>&1
            )
        }
        $startExit = $LASTEXITCODE
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        $exitPath = Join-Path $runPath 'exit-code.txt'
        while ($startExit -eq 0 -and
               -not (Test-Path -LiteralPath $exitPath -PathType Leaf) -and
               [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 100
        }
        $statusOutput = @()
        if ($startExit -eq 0) {
            $statusOutput = @(
                & $hostPath -NoProfile -ExecutionPolicy Bypass -File $Runner `
                    -Mode Status `
                    -RunDirectory $runPath 2>&1
            )
        }
        $statusExit = $LASTEXITCODE
        $status = if ($statusOutput.Count -gt 0) {
            (($statusOutput -join [Environment]::NewLine) | ConvertFrom-Json)
        } else {
            $null
        }
        $capturedArguments = if (Test-Path -LiteralPath $argsPath) {
            @((Read-Utf8File $argsPath | ConvertFrom-Json))
        } else {
            @()
        }
        $capturedStdin = if (Test-Path -LiteralPath $stdinPath) {
            Read-Utf8File $stdinPath
        } else {
            ''
        }
        $toolsIndex = [Array]::IndexOf([object[]]$capturedArguments, '--tools=')
        $resumeIndex = [Array]::IndexOf([object[]]$capturedArguments, '--resume')
        $permissionIndex = [Array]::IndexOf([object[]]$capturedArguments, '--permission-mode')
        $modelIndex = [Array]::IndexOf([object[]]$capturedArguments, '--model')
        $effortIndex = [Array]::IndexOf([object[]]$capturedArguments, '--effort')
        $budgetIndex = [Array]::IndexOf([object[]]$capturedArguments, '--max-budget-usd')
        $forbidden = @(
            $capturedArguments |
                Where-Object {
                    [string]$_ -in @(
                        '--dangerously-skip-permissions',
                        'bypassPermissions',
                        '--allowedTools'
                    )
                }
        )

        return [pscustomobject]@{
            StartExit = $startExit
            StatusExit = $statusExit
            StartOutput = $startOutput
            Status = $status
            Arguments = $capturedArguments
            Stdin = $capturedStdin
            Packet = $packetText
            Completed = (
                $startExit -eq 0 -and
                $statusExit -eq 0 -and
                $status.status -ceq 'complete' -and
                $status.session_id -ceq $expectedSessionId
            )
            ModelPinned = (
                (Count-ExactArgument $capturedArguments '--model') -eq 1 -and
                $modelIndex -ge 0 -and
                [string]$capturedArguments[$modelIndex + 1] -ceq 'claude-opus-5'
            )
            EffortPinned = (
                (Count-ExactArgument $capturedArguments '--effort') -eq 1 -and
                $effortIndex -ge 0 -and
                [string]$capturedArguments[$effortIndex + 1] -ceq 'high'
            )
            BudgetPinned = (
                (Count-ExactArgument $capturedArguments '--max-budget-usd') -eq 1 -and
                $budgetIndex -ge 0 -and
                [string]$capturedArguments[$budgetIndex + 1] -ceq '1.00'
            )
            ResumeExact = (
                (
                    -not $ResumeSessionId -and
                    (Count-ExactArgument $capturedArguments '--resume') -eq 0
                ) -or (
                    $ResumeSessionId -and
                    (Count-ExactArgument $capturedArguments '--resume') -eq 1 -and
                    $resumeIndex -ge 0 -and
                    [string]$capturedArguments[$resumeIndex + 1] -ceq $ResumeSessionId
                )
            )
            SafeArguments = (
                (Count-ExactArgument $capturedArguments '--safe-mode') -eq 1 -and
                (Count-ExactArgument $capturedArguments '--tools=') -eq 1 -and
                (Count-ExactArgument $capturedArguments '--tools') -eq 0 -and
                $toolsIndex -ge 0 -and
                (Count-ExactArgument $capturedArguments '--permission-mode') -eq 1 -and
                $permissionIndex -ge 0 -and
                [string]$capturedArguments[$permissionIndex + 1] -ceq 'dontAsk' -and
                (Count-ExactArgument $capturedArguments '--disable-slash-commands') -eq 1 -and
                [string]$capturedArguments[-1] -ceq '-p'
            )
            UnicodeResultExact = (
                $null -ne $status -and
                [string]$status.result -ceq $probeResultText
            )
            SessionReusable = (
                $null -ne $status -and
                $status.session_reusable -eq $true
            )
            NoDangerousArguments = ($forbidden.Count -eq 0)
            Error = ''
        }
    }
    catch {
        return [pscustomobject]@{
            StartExit = -1
            StatusExit = -1
            StartOutput = @()
            Status = $null
            Arguments = @()
            Stdin = ''
            Packet = $packetText
            Completed = $false
            ModelPinned = $false
            EffortPinned = $false
            BudgetPinned = $false
            ResumeExact = $false
            SafeArguments = $false
            NoDangerousArguments = $false
            UnicodeResultExact = $false
            SessionReusable = $false
            Error = $_.Exception.ToString()
        }
    }
    finally {
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_ARGS_PATH', $oldArgsPath, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_STDIN_PATH', $oldStdinPath, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_RESULT_TEXT', $oldResultText, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_NODE_PATH', $oldNodePath, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_NATIVE_PATH', $oldNativePath, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_IS_ERROR', $oldIsError, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_SUBTYPE', $oldSubtype, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_CACHE_READ', $oldCacheRead, 'Process')
        [Environment]::SetEnvironmentVariable('CLAUDE_CONTRACT_SESSION_ID', $oldSessionId, 'Process')
    }
}

foreach ($requiredPath in @($skillPath, $chunkingPath, $contractPath, $runnerPath, $refreshPath)) {
    Assert-True "required contract file exists: $requiredPath" `
        (Test-Path -LiteralPath $requiredPath -PathType Leaf)
}

$contractText = Read-Utf8File $contractPath
$contract = $contractText | ConvertFrom-Json
$contractFailures = @(Test-ContractObject $contract)
Assert-Equal 'live JSON contract has exact shapes, types, and values' 0 $contractFailures.Count
if ($contractFailures.Count -ne 0) {
    Write-Output "DETAIL live contract failures: $($contractFailures -join ', ')"
}

$contractMutations = @()
$mutation = Copy-JsonObject $contract
$mutation.helperPermissions.PSObject.Properties.Remove('mayCallClaude')
$contractMutations += [pscustomobject]@{
    Name = 'deleted false-valued helper key'
    Id = 'JSON-HELPER-SHAPE'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.helperPermissions.mayWriteRepositoryOrPackets = $true
$contractMutations += [pscustomobject]@{
    Name = 'helper write permission grant'
    Id = 'JSON-HELPER-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.convergence.plannedChunksCountTowardThreshold = $true
$contractMutations += [pscustomobject]@{
    Name = 'planned chunks counted as non-convergence'
    Id = 'JSON-CONVERGENCE-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.launchOrder = @('owner-freezes-manifest-and-fingerprint', 'codex-helpers')
$contractMutations += [pscustomobject]@{
    Name = 'truncated launch order'
    Id = 'JSON-LAUNCH-ORDER'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.reviewExecution.duplicatePassRequired = $true
$contractMutations += [pscustomobject]@{
    Name = 'duplicate authoritative pass required'
    Id = 'JSON-REVIEW-EXECUTION-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.reviewExecution.largeDiffSessionPolicy = 'reuse-one-growing-session'
$contractMutations += [pscustomobject]@{
    Name = 'large diff session accumulation'
    Id = 'JSON-REVIEW-EXECUTION-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.reviewExecution.surfaceIdRequired = $false
$contractMutations += [pscustomobject]@{
    Name = 'surface identity made optional'
    Id = 'JSON-REVIEW-EXECUTION-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.reviewExecution.cacheReadResetTokens = 200000
$contractMutations += [pscustomobject]@{
    Name = 'cache-read reset weakened'
    Id = 'JSON-REVIEW-EXECUTION-VALUES'
    Object = $mutation
}
$mutation = Copy-JsonObject $contract
$mutation.safetyReceiptRefresh.startMayAutoRefresh = $true
$contractMutations += [pscustomobject]@{
    Name = 'Start permitted to auto-refresh receipt'
    Id = 'JSON-RECEIPT-REFRESH-VALUES'
    Object = $mutation
}

foreach ($contractMutation in $contractMutations) {
    $mutatedJson = $contractMutation.Object | ConvertTo-Json -Depth 20
    Assert-True "$($contractMutation.Name): mutation changed JSON" `
        ($mutatedJson -cne ($contract | ConvertTo-Json -Depth 20))
    $mutationFailures = @(Test-ContractObject $contractMutation.Object)
    Assert-True "$($contractMutation.Name): contract fails closed" `
        ($mutationFailures -contains $contractMutation.Id) `
        "observed failures: $($mutationFailures -join ', ')"
}

$skillText = Read-Utf8File $skillPath
$chunkingText = Read-Utf8File $chunkingPath
$documentationFailures = @(Test-DocumentationContract $skillText $chunkingText)
Assert-Equal 'live documentation satisfies section-scoped contract' 0 `
    $documentationFailures.Count
if ($documentationFailures.Count -ne 0) {
    Write-Output "DETAIL live documentation failures: $($documentationFailures -join ', ')"
}

$documentationMutations = @(
    [pscustomobject]@{
        Name = 'helper launch order reversal'
        Id = 'ORCH-LAUNCH'
        Skill = $skillText.Replace(
            'start the reviewer first, then assign at least one bounded,',
            'assign helpers first, then start the reviewer,'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'helper-owned fingerprint capture'
        Id = 'ORCH-FINGERPRINT-TIMING'
        Skill = [regex]::Replace(
            $skillText,
            'owner-captured frozen\s+review fingerprint',
            'helper-captured review fingerprint',
            1
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'repository write permission grant'
        Id = 'ORCH-HELPER-PERMS'
        Skill = $skillText.Replace(
            'no repository writes of any kind',
            'helpers may write repository files'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'Claude-call permission grant'
        Id = 'ORCH-HELPER-PERMS'
        Skill = [regex]::Replace(
            $skillText,
            'Helpers must not\s+call Claude',
            'Helpers may call Claude',
            1
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'appended helper write grant'
        Id = 'ORCH-HELPER-PERMS'
        Skill = $skillText.Replace(
            'Use at most two helpers per gate.',
            'Use at most two helpers per gate. Helpers may write their own STATUS.md lines.'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'legacy two-call convergence wording'
        Id = 'CONVERGENCE'
        Skill = $skillText.Replace(
            'After two correction or re-review calls beyond',
            'After two calls without closure beyond'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'broad untracked freshness wording'
        Id = 'FRESHNESS'
        Skill = $skillText.Replace(
            'plus every non-ignored untracked',
            'plus every untracked'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'missing chunk files may be ignored'
        Id = 'PREFLIGHT-MANIFEST'
        Skill = $skillText
        Chunking = $chunkingText.Replace(
            'Missing or unexplained files fail the gate.',
            'Missing or unexplained files may be ignored.'
        )
    },
    [pscustomobject]@{
        Name = 'self-test runner link removal'
        Id = 'SELF-TEST-DISCOVERY'
        Skill = $skillText.Replace(
            '.\scripts\test-orchestration-contract.ps1',
            '.\scripts\test-something-else.ps1'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'duplicate review wording'
        Id = 'NO-DUPLICATE-REVIEWS'
        Skill = [regex]::Replace(
            $skillText,
            'passing\s+one chunk never triggers a second review of that same unchanged surface',
            'passing one chunk triggers a second review of that unchanged surface',
            1
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'unbounded runner defaults'
        Id = 'BOUNDED-RUNNER-DEFAULTS'
        Skill = $skillText.Replace(
            '$1.00 per-call maximum-budget guard',
            'an unlimited per-call budget'
        )
        Chunking = $chunkingText
    },
    [pscustomobject]@{
        Name = 'same-session chunk accumulation'
        Id = 'SESSION-ISOLATION'
        Skill = $skillText
        Chunking = $chunkingText.Replace(
            'Start synthesis in a fresh Opus 5 session',
            'Resume the final chunk session for synthesis'
        )
    },
    [pscustomobject]@{
        Name = 'surface identity requirement removed'
        Id = 'SURFACE-BOUNDARY'
        Skill = [regex]::Replace(
            $skillText,
            'Every\s+`Start`\s+requires\s+`-SurfaceId <stable-id>`',
            'Surface IDs are optional',
            1
        )
        Chunking = $chunkingText
    }
)

foreach ($documentationMutation in $documentationMutations) {
    $changed = (
        $documentationMutation.Skill -cne $skillText -or
        $documentationMutation.Chunking -cne $chunkingText
    )
    Assert-True "$($documentationMutation.Name): mutation changed text" $changed
    $mutationFailures = @(
        Test-DocumentationContract `
            $documentationMutation.Skill `
            $documentationMutation.Chunking
    )
    Assert-True "$($documentationMutation.Name): contract fails closed" `
        ($mutationFailures -contains $documentationMutation.Id) `
        "observed failures: $($mutationFailures -join ', ')"
}

$safeNegationText = $skillText.Replace(
    'Use at most two helpers per gate.',
    'Use at most two helpers per gate. Helpers may not write to STATUS.md even when asked.'
)
Assert-True 'safe helper-permission negation: mutation changed text' `
    ($safeNegationText -cne $skillText)
$safeNegationFailures = @(
    Test-DocumentationContract $safeNegationText $chunkingText
)
Assert-Equal 'safe helper-permission negation remains allowed' 0 `
    $safeNegationFailures.Count

$tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$probeRoot = [IO.Path]::GetFullPath(
    (Join-Path $tempBase ('claude-review-contract-' + [guid]::NewGuid().ToString('N')))
)
if (-not $probeRoot.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -or
    [IO.Path]::GetFileName($probeRoot) -notmatch '^claude-review-contract-[0-9a-f]{32}$') {
    throw "Refusing unsafe probe path: $probeRoot"
}

try {
    New-Item -ItemType Directory -Path $probeRoot | Out-Null
    $liveProbe = Invoke-RunnerBehaviorProbe $runnerPath $probeRoot 'live'
    Assert-True 'runner completes through the actual asynchronous worker' `
        ([bool]$liveProbe.Completed) `
        "start=$($liveProbe.StartExit), status=$($liveProbe.StatusExit), error=$($liveProbe.Error)"
    Assert-Equal 'runner preserves packet text across the native stdin transport' `
        $liveProbe.Packet.TrimEnd() `
        $liveProbe.Stdin.TrimEnd()
    Assert-True 'runner pins the requested Opus model exactly once' `
        ([bool]$liveProbe.ModelPinned)
    Assert-True 'runner pins high effort exactly once' `
        ([bool]$liveProbe.EffortPinned)
    Assert-True 'runner pins the per-call budget guard exactly once' `
        ([bool]$liveProbe.BudgetPinned)
    Assert-True 'runner resumes the exact requested session once' `
        ([bool]$liveProbe.ResumeExact)
    Assert-True 'runner passes the complete fail-closed argument set exactly once' `
        ([bool]$liveProbe.SafeArguments) `
        "arguments: $($liveProbe.Arguments -join ' | ')"
    Assert-True 'runner passes no dangerous permission or tool grants' `
        ([bool]$liveProbe.NoDangerousArguments)
    Assert-True 'runner preserves non-ASCII packet and result text through the native shim' `
        ([bool]$liveProbe.UnicodeResultExact)
    $reportedModel = if ($null -ne $liveProbe.Status -and
        $null -ne $liveProbe.Status.PSObject.Properties['models']) {
        [string]$liveProbe.Status.models[0]
    } else {
        ''
    }
    Assert-Equal 'runner status reports the requested model' `
        'claude-opus-5' `
        $reportedModel

    $spoofRunnerPath = Join-Path $probeRoot 'invoke-review-comment-spoof.ps1'
    $spoofRunnerText = (Read-Utf8File $runnerPath).
        Replace("            '--safe-mode',", "            # '--safe-mode',").
        Replace("            '--tools=',", "            # '--tools=',")
    Write-Utf8NoBom $spoofRunnerPath $spoofRunnerText
    Assert-True 'comment-spoof mutation changed the active runner' `
        ($spoofRunnerText -cne (Read-Utf8File $runnerPath))
    $spoofProbe = Invoke-RunnerBehaviorProbe $spoofRunnerPath $probeRoot 'comment-spoof'
    Assert-True 'comment-spoof runner still completes through the worker' `
        ([bool]$spoofProbe.Completed) `
        "start=$($spoofProbe.StartExit), status=$($spoofProbe.StatusExit)"
    Assert-True 'comment-spoofed safety flags fail behavior validation' `
        (-not [bool]$spoofProbe.SafeArguments) `
        "arguments: $($spoofProbe.Arguments -join ' | ')"

    $oversizedProbe = Invoke-RunnerBehaviorProbe $runnerPath $probeRoot 'oversized'
    Assert-True 'runner rejects an oversized Claude result fail-closed' `
        (-not [bool]$oversizedProbe.Completed)

    $sharedRegistry = Join-Path $probeRoot 'session-surfaces'
    $sameSurfaceResume = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'resume-same' `
        -SurfaceId 'surface-a' `
        -ResumeSessionId 'contract-live' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner permits a registered same-surface correction resume' `
        ([bool]$sameSurfaceResume.Completed)
    Assert-True 'same-surface correction forwards the exact resume ID' `
        ([bool]$sameSurfaceResume.ResumeExact)

    $crossSurfaceResume = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'resume-cross' `
        -SurfaceId 'surface-b' `
        -ResumeSessionId 'contract-live' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner rejects a registered cross-surface resume before launch' `
        (-not [bool]$crossSurfaceResume.Completed)

    $cacheHighProbe = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'cache-high' `
        -SurfaceId 'surface-cache' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner accepts a valid review at the cache reset boundary' `
        ([bool]$cacheHighProbe.Completed)
    Assert-True 'runner marks an over-80k cache session non-reusable' `
        (-not [bool]$cacheHighProbe.SessionReusable)
    $cacheResumeProbe = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'cache-resume' `
        -SurfaceId 'surface-cache' `
        -ResumeSessionId 'contract-cache-high' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner rejects resume of a non-reusable cache-heavy session' `
        (-not [bool]$cacheResumeProbe.Completed)

    $cacheErrorProbe = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'cache-error' `
        -SurfaceId 'surface-a' `
        -ResumeSessionId 'contract-live' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner rejects a cache-heavy errored resume fail-closed' `
        (-not [bool]$cacheErrorProbe.Completed)
    $cacheErrorMapping = Read-Utf8File (
        Join-Path $sharedRegistry 'contract-live.json'
    ) | ConvertFrom-Json
    Assert-True 'cache-heavy errored resume remains non-reusable' `
        ($cacheErrorMapping.reusable -eq $false)
    $cacheErrorRetry = Invoke-RunnerBehaviorProbe `
        $runnerPath $probeRoot 'cache-error-retry' `
        -SurfaceId 'surface-a' `
        -ResumeSessionId 'contract-live' `
        -SessionRegistryDirectory $sharedRegistry
    Assert-True 'runner refuses the next launch after a cache-heavy errored resume' `
        (-not [bool]$cacheErrorRetry.Completed)

    $errorProbe = Invoke-RunnerBehaviorProbe $runnerPath $probeRoot 'error-result'
    Assert-True 'runner rejects an is_error budget-abort result fail-closed' `
        (-not [bool]$errorProbe.Completed)
    $emptyProbe = Invoke-RunnerBehaviorProbe $runnerPath $probeRoot 'empty-result'
    Assert-True 'runner rejects an empty success result fail-closed' `
        (-not [bool]$emptyProbe.Completed)
    $badSessionProbe = Invoke-RunnerBehaviorProbe $runnerPath $probeRoot 'bad-session-id'
    Assert-True 'runner rejects an unsafe session ID before filesystem use' `
        (-not [bool]$badSessionProbe.Completed)

    $fallbackRoot = Join-Path $probeRoot 'path-fallback'
    New-Item -ItemType Directory -Force -Path $fallbackRoot | Out-Null
    $fallbackSentinel = Join-Path $fallbackRoot 'fallback-invoked.txt'
    $fallbackCommand = Join-Path $fallbackRoot 'claude.cmd'
    Write-Utf8NoBom $fallbackCommand @"
@echo off
echo invoked> "$fallbackSentinel"
exit /b 0
"@
    $oldProcessPath = [Environment]::GetEnvironmentVariable('PATH', 'Process')
    $priorErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        [Environment]::SetEnvironmentVariable(
            'PATH',
            $fallbackRoot + [IO.Path]::PathSeparator + $oldProcessPath,
            'Process'
        )
        $missingBinaryOutput = @(
            & ([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) `
                -NoProfile -ExecutionPolicy Bypass -File $runnerPath `
                -Mode Start `
                -Packet (Join-Path $probeRoot 'live\packet.md') `
                -RunDirectory (Join-Path $probeRoot 'missing-binary-run') `
                -SurfaceId 'missing-binary' `
                -ClaudePath (Join-Path $fallbackRoot 'does-not-exist.exe') 2>&1
        )
        $missingBinaryExit = $LASTEXITCODE
    }
    finally {
        [Environment]::SetEnvironmentVariable('PATH', $oldProcessPath, 'Process')
        $ErrorActionPreference = $priorErrorAction
    }
    Assert-True 'missing configured Claude binary fails before any PATH fallback' `
        ($missingBinaryExit -ne 0 -and
         -not (Test-Path -LiteralPath $fallbackSentinel) -and
         ($missingBinaryOutput -join [Environment]::NewLine) -match
            'PATH fallback is forbidden')

    $priorErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $limitOutput = @(
            & ([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) `
                -NoProfile -ExecutionPolicy Bypass -File $runnerPath `
                -Mode Start `
                -Packet (Join-Path $probeRoot 'live\packet.md') `
                -RunDirectory (Join-Path $probeRoot 'invalid-limit-run') `
                -SurfaceId 'invalid-limit' `
                -MaxResultCharacters 50000 2>&1
        )
        $limitExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $priorErrorAction
    }
    Assert-True 'runner rejects a result ceiling above 16000 at parameter binding' `
        ($limitExit -ne 0) `
        ($limitOutput -join [Environment]::NewLine)

    $ErrorActionPreference = 'Continue'
    try {
        $missingSurfaceOutput = @(
            & ([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) `
                -NoProfile -ExecutionPolicy Bypass -File $runnerPath `
                -Mode Start `
                -Packet (Join-Path $probeRoot 'live\packet.md') `
                -RunDirectory (Join-Path $probeRoot 'missing-surface-run') 2>&1
        )
        $missingSurfaceExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $priorErrorAction
    }
    Assert-True 'runner rejects Start without a surface identity' `
        ($missingSurfaceExit -ne 0) `
        ($missingSurfaceOutput -join [Environment]::NewLine)
}
finally {
    if (Test-Path -LiteralPath $probeRoot) {
        $resolvedProbeRoot = [IO.Path]::GetFullPath(
            (Resolve-Path -LiteralPath $probeRoot).Path
        )
        if ($resolvedProbeRoot.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and
            [IO.Path]::GetFileName($resolvedProbeRoot) -match '^claude-review-contract-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $resolvedProbeRoot -Recurse -Force
        } else {
            throw "Refusing unsafe probe cleanup path: $resolvedProbeRoot"
        }
    }
}

if ($script:Passed -ne $EXPECTED_EXACT) {
    Write-Failure 'terminal exact assertion count' `
        "expected exactly $EXPECTED_EXACT, got $($script:Passed)"
}
Write-Output "PASSED=$($script:Passed) FAILED=$($script:Failed) EXPECTED_EXACT=$EXPECTED_EXACT"
if ($script:Failed -gt 0) { exit 1 }
exit 0
