# Runs each AHK regression suite in a separate process. Windows PowerShell 5.1+.
[CmdletBinding()]
param(
    [string]$AhkPath = "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe",
    [ValidateRange(1,3600)][int]$TimeoutSeconds = 180,
    [string[]]$Suite
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath $AhkPath -PathType Leaf)) {
    throw "AutoHotkey v2 x64 not found: $AhkPath. Supply -AhkPath."
}
$AhkPath = (Resolve-Path -LiteralPath $AhkPath).Path
$suiteDir = Join-Path $PSScriptRoot 'suites'
$tests = @(Get-ChildItem -LiteralPath $suiteDir -Filter '*Tests.ahk' -File | Sort-Object Name)
if ($Suite) {
    foreach ($name in $Suite) {
        if (-not ($tests.Name -contains $name -or $tests.BaseName -contains $name)) {
            throw "Unknown suite: $name"
        }
    }
    $tests = @($tests | Where-Object { $Suite -contains $_.Name -or $Suite -contains $_.BaseName })
}
if ($tests.Count -eq 0) { throw 'No test suites found.' }
$logDir = Join-Path $root ('logs\tests-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $logDir | Out-Null
$rows = @()
Write-Host "Running $($tests.Count) suites. Close DesktopPortals and competing shortcuts first."
Write-Host "Logs: $logDir"
foreach ($test in $tests) {
    $stdout = Join-Path $logDir ($test.BaseName + '.stdout.log')
    $stderr = Join-Path $logDir ($test.BaseName + '.stderr.log')
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $status = 'FAIL'; $detail = ''; $code = $null; $process = $null
    $started = $false; $outTask = $null; $errTask = $null
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    try {
        [IO.File]::WriteAllText($stdout, '', $utf8)
        [IO.File]::WriteAllText($stderr, '', $utf8)
        $arguments = '/ErrorStdOut=UTF-8 "' + $test.FullName + '" --test-batch'
        # Start-Process -RedirectStandard* -PassThru can lose the process
        # handle on Windows PowerShell, leaving ExitCode null after exit.
        # Own the process and its handle from creation through result collection.
        $info = New-Object System.Diagnostics.ProcessStartInfo
        $info.FileName = $AhkPath
        $info.Arguments = $arguments
        $info.WorkingDirectory = $root
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = $utf8
        $info.StandardErrorEncoding = $utf8
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $info
        $started = $process.Start()
        if (-not $started) { throw 'Failed to start AutoHotkey.' }
        # Retain the native process handle, even for very short-lived suites.
        $null = $process.Handle
        # Drain both pipes concurrently to avoid blocking on large output.
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
        if ($timedOut) {
            # Kill only the child started by this runner, not other AHK scripts.
            if (-not $process.HasExited) { $process.Kill() }
            if (-not $process.WaitForExit(5000)) { throw 'Timed-out test could not be stopped.' }
        }
        # Bound pipe draining too, in case a descendant inherited a pipe handle.
        $tasks = [System.Threading.Tasks.Task[]]@($outTask, $errTask)
        if (-not [System.Threading.Tasks.Task]::WaitAll($tasks, 5000)) {
            throw 'Timed out collecting test output.'
        }
        [IO.File]::WriteAllText($stdout, $outTask.Result, $utf8)
        [IO.File]::WriteAllText($stderr, $errTask.Result, $utf8)
        if ($timedOut) {
            $detail = "Timeout after $TimeoutSeconds seconds (possible crash or unexpected dialog)."
        } else {
            $code = $process.ExitCode
            if ($null -eq $code) { throw 'Process exited but no exit code was available.' }
            $lines = @(Get-Content -LiteralPath $stdout -Encoding UTF8 | Where-Object { $_.Trim() -ne '' })
            $errors = @(Get-Content -LiteralPath $stderr -Encoding UTF8 | Where-Object { $_.Trim() -ne '' })
            # A normal exit alone is insufficient. Require exactly one success
            # record and no unexpected output, including load-time warnings.
            if ($lines.Count -eq 1 -and $errors.Count -eq 0 -and $lines[0] -match '^DP_TEST_RESULT: (PASS|SKIP) \| (.*)$') {
                $reported = $Matches[1]; $detail = $Matches[2]
                if ($reported -eq 'PASS' -and $code -eq 0) { $status = 'PASS' }
                elseif ($reported -eq 'SKIP' -and $code -eq 2) { $status = 'SKIP' }
                else { $detail = "Result/exit code mismatch: $reported / $code. $detail" }
            } else {
                $detail = "Exit code $code; missing result or unexpected output. See stdout/stderr logs."
            }
        }
    } catch {
        $detail = $_.Exception.Message
        if ($started -and $process) {
            try {
                if (-not $process.HasExited) { $process.Kill(); $null = $process.WaitForExit(5000) }
            } catch { }
        }
        # Preserve whichever output streams were collected even on failure.
        try {
            if ($outTask -and $outTask.Status -eq 'RanToCompletion') {
                [IO.File]::WriteAllText($stdout, $outTask.Result, $utf8)
            }
            if ($errTask -and $errTask.Status -eq 'RanToCompletion') {
                [IO.File]::WriteAllText($stderr, $errTask.Result, $utf8)
            }
        } catch { }
    } finally {
        $watch.Stop()
        if ($process) { $process.Dispose() }
    }
    $color = switch ($status) { 'PASS' {'Green'} 'SKIP' {'Yellow'} default {'Red'} }
    Write-Host ('[{0}] {1} ({2:N1}s)' -f $status, $test.Name, $watch.Elapsed.TotalSeconds) -ForegroundColor $color
    if ($status -ne 'PASS') { Write-Host "  $detail" }
    $rows += [pscustomobject]@{ Suite=$test.Name; Status=$status; ExitCode=$code; Seconds=[Math]::Round($watch.Elapsed.TotalSeconds,2); Detail=$detail; Stdout=$stdout; Stderr=$stderr }
}
$rows | Export-Csv -LiteralPath (Join-Path $logDir 'summary.csv') -NoTypeInformation -Encoding UTF8
$pass = @($rows | Where-Object Status -eq 'PASS').Count
$fail = @($rows | Where-Object Status -eq 'FAIL').Count
$skip = @($rows | Where-Object Status -eq 'SKIP').Count
Write-Host "`nPASS: $pass  FAIL: $fail  SKIP: $skip  TOTAL: $($rows.Count)"
Write-Host "Report: $(Join-Path $logDir 'summary.csv')"
if ($fail -gt 0) { exit 1 }
if ($skip -gt 0) { exit 2 }
exit 0
