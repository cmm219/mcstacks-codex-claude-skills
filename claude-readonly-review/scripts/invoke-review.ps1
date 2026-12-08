[CmdletBinding()]
param(
    [ValidateSet('Start', 'Status', 'Worker')]
    [string]$Mode = 'Start',
    [string]$Packet,
    [string]$RunDirectory,
    [string]$Model = 'claude-opus-5',
    [ValidateSet('low', 'medium', 'high', 'xhigh', 'max')]
    [string]$Effort = 'high',
    [ValidateRange(0.05, 10.0)]
    [double]$MaxBudgetUsd = 1.0,
    [ValidateRange(1000, 16000)]
    [int]$MaxResultCharacters = 16000,
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$')]
    [string]$SurfaceId,
    [string]$SessionRegistryDirectory,
    [string]$ResumeSessionId,
    [string]$ClaudePath = (Join-Path $env:APPDATA 'npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe'),
    [string]$SafetyReceiptPath
)

$ErrorActionPreference = 'Stop'
if (-not $SafetyReceiptPath) {
    $SafetyReceiptPath = Join-Path `
        $PSScriptRoot `
        '..\references\claude-cli-safety-receipt.json'
}

function Resolve-FullPath([string]$PathValue) {
    return [System.IO.Path]::GetFullPath($PathValue)
}

function Write-Utf8NoBom([string]$PathValue, [string]$Value) {
    [System.IO.File]::WriteAllText($PathValue, $Value, [System.Text.UTF8Encoding]::new($false))
}

function Read-Utf8Strict([string]$PathValue) {
    return [System.IO.File]::ReadAllText(
        $PathValue,
        [System.Text.UTF8Encoding]::new($false, $true)
    )
}

function Assert-ClaudeCliSafetySurface(
    [string]$PathValue,
    [string]$ReceiptPathValue
) {
    if (-not (Test-Path -LiteralPath $PathValue -PathType Leaf)) {
        throw "Claude CLI not found; PATH fallback is forbidden: $PathValue"
    }
    if (-not (Test-Path -LiteralPath $ReceiptPathValue -PathType Leaf)) {
        throw "Claude CLI safety receipt not found: $ReceiptPathValue"
    }
    $receipt = Read-Utf8Strict $ReceiptPathValue |
        ConvertFrom-Json -ErrorAction Stop
    $binaryFileHash = Get-FileHash -LiteralPath $PathValue -Algorithm SHA256
    $binaryHash = ([string]$binaryFileHash.Hash).ToLowerInvariant()
    if ([int]$receipt.schema_version -ne 1 -or
        [string]$receipt.executable_sha256 -cne $binaryHash -or
        $receipt.unknown_flag_rejected -ne $true -or
        $receipt.invalid_permission_mode_rejected -ne $true -or
        $receipt.tools_empty_documented_as_disable_all -ne $true -or
        $receipt.live_tool_denial_probe.marker_observed -ne $false -or
        [int]$receipt.live_tool_denial_probe.exit_code -ne 0) {
        throw (
            'Claude CLI safety receipt is missing, stale, or does not prove zero-tool execution. ' +
            'After an intentional Claude upgrade, use scripts\refresh-safety-receipt.ps1; ' +
            'Start never refreshes receipts automatically.'
        )
    }

    $helpOutput = @(& $PathValue --help 2>&1)
    $helpExit = $LASTEXITCODE
    $helpText = $helpOutput -join [Environment]::NewLine
    if ($helpExit -ne 0) {
        throw "Claude CLI safety preflight could not read --help: $helpText"
    }
    if ($helpText -notmatch '(?s)--tools\s+<tools\.\.\.>.*?Use "" to disable all\s+tools') {
        throw 'Claude CLI does not attest that an empty --tools value disables all tools.'
    }
    if ($helpText -notmatch '(?s)--permission-mode\s+<mode>.*?dontAsk') {
        throw 'Claude CLI does not advertise the required dontAsk permission mode.'
    }

    $priorErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $unknownOutput = @(
            '' | & $PathValue `
                '--tools-nonexistent=' `
                '--safe-mode' `
                '--tools=' `
                '--permission-mode' 'dontAsk' `
                '--disable-slash-commands' `
                '--output-format' 'json' `
                '-p' 2>&1
        )
        $unknownExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $priorErrorAction
    }
    if ($unknownExit -eq 0 -or
        ($unknownOutput -join [Environment]::NewLine) -notmatch 'unknown option') {
        throw 'Claude CLI did not reject an unknown sibling of --tools.'
    }

    $ErrorActionPreference = 'Continue'
    try {
        $invalidModeOutput = @(
            & $PathValue `
                '--permission-mode' 'crewchief-invalid-mode' `
                '--version' 2>&1
        )
        $invalidModeExit = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $priorErrorAction
    }
    if ($invalidModeExit -eq 0 -or
        ($invalidModeOutput -join [Environment]::NewLine) -notmatch 'invalid') {
        throw 'Claude CLI did not reject an invalid permission mode.'
    }
}

function Assert-SessionId([string]$SessionId, [string]$Source) {
    if ($SessionId -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,63}$') {
        throw "$Source session ID contains unsupported characters."
    }
}

function Write-SessionMapping(
    [string]$RegistryPath,
    [string]$SessionId,
    [string]$SurfaceIdValue,
    [bool]$Reusable,
    [long]$CacheRead,
    [string]$Reason
) {
    Assert-SessionId $SessionId 'Claude'
    New-Item -ItemType Directory -Force -Path $RegistryPath | Out-Null
    $mappingPath = Join-Path $RegistryPath ($SessionId + '.json')
    if (Test-Path -LiteralPath $mappingPath -PathType Leaf) {
        $existingMapping = Read-Utf8Strict $mappingPath |
            ConvertFrom-Json -ErrorAction Stop
        if ([string]$existingMapping.surface_id -cne $SurfaceIdValue) {
            throw 'Claude session is already registered to a different surface.'
        }
    }
    $mappingRecord = [ordered]@{
        session_id = $SessionId
        surface_id = $SurfaceIdValue
        reusable = $Reusable
        cache_read_input_tokens = $CacheRead
        reason = $Reason
        recorded_utc = [DateTime]::UtcNow.ToString('o')
    }
    Write-Utf8NoBom $mappingPath ($mappingRecord | ConvertTo-Json -Depth 4)
}

if ($Mode -eq 'Worker') {
    if (-not $SurfaceId) {
        throw '-SurfaceId is required for Worker.'
    }
    $packetPath = Resolve-FullPath $Packet
    $runPath = Resolve-FullPath $RunDirectory
    $responsePath = Join-Path $runPath 'response.json'
    $stderrPath = Join-Path $runPath 'stderr.txt'
    $exitPath = Join-Path $runPath 'exit-code.txt'
    $raw = $null
    $exitCode = 1

    try {
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        $OutputEncoding = $utf8NoBom
        $global:OutputEncoding = $utf8NoBom
        try {
            [Console]::OutputEncoding = $utf8NoBom
        }
        catch [System.IO.IOException] {
            # Redirected Windows PowerShell hosts can have no console handle.
        }
        $arguments = @(
            '--model', $Model,
            '--effort', $Effort,
            '--max-budget-usd', $MaxBudgetUsd.ToString(
                '0.00',
                [Globalization.CultureInfo]::InvariantCulture
            ),
            '--safe-mode',
            '--tools=',
            '--permission-mode', 'dontAsk',
            '--disable-slash-commands',
            '--system-prompt', 'You are a text-only independent reviewer. You have no tools. Do not invoke or request tools, inspect the filesystem, or write plan files. Use only the user-provided packet. Be blocker-first and concise: return at most 12 actionable findings and 2,500 words; omit optional polish unless the packet explicitly requests it. Return the requested review directly in your final response.',
            '--output-format', 'json'
        )
        if ($ResumeSessionId) {
            $arguments += @('--resume', $ResumeSessionId)
        }
        $arguments += '-p'
        $raw = Read-Utf8Strict $packetPath |
            & $ClaudePath @arguments 2> $stderrPath
        $exitCode = $LASTEXITCODE
        Write-Utf8NoBom $responsePath (($raw -join [Environment]::NewLine))
    }
    catch {
        Write-Utf8NoBom $stderrPath $_.Exception.ToString()
        $exitCode = 1
    }
    finally {
        Write-Utf8NoBom $exitPath ([string]$exitCode)
    }
    exit $exitCode
}

if (-not $RunDirectory) {
    throw '-RunDirectory is required.'
}

$runPath = Resolve-FullPath $RunDirectory
$statePath = Join-Path $runPath 'state.json'
$exitPath = Join-Path $runPath 'exit-code.txt'
$responsePath = Join-Path $runPath 'response.json'
$stderrPath = Join-Path $runPath 'stderr.txt'

if ($Mode -eq 'Start') {
    if (-not $Packet) {
        throw '-Packet is required for Start.'
    }
    $packetPath = Resolve-FullPath $Packet
    if (-not (Test-Path -LiteralPath $packetPath -PathType Leaf)) {
        throw "Packet not found: $packetPath"
    }
    $resolvedSafetyReceipt = Resolve-FullPath $SafetyReceiptPath
    Assert-ClaudeCliSafetySurface $ClaudePath $resolvedSafetyReceipt
    if (-not $SurfaceId) {
        throw '-SurfaceId is required for Start.'
    }

    New-Item -ItemType Directory -Force -Path $runPath | Out-Null
    $registryPath = if ($SessionRegistryDirectory) {
        Resolve-FullPath $SessionRegistryDirectory
    } else {
        Resolve-FullPath (
            Join-Path (Split-Path -Parent $runPath) 'session-surfaces'
        )
    }
    New-Item -ItemType Directory -Force -Path $registryPath | Out-Null
    if ($ResumeSessionId) {
        Assert-SessionId $ResumeSessionId 'Resume'
        $mappingPath = Join-Path $registryPath ($ResumeSessionId + '.json')
        if (-not (Test-Path -LiteralPath $mappingPath -PathType Leaf)) {
            throw 'Resume session is not registered to this packet surface.'
        }
        $mapping = Get-Content -Raw -LiteralPath $mappingPath |
            ConvertFrom-Json -ErrorAction Stop
        if ([string]$mapping.surface_id -cne $SurfaceId) {
            throw (
                "Resume session belongs to surface '$($mapping.surface_id)', " +
                "not '$SurfaceId'."
            )
        }
        if ($mapping.reusable -ne $true) {
            throw 'Resume session crossed the cache-read reset threshold.'
        }
        Write-SessionMapping `
            $registryPath `
            $ResumeSessionId `
            $SurfaceId `
            $false `
            ([long]$mapping.cache_read_input_tokens) `
            'resume-launch-in-progress'
    }
    Remove-Item -Force -ErrorAction SilentlyContinue $statePath, $exitPath, $responsePath, $stderrPath

    $workerArguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', ('"' + $PSCommandPath + '"'),
        '-Mode', 'Worker',
        '-Packet', ('"' + $packetPath + '"'),
        '-RunDirectory', ('"' + $runPath + '"'),
        '-Model', $Model,
        '-Effort', $Effort,
        '-MaxBudgetUsd', $MaxBudgetUsd.ToString(
            '0.00',
            [Globalization.CultureInfo]::InvariantCulture
        ),
        '-MaxResultCharacters', ([string]$MaxResultCharacters),
        '-SurfaceId', $SurfaceId,
        '-SessionRegistryDirectory', ('"' + $registryPath + '"'),
        '-ClaudePath', ('"' + $ClaudePath + '"')
    )
    if ($ResumeSessionId) {
        $workerArguments += @('-ResumeSessionId', $ResumeSessionId)
    }

    $workerHost = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    if (-not (Test-Path -LiteralPath $workerHost -PathType Leaf)) {
        throw "Unable to resolve the current PowerShell host: $workerHost"
    }
    $process = Start-Process -FilePath $workerHost -WindowStyle Hidden -ArgumentList $workerArguments -PassThru
    $state = [ordered]@{
        status = 'running'
        pid = $process.Id
        started_utc = [DateTime]::UtcNow.ToString('o')
        packet = $packetPath
        model = $Model
        effort = $Effort
        max_budget_usd = $MaxBudgetUsd
        max_result_characters = $MaxResultCharacters
        surface_id = $SurfaceId
        session_registry_directory = $registryPath
        safety_receipt = $resolvedSafetyReceipt
        resume_session_id = $ResumeSessionId
        response = $responsePath
        stderr = $stderrPath
        exit_code = $exitPath
    }
    Write-Utf8NoBom $statePath ($state | ConvertTo-Json -Depth 4)
    $state | ConvertTo-Json -Depth 4
    exit 0
}

if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
    throw "Run state not found: $statePath"
}

$state = Read-Utf8Strict $statePath | ConvertFrom-Json -ErrorAction Stop
if (-not (Test-Path -LiteralPath $exitPath -PathType Leaf)) {
    $process = Get-Process -Id $state.pid -ErrorAction SilentlyContinue
    if ($process) {
        [ordered]@{
            status = 'running'
            pid = $state.pid
            started_utc = $state.started_utc
            packet = $state.packet
            model = $state.model
            effort = $state.effort
            max_budget_usd = $state.max_budget_usd
            surface_id = $state.surface_id
        } | ConvertTo-Json -Depth 4
        exit 0
    }
    [ordered]@{
        status = 'failed'
        reason = 'Worker exited without writing an exit code.'
        run_directory = $runPath
    } | ConvertTo-Json -Depth 4
    exit 1
}

$exitCode = [int](Get-Content -Raw -LiteralPath $exitPath)
if ($exitCode -ne 0) {
    $errorText = ''
    try {
        if (Test-Path -LiteralPath $stderrPath -PathType Leaf) {
            $errorText = (Get-Content -LiteralPath $stderrPath -Tail 40) -join [Environment]::NewLine
        }
    } catch {
        # A missing/unreadable diagnostic must not hide the failed status.
        $errorText = ''
    }
    $fromStderr = -not [string]::IsNullOrWhiteSpace($errorText)
    if (-not $fromStderr) {
        $errorText = 'Claude worker failed without usable error details.'
        try {
            if ((Test-Path -LiteralPath $responsePath -PathType Leaf) -and
                (Get-Item -LiteralPath $responsePath).Length -le 8MB) {
                $errorJson = Read-Utf8Strict $responsePath
                if ($errorJson.TrimStart().StartsWith('{')) {
                    $errorEnvelope = $errorJson | ConvertFrom-Json -ErrorAction Stop
                    if ($errorEnvelope -is [pscustomobject] -and
                        $errorEnvelope.PSObject.Properties.Match('is_error').Count -eq 1 -and
                        $errorEnvelope.PSObject.Properties.Match('result').Count -eq 1 -and
                        $errorEnvelope.is_error -is [bool] -and $errorEnvelope.is_error -and
                        $errorEnvelope.result -is [string] -and
                        -not [string]::IsNullOrWhiteSpace($errorEnvelope.result)) {
                        # Provider text is diagnostic data, never approval or retry instructions.
                        $errorText = $errorEnvelope.result
                    }
                }
            }
        } catch {
            # Keep the generic failure when the saved response cannot be decoded.
        }
    }
    if ($errorText.Length -gt 16000) {
        if ($fromStderr) {
            $errorText = $errorText.Substring($errorText.Length - 16000)
            if ([char]::IsLowSurrogate($errorText[0])) { $errorText = $errorText.Substring(1) }
        } else {
            $errorText = $errorText.Substring(0, 16000)
            if ([char]::IsHighSurrogate($errorText[15999])) { $errorText = $errorText.Substring(0, 15999) }
        }
    }
    [ordered]@{
        status = 'failed'
        exit_code = $exitCode
        error = $errorText
        run_directory = $runPath
    } | ConvertTo-Json -Depth 4
    exit 1
}

$review = Read-Utf8Strict $responsePath | ConvertFrom-Json -ErrorAction Stop
if (-not $review.session_id) {
    throw 'Claude review returned no session_id.'
}
$sessionId = [string]$review.session_id
Assert-SessionId $sessionId 'Claude review'
if ($state.resume_session_id -and
    $sessionId -cne [string]$state.resume_session_id) {
    throw 'Claude review returned a different session ID after resume.'
}
$cacheRead = 0L
if ($review.usage -and
    $review.usage.PSObject.Properties['cache_read_input_tokens']) {
    $cacheRead = [long]$review.usage.cache_read_input_tokens
}
$registryPath = Resolve-FullPath ([string]$state.session_registry_directory)
Write-SessionMapping `
    $registryPath `
    $sessionId `
    ([string]$state.surface_id) `
    $false `
    $cacheRead `
    'result-envelope-unvalidated'

$resultText = [string]$review.result
if ($review.is_error -eq $true) {
    throw "Claude review returned is_error: $($review.subtype)."
}
if ([string]$review.subtype -cne 'success') {
    throw "Claude review subtype was '$($review.subtype)', not 'success'."
}
if ([string]::IsNullOrWhiteSpace($resultText)) {
    throw 'Claude review returned an empty result.'
}
if ($resultText.Length -gt [int]$state.max_result_characters) {
    throw (
        "Claude review exceeded the bounded result contract: " +
        "$($resultText.Length) characters > $($state.max_result_characters)."
    )
}
$models = @($review.modelUsage.PSObject.Properties.Name)
$escapedModel = [regex]::Escape($state.model)
if (-not ($models -match ('^' + $escapedModel + '(?:$|[-.])'))) {
    throw "Requested model did not answer this review. Observed: $($models -join ', ')"
}
$sessionReusable = $cacheRead -le 80000
Write-SessionMapping `
    $registryPath `
    $sessionId `
    ([string]$state.surface_id) `
    $sessionReusable `
    $cacheRead `
    $(if ($sessionReusable) {
        'validated-under-cache-threshold'
    } else {
        'validated-over-cache-threshold'
    })
$state | Add-Member -NotePropertyName status -NotePropertyValue 'complete' -Force
$state | Add-Member -NotePropertyName cache_read_input_tokens -NotePropertyValue $cacheRead -Force
$state | Add-Member -NotePropertyName session_reusable -NotePropertyValue $sessionReusable -Force
Write-Utf8NoBom $statePath ($state | ConvertTo-Json -Depth 6)

[ordered]@{
    status = 'complete'
    session_id = $review.session_id
    result = $resultText
    models = $models
    effort = $state.effort
    max_budget_usd = $state.max_budget_usd
    surface_id = $state.surface_id
    cache_read_input_tokens = $cacheRead
    session_reusable = $sessionReusable
    usage = $review.usage
    total_cost_usd = $review.total_cost_usd
    run_directory = $runPath
} | ConvertTo-Json -Depth 8
