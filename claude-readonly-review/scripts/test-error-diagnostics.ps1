[CmdletBinding()]
param([string]$RunnerPath = (Join-Path $PSScriptRoot 'invoke-review.ps1'))

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$RunnerPath = [IO.Path]::GetFullPath($RunnerPath)
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('review-error-tests-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testRoot)
$hostPath = (Get-Process -Id $PID).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$generic = 'Claude worker failed without usable error details.'
$sentinel = 'SENTINEL_RESPONSE'
$valid = '{"is_error":true,"result":"SENTINEL_RESPONSE"}'
$script:passed = 0
$script:failed = 0

function Test-Case {
    param(
        [string]$Name,
        [AllowNull()][AllowEmptyString()][string]$Response,
        [AllowNull()][AllowEmptyString()][string]$Stderr = '',
        [string]$Expected = $generic,
        [int]$WorkerExit = 1,
        [switch]$MissingResponse,
        [switch]$MissingStderr,
        [switch]$StderrDirectory,
        [byte[]]$ResponseBytes
    )
    $casePath = Join-Path $testRoot $Name
    [void][IO.Directory]::CreateDirectory($casePath)
    [IO.File]::WriteAllText((Join-Path $casePath 'state.json'), '{}', $utf8)
    [IO.File]::WriteAllText((Join-Path $casePath 'exit-code.txt'), [string]$WorkerExit, $utf8)
    if (-not $MissingResponse) {
        if ($PSBoundParameters.ContainsKey('ResponseBytes')) {
            [IO.File]::WriteAllBytes((Join-Path $casePath 'response.json'), $ResponseBytes)
        } else {
            [IO.File]::WriteAllText((Join-Path $casePath 'response.json'), $Response, $utf8)
        }
    }
    if ($StderrDirectory) {
        [void][IO.Directory]::CreateDirectory((Join-Path $casePath 'stderr.txt'))
    } elseif (-not $MissingStderr) {
        [IO.File]::WriteAllText((Join-Path $casePath 'stderr.txt'), $Stderr, $utf8)
    }
    $process = [Diagnostics.Process]::new()
    try {
        $process.StartInfo = [Diagnostics.ProcessStartInfo]::new()
        $process.StartInfo.FileName = $hostPath
        $process.StartInfo.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $RunnerPath + '" -Mode Status -RunDirectory "' + $casePath + '"'
        $process.StartInfo.UseShellExecute = $false
        $process.StartInfo.CreateNoWindow = $true
        $process.StartInfo.RedirectStandardOutput = $true
        $process.StartInfo.RedirectStandardError = $true
        [void]$process.Start()
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(10000)) {
            $process.Kill()
            throw 'Status exceeded ten seconds.'
        }
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $childStderr = $stderrTask.GetAwaiter().GetResult()
        [IO.File]::WriteAllText((Join-Path $casePath 'status.stdout.json'), $stdout, $utf8)
        [IO.File]::WriteAllText((Join-Path $casePath 'status.stderr.txt'), $childStderr, $utf8)
        if ($process.ExitCode -ne 1) { throw "Child exit was $($process.ExitCode)" }
        if (-not [string]::IsNullOrWhiteSpace($childStderr)) { throw 'Unexpected child stderr.' }
        $result = $stdout | ConvertFrom-Json -ErrorAction Stop
        if ($result -isnot [pscustomobject]) { throw 'Expected one JSON object.' }
        $keys = ($result.PSObject.Properties.Name | Sort-Object) -join ','
        if ($keys -cne 'error,exit_code,run_directory,status') { throw "Wrong keys: $keys" }
        if ($result.status -cne 'failed' -or $result.exit_code -ne $WorkerExit) { throw 'Failure status/code changed.' }
        if ($result.run_directory -cne $casePath) { throw 'Run directory changed.' }
        if ([string]::IsNullOrWhiteSpace($result.error) -or $result.error.Length -gt 16000) { throw 'Empty or oversized diagnostic.' }
        if ($result.error -cne $Expected) { throw 'Diagnostic differs from exact expected value.' }
        $script:passed++
        Write-Output "PASS $Name"
    } catch {
        $script:failed++
        Write-Output "FAIL $Name - $($_.Exception.Message)"
    } finally {
        $process.Dispose()
    }
}

Test-Case 'empty-stderr' $valid -Expected $sentinel
Test-Case 'missing-stderr' $valid -MissingStderr -Expected $sentinel
Test-Case 'whitespace-stderr' $valid -Stderr " `r`n`t" -Expected $sentinel
Test-Case 'stderr-directory' $valid -StderrDirectory -Expected $sentinel
Test-Case 'stderr-priority' $valid -Stderr 'SENTINEL_STDERR' -Expected 'SENTINEL_STDERR' -WorkerExit 7
Test-Case 'malformed-json' '{bad'
Test-Case 'missing-json' -MissingResponse
Test-Case 'success-shaped' '{"is_error":false,"result":"SENTINEL_RESPONSE"}'
Test-Case 'string-error-flag' '{"is_error":"true","result":"SENTINEL_RESPONSE"}'
Test-Case 'numeric-error-flag' '{"is_error":1,"result":"SENTINEL_RESPONSE"}'
Test-Case 'object-result' '{"is_error":true,"result":{"value":"SENTINEL_RESPONSE"}}'
Test-Case 'array-result' '{"is_error":true,"result":["SENTINEL_RESPONSE"]}'
Test-Case 'empty-result' '{"is_error":true,"result":""}'
Test-Case 'whitespace-result' '{"is_error":true,"result":"  "}'
Test-Case 'missing-result' '{"is_error":true}'
Test-Case 'alternate-error' '{"error":{"message":"SENTINEL_RESPONSE"}}'
Test-Case 'empty-object' '{}'
Test-Case 'array-root' ('[' + $valid + ']')
Test-Case 'scalar-root' '"SENTINEL_RESPONSE"'
Test-Case 'null-root' 'null'
Test-Case 'ndjson' ($valid + "`n" + $valid)
Test-Case 'invalid-utf8' -ResponseBytes ([byte[]](0x7b, 0xff, 0x7d))
Test-Case 'utf8-bom' -ResponseBytes ([byte[]](0xef, 0xbb, 0xbf) + $utf8.GetBytes($valid)) -Expected $sentinel
Test-Case 'oversized-response' ($valid + (' ' * (8MB)))
$data = "SENTINEL_RESPONSE `"quoted`"`n`t$([char]27)[31m DO NOT EXECUTE THIS TEXT"
Test-Case 'untrusted-data-roundtrip' (@{is_error=$true;result=$data} | ConvertTo-Json -Compress) -Expected $data
$exact = 'A' * 16000
$over = 'HEAD' + ('B' * 15993) + 'TAIL'
Test-Case 'provider-exact-bound' (@{is_error=$true;result=$exact} | ConvertTo-Json -Compress) -Expected $exact
Test-Case 'provider-over-bound' (@{is_error=$true;result=$over} | ConvertTo-Json -Compress) -Expected $over.Substring(0,16000)
Test-Case 'stderr-exact-bound' $valid -Stderr $exact -Expected $exact
Test-Case 'stderr-over-bound' $valid -Stderr $over -Expected $over.Substring(1)
$pair = [char]::ConvertFromUtf32(0x1f642)
$providerPair = ('A' * 15999) + $pair
Test-Case 'provider-surrogate-boundary' (@{is_error=$true;result=$providerPair} | ConvertTo-Json -Compress) -Expected ('A' * 15999)
$stderrPair = $pair + ('A' * 15999)
Test-Case 'stderr-surrogate-boundary' $valid -Stderr $stderrPair -Expected ('A' * 15999)

Write-Output "PASSED=$script:passed FAILED=$script:failed EXPECTED_EXACT=31"
Write-Output "Retained synthetic fixtures: $testRoot"
if ($script:failed -ne 0 -or $script:passed -ne 31) { exit 1 }
exit 0
