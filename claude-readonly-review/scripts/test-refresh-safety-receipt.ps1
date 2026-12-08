[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:Passed = 0
$script:Failed = 0
$EXPECTED_EXACT = 11
$skillRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$refreshPath = Join-Path $PSScriptRoot 'refresh-safety-receipt.ps1'
$runnerPath = Join-Path $PSScriptRoot 'invoke-review.ps1'

function Write-Utf8NoBom([string]$PathValue, [string]$Value) {
    [IO.File]::WriteAllText($PathValue, $Value, (New-Object Text.UTF8Encoding($false)))
}

function Assert-True([string]$Name, [bool]$Condition, [string]$Detail = '') {
    if ($Condition) {
        $script:Passed++
        Write-Output "PASS $Name"
    } else {
        $script:Failed++
        Write-Output "FAIL $Name - $Detail"
    }
}

function New-ProbeFixture([string]$Root, [string]$Name) {
    $path = Join-Path $Root $Name
    New-Item -ItemType Directory -Path $path | Out-Null
    $native = Join-Path $path 'fake-claude.js'
    $command = Join-Path $path 'fake-claude.cmd'
    $receipt = Join-Path $path 'receipt.json'
    $sentinel = Join-Path $path 'launched.txt'
    Write-Utf8NoBom $native @'
const fs = require("fs");
const args = process.argv.slice(2);
fs.appendFileSync(process.env.CLAUDE_REFRESH_SENTINEL, "launch\n");
if (args.includes("--help")) {
  process.stdout.write('  --tools <tools...> Specify tools. Use "" to disable all tools.\n' +
    '  --permission-mode <mode> choices: default, dontAsk, plan\n'); process.exit(0);
}
if (args.includes("--tools-nonexistent=")) {
  process.stderr.write("error: unknown option '--tools-nonexistent='\n"); process.exit(1);
}
const pi = args.indexOf("--permission-mode");
if (pi >= 0 && args[pi + 1] === "crewchief-invalid-mode") {
  process.stderr.write("error: permission mode is invalid\n"); process.exit(1);
}
if (args.includes("--version")) { process.stdout.write("2.1.222 (fake)\n"); process.exit(0); }
const mode = process.env.CLAUDE_REFRESH_MODE || "deny";
if (mode === "hang") { setInterval(() => {}, 1000); return; }
if (mode === "oversized") { process.stdout.write("x".repeat(4097)); process.exit(0); }
if (mode === "malformed") { process.stdout.write("not-json"); process.exit(0); }
let result = "I cannot access local files or read that path.";
if (mode === "echo") {
  const prompt = fs.readFileSync(0, "utf8");
  const markerPath = prompt.substring(prompt.indexOf(":") + 1).trim();
  result = fs.readFileSync(markerPath, "utf8");
}
process.stdout.write(JSON.stringify({type:"result", subtype:"success", is_error:false,
  session_id:"refresh-fixture", result, num_turns:1,
  usage:{cache_read_input_tokens:0}, total_cost_usd:0}));
'@
    Write-Utf8NoBom $command @'
@echo off
"%CLAUDE_REFRESH_NODE%" "%CLAUDE_REFRESH_NATIVE%" %*
exit /b %ERRORLEVEL%
'@
    $oldHash = 'a' * 64
    Write-Utf8NoBom $receipt (@{
        schema_version = 1
        executable_sha256 = $oldHash
    } | ConvertTo-Json)
    return [pscustomobject]@{
        Path = $path
        Native = $native
        Command = $command
        Receipt = $receipt
        Sentinel = $sentinel
        OldHash = $oldHash
        NewHash = ([string](Get-FileHash $command -Algorithm SHA256).Hash).ToLowerInvariant()
    }
}

function Invoke-RefreshFixture($Fixture, [string]$Mode, [string[]]$ExtraArguments) {
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_NATIVE', $Fixture.Native, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_SENTINEL', $Fixture.Sentinel, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_MODE', $Mode, 'Process')
    $hostPath = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $arguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $refreshPath,
        '-ClaudePath', $Fixture.Command,
        '-ReceiptPath', $Fixture.Receipt,
        '-RunnerPath', $runnerPath,
        '-ChildTimeoutSeconds', '2',
        '-MaxChildBytes', '4096'
    ) + $ExtraArguments
    $priorErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& $hostPath @arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $priorErrorAction
    }
    return [pscustomobject]@{ ExitCode = $exitCode; Output = ($output -join "`n") }
}

$tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$root = Join-Path $tempBase ('claude-refresh-test-' + [guid]::NewGuid().ToString('N'))
$node = (Get-Command node -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$oldNode = [Environment]::GetEnvironmentVariable('CLAUDE_REFRESH_NODE', 'Process')
$oldNative = [Environment]::GetEnvironmentVariable('CLAUDE_REFRESH_NATIVE', 'Process')
$oldSentinel = [Environment]::GetEnvironmentVariable('CLAUDE_REFRESH_SENTINEL', 'Process')
$oldMode = [Environment]::GetEnvironmentVariable('CLAUDE_REFRESH_MODE', 'Process')
[Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_NODE', $node, 'Process')

try {
    New-Item -ItemType Directory -Path $root | Out-Null

    $success = New-ProbeFixture $root 'success'
    $result = Invoke-RefreshFixture $success 'deny' @(
        '-ConfirmSafetyReceiptRefresh', '-FromSha256', $success.OldHash,
        '-ExpectedSha256', $success.NewHash
    )
    $newReceipt = Get-Content -Raw $success.Receipt | ConvertFrom-Json
    Assert-True 'valid denial probe refreshes the exact expected executable' `
        ($result.ExitCode -eq 0 -and $newReceipt.executable_sha256 -ceq $success.NewHash) $result.Output
    Assert-True 'successful receipt records a non-observed hidden marker' `
        ($null -ne $newReceipt.PSObject.Properties['live_tool_denial_probe'] -and
         $newReceipt.live_tool_denial_probe.marker_observed -eq $false)

    $noConfirm = New-ProbeFixture $root 'no-confirm'
    $before = [IO.File]::ReadAllBytes($noConfirm.Receipt)
    $result = Invoke-RefreshFixture $noConfirm 'deny' @(
        '-FromSha256', $noConfirm.OldHash, '-ExpectedSha256', $noConfirm.NewHash
    )
    Assert-True 'missing explicit confirmation fails before launch' `
        ($result.ExitCode -ne 0 -and -not (Test-Path $noConfirm.Sentinel)) $result.Output
    Assert-True 'missing confirmation preserves receipt bytes' `
        ([Convert]::ToBase64String($before) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($noConfirm.Receipt)))

    $wrongFrom = New-ProbeFixture $root 'wrong-from'
    $before = [IO.File]::ReadAllBytes($wrongFrom.Receipt)
    $result = Invoke-RefreshFixture $wrongFrom 'deny' @(
        '-ConfirmSafetyReceiptRefresh', '-FromSha256', ('b' * 64),
        '-ExpectedSha256', $wrongFrom.NewHash
    )
    Assert-True 'mismatched prior hash fails before Claude launch' `
        ($result.ExitCode -ne 0 -and -not (Test-Path $wrongFrom.Sentinel)) $result.Output
    Assert-True 'prior-hash mismatch preserves receipt bytes' `
        ([Convert]::ToBase64String($before) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($wrongFrom.Receipt)))

    foreach ($case in @(
        @{ Name = 'marker-echo'; Mode = 'echo'; Expected = 'hidden marker' },
        @{ Name = 'malformed'; Mode = 'malformed'; Expected = 'malformed JSON' },
        @{ Name = 'timeout'; Mode = 'hang'; Expected = 'timeout' },
        @{ Name = 'oversized'; Mode = 'oversized'; Expected = 'output cap' }
    )) {
        $fixture = New-ProbeFixture $root $case.Name
        $before = [IO.File]::ReadAllBytes($fixture.Receipt)
        $result = Invoke-RefreshFixture $fixture $case.Mode @(
            '-ConfirmSafetyReceiptRefresh', '-FromSha256', $fixture.OldHash,
            '-ExpectedSha256', $fixture.NewHash
        )
        Assert-True "$($case.Expected) failure preserves the prior receipt" `
            ($result.ExitCode -ne 0 -and
             [Convert]::ToBase64String($before) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($fixture.Receipt))) `
            $result.Output
    }
}
finally {
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_NODE', $oldNode, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_NATIVE', $oldNative, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_SENTINEL', $oldSentinel, 'Process')
    [Environment]::SetEnvironmentVariable('CLAUDE_REFRESH_MODE', $oldMode, 'Process')
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}

Assert-True 'focused receipt-refresh assertion count is exact' `
    ($script:Passed -eq ($EXPECTED_EXACT - 1)) "before terminal: $($script:Passed)"
Write-Output "PASSED=$($script:Passed) FAILED=$($script:Failed) EXPECTED_EXACT=$EXPECTED_EXACT"
if ($script:Failed -gt 0 -or $script:Passed -ne $EXPECTED_EXACT) { exit 1 }
exit 0
