#requires -Version 5.1
# Runs only after publication, on a fresh Windows runner with no Flutter setup.
# Downloads public release assets without GitHub credentials and tests the real BAT.
[CmdletBinding()]
param(
    [string]$Repository = $env:GITHUB_REPOSITORY,
    [string]$ReleaseTag = ('windows-build-' + $env:GITHUB_RUN_NUMBER),
    [string]$ExpectedCommit = $env:GITHUB_SHA
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Windows is required.' }
if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid repository.' }
if ($ReleaseTag -notmatch '^windows-build-[0-9]+$') { throw 'Invalid release tag.' }
if ($ExpectedCommit -notmatch '^[a-fA-F0-9]{40}$') { throw 'Invalid expected commit.' }
if (@(Get-Process -Name 'quanlykho_nxd' -ErrorAction SilentlyContinue).Count -gt 0) {
    throw 'This test needs a clean runner; an existing app will not be stopped.'
}

$watch = [Diagnostics.Stopwatch]::StartNew()
$testName = 'Kho Hoa ki' + [char]0x1EC3 + 'm th' + [char]0x1EED + ' ' + [Guid]::NewGuid().ToString('N')
$testRoot = Join-Path ([IO.Path]::GetTempPath()) $testName
$installRoot = Join-Path $testRoot 'Thu muc ung dung'
$appRoot = Join-Path $installRoot 'app'
$launcher = $null
$started = $false
$stdout = $null
$stderr = $null
[void][IO.Directory]::CreateDirectory($testRoot)

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $archive = Join-Path $testRoot 'KhoHoa-Launcher.zip'
    $publicUrl = "https://github.com/$Repository/releases/download/$ReleaseTag/KhoHoa-Launcher.zip"
    # No Authorization header, GH_TOKEN, API client, or Actions artifact endpoint.
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            $remaining = [Math]::Max(1, [Math]::Floor(180 - $watch.Elapsed.TotalSeconds))
            if ($remaining -le 1) { throw 'Public download deadline exceeded.' }
            Invoke-WebRequest -Uri $publicUrl -UseBasicParsing -OutFile $archive `
                -Headers @{ 'User-Agent' = 'KhoHoa-Public-Install-Test/1' } `
                -MaximumRedirection 5 -TimeoutSec ([Math]::Min(30, $remaining)) | Out-Null
            break
        } catch {
            if ($attempt -eq 3 -or $watch.Elapsed.TotalSeconds -ge 170) { throw }
            Start-Sleep -Seconds 2
        }
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $installRoot)
    $bat = Join-Path $installRoot 'CHAY_KHO_HOA.bat'
    if (-not (Test-Path -LiteralPath $bat -PathType Leaf)) { throw 'Public launcher ZIP lacks CHAY_KHO_HOA.bat.' }
    if (Test-Path -LiteralPath $appRoot) { throw 'The launcher ZIP unexpectedly contains a preinstalled app directory.' }

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $start.Arguments = '/d /s /c ""{0}""' -f $bat
    $start.WorkingDirectory = $installRoot
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    $start.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    $start.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
    $start.EnvironmentVariables['PATH'] = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
    foreach ($name in @('FLUTTER_ROOT', 'DART_SDK', 'PUB_CACHE', 'VCINSTALLDIR', 'VCToolsRedistDir',
        'GH_TOKEN', 'GITHUB_TOKEN', 'GH_ENTERPRISE_TOKEN', 'GITHUB_ENTERPRISE_TOKEN', 'ACTIONS_RUNTIME_TOKEN')) {
        $start.EnvironmentVariables.Remove($name)
    }
    $launcher = [Diagnostics.Process]::new()
    $launcher.StartInfo = $start
    $started = $launcher.Start()
    if (-not $started) { throw 'Could not start the public BAT launcher.' }
    $launcher.StandardInput.Close() # A failing BAT must not wait forever at PAUSE.
    $stdout = $launcher.StandardOutput.ReadToEndAsync()
    $stderr = $launcher.StandardError.ReadToEndAsync()

    $success = $false
    $pointer = Join-Path $appRoot 'current.json'
    while ($watch.Elapsed.TotalSeconds -lt 180) {
        $launcher.Refresh()
        if ($launcher.HasExited -and $launcher.ExitCode -ne 0) {
            throw "Public launcher failed with exit $($launcher.ExitCode)."
        }
        if (Test-Path -LiteralPath $pointer -PathType Leaf) {
            $manifest = [IO.File]::ReadAllText($pointer) | ConvertFrom-Json
            if ($manifest.commit -cne $ExpectedCommit.ToLowerInvariant()) {
                throw "Installed commit $($manifest.commit) differs from $ExpectedCommit."
            }
            if ($manifest.sha256 -notmatch '^[a-f0-9]{64}$' -or
                $manifest.downloadUrl -cne "https://github.com/$Repository/releases/download/$ReleaseTag/KhoHoa-Windows-x64.zip") {
                throw 'The installed pointer does not identify the just-published release.'
            }
            $versionName = $manifest.commit + '-' + $manifest.sha256.Substring(0, 12)
            $expectedExe = Join-Path (Join-Path (Join-Path $appRoot 'versions') $versionName) 'quanlykho_nxd.exe'
            foreach ($candidate in @(Get-Process -Name 'quanlykho_nxd' -ErrorAction SilentlyContinue)) {
                try {
                    $candidate.Refresh()
                    if ([string]::Equals($candidate.Path, $expectedExe, [StringComparison]::OrdinalIgnoreCase) -and
                        $candidate.MainWindowHandle -ne [IntPtr]::Zero -and $candidate.Responding -and
                        $launcher.HasExited -and $launcher.ExitCode -eq 0) {
                        $success = $true
                        break
                    }
                } catch { } # A process that exited between enumeration and inspection cannot pass.
            }
            if ($success) { break }
        }
        Start-Sleep -Milliseconds 300
    }
    if (-not $success) { throw 'Public first-install did not produce a responding app within 180 seconds.' }
    Write-Host "PASS: public BAT first-install, Windows PowerShell 5.1, Unicode/space path, clean PATH, commit $ExpectedCommit."
    if ($env:GITHUB_STEP_SUMMARY) {
        [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY,
            "Public Windows launcher first-install passed for $ExpectedCommit. No Flutter setup or download credentials used.`n",
            [Text.UTF8Encoding]::new($false))
    }
}
finally {
    # The CMD instance is ours. /T terminates only descendants of this still-live PID.
    if ($started -and -not $launcher.HasExited) {
        $kill = [Diagnostics.Process]::Start((Join-Path $env:SystemRoot 'System32\taskkill.exe'), "/PID $($launcher.Id) /T /F")
        [void]$kill.WaitForExit(5000)
        $kill.Dispose()
        [void]$launcher.WaitForExit(5000)
    }
    # The app can outlive CMD; only executables under this test's unique directory are ours.
    $ownedPrefix = [IO.Path]::GetFullPath($installRoot).TrimEnd('\') + '\'
    foreach ($process in @(Get-Process -Name 'quanlykho_nxd' -ErrorAction SilentlyContinue)) {
        try {
            if ($process.Path.StartsWith($ownedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
                $process.Kill()
                [void]$process.WaitForExit(5000)
            }
        } catch { Write-Warning "Could not clean up a test process: $($_.Exception.Message)" }
    }
    foreach ($task in @($stdout, $stderr)) {
        if ($null -ne $task -and $task.IsCompleted) {
            $text = $task.GetAwaiter().GetResult()
            if ($text) { Write-Host $text }
        }
    }
    if ($null -ne $launcher) { $launcher.Dispose() }
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction Continue
    }
    $watch.Stop()
}
