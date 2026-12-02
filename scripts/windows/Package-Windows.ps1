#requires -Version 5.1
<#
Build on Windows CI after `flutter build windows --release`.
The runtime ZIP is application-local: users do not install Flutter, Visual Studio,
or a system-wide VC redistributable. Source: the installed Visual Studio Redist,
never System32 or a third-party DLL download.
https://docs.flutter.dev/platform-integration/windows/building
https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files
#>
[CmdletBinding()]
param(
    [string]$BuildDirectory = (Join-Path $PSScriptRoot '..\..\build\windows\x64\runner\Release'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\dist\windows'),
    [string]$Repository = $env:GITHUB_REPOSITORY,
    [string]$Commit = $env:GITHUB_SHA,
    [string]$ReleaseTag = ('windows-build-' + $env:GITHUB_RUN_NUMBER)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Assert-X64PortableExecutable {
    param([Parameter(Mandatory = $true)][string]$Path)
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        if ($reader.BaseStream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5A4D) {
            throw "Not a Windows PE binary: $Path"
        }
        $reader.BaseStream.Position = 0x3C
        $offset = $reader.ReadInt32()
        if ($offset -lt 64 -or $offset -gt ($reader.BaseStream.Length - 6)) {
            throw "Invalid PE header: $Path"
        }
        $reader.BaseStream.Position = $offset
        if ($reader.ReadUInt32() -ne 0x00004550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw "Expected an x64 PE binary: $Path"
        }
    }
    finally { $reader.Dispose() }
}

function Find-VisualCppRuntime {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) {
        throw 'Visual Studio vswhere.exe is missing on the build machine.'
    }
    $installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $installation) {
        throw 'No Visual Studio installation with C++ x64 build tools was found.'
    }
    $redist = Join-Path $installation 'VC\Redist\MSVC'
    $candidates = @(Get-ChildItem -LiteralPath $redist -Directory -Recurse |
        Where-Object {
            $_.Name -match '^Microsoft\.VC\d+\.CRT$' -and
            $_.Parent.Name -eq 'x64' -and
            $_.FullName -notmatch '[\\/](onecore|debug_nonredist)[\\/]'
        } | ForEach-Object {
            $dll = Join-Path $_.FullName 'msvcp140.dll'
            if (Test-Path -LiteralPath $dll -PathType Leaf) {
                $info = (Get-Item -LiteralPath $dll).VersionInfo
                [pscustomobject]@{
                    Path = $_.FullName
                    Version = [version]::new($info.FileMajorPart, $info.FileMinorPart, $info.FileBuildPart, $info.FilePrivatePart)
                }
            }
        } | Sort-Object -Property Version -Descending)
    if ($candidates.Count -eq 0) {
        throw "No redistributable x64 Microsoft.VC*.CRT folder was found in $redist"
    }
    return $candidates[0]
}

function Assert-RuntimeLayout {
    param([Parameter(Mandatory = $true)][string]$Directory)
    foreach ($relative in @(
        'quanlykho_nxd.exe', 'flutter_windows.dll',
        'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll',
        'data\icudtl.dat', 'data\app.so'
    )) {
        if (-not (Test-Path -LiteralPath (Join-Path $Directory $relative) -PathType Leaf)) {
            throw "Incomplete Windows runtime; missing $relative"
        }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Directory 'data\flutter_assets') -PathType Container)) {
        throw 'Incomplete Windows runtime; missing data/flutter_assets.'
    }
    foreach ($file in (Get-ChildItem -LiteralPath $Directory -File)) {
        if ($file.Extension -in @('.exe', '.dll')) {
            Assert-X64PortableExecutable -Path $file.FullName
        }
    }
}

function Test-PortableRuntime {
    param([Parameter(Mandatory = $true)][string]$Directory)
    $directoryPath = (Resolve-Path -LiteralPath $Directory).Path
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = Join-Path $directoryPath 'quanlykho_nxd.exe'
    $start.WorkingDirectory = $directoryPath
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    # No Flutter, Pub cache, Visual Studio, Git, or runner tool directories in PATH.
    $start.EnvironmentVariables['PATH'] = "$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($name in @('FLUTTER_ROOT', 'DART_SDK', 'PUB_CACHE', 'VCINSTALLDIR', 'VCToolsRedistDir')) {
        $start.EnvironmentVariables.Remove($name)
    }
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    $stdout = $null
    $stderr = $null
    $started = $false
    try {
        $started = $process.Start()
        if (-not $started) { throw 'The packaged Windows application did not start.' }
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $deadline = [DateTime]::UtcNow.AddSeconds(30)
        do {
            Start-Sleep -Milliseconds 200
            $process.Refresh()
            if ($process.HasExited) {
                throw "The packaged application exited during startup (exit $($process.ExitCode))."
            }
        } until ($process.MainWindowHandle -ne [IntPtr]::Zero -or [DateTime]::UtcNow -ge $deadline)
        if ($process.MainWindowHandle -eq [IntPtr]::Zero) {
            throw 'The packaged application did not create a window within 30 seconds.'
        }
        if (-not $process.Responding) { throw 'The packaged application window is not responding.' }

        $runtimeModules = @($process.Modules | Where-Object {
            $_.ModuleName -match '^(msvcp140.*|vcruntime140.*|concrt140)\.dll$'
        })
        foreach ($required in @('msvcp140.dll', 'vcruntime140.dll')) {
            if (-not ($runtimeModules | Where-Object { $_.ModuleName -ieq $required })) {
                throw "The smoke test could not confirm that $required was loaded."
            }
        }
        foreach ($module in $runtimeModules) {
            if (-not [string]::Equals(
                [IO.Path]::GetDirectoryName($module.FileName),
                $directoryPath,
                [StringComparison]::OrdinalIgnoreCase
            )) {
                throw "VC runtime was loaded outside the application folder: $($module.FileName)"
            }
        }
        Write-Host ('Portable smoke test passed; app-local CRT modules: ' + (($runtimeModules | ForEach-Object { $_.ModuleName }) -join ', '))
    }
    finally {
        if ($started -and -not $process.HasExited) {
            $process.Kill()
            [void]$process.WaitForExit(5000)
        }
        if ($null -ne $stdout -and $stdout.IsCompleted) {
            $text = $stdout.GetAwaiter().GetResult()
            if ($text) { Write-Host $text }
        }
        if ($null -ne $stderr -and $stderr.IsCompleted) {
            $text = $stderr.GetAwaiter().GetResult()
            if ($text) { Write-Host $text }
        }
        $process.Dispose()
    }
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'Package-Windows.ps1 must run on the Windows build machine.'
}
if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid GitHub repository.' }
if ($Commit -notmatch '^[a-fA-F0-9]{40}$') { throw 'A full 40-character commit SHA is required.' }
if ($ReleaseTag -notmatch '^windows-build-[0-9]+$') { throw 'Expected release tag windows-build-<run number>.' }
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$pubspec = Get-Content -LiteralPath (Join-Path $repoRoot 'pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:[-+][A-Za-z0-9.+_-]+)?)\s*$') {
    throw 'Cannot read the app version from pubspec.yaml.'
}
$appVersion = $Matches[1]
$buildPath = (Resolve-Path -LiteralPath $BuildDirectory).Path
$launcherFiles = @('CHAY_KHO_HOA.bat', 'CAP_NHAT_KHO_HOA.bat', 'scripts\windows\Start-KhoHoa.ps1')
foreach ($file in $launcherFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot $file) -PathType Leaf)) {
        throw "Launcher source is missing: $file"
    }
}
$runtime = Find-VisualCppRuntime
Write-Host "Bundling Microsoft CRT $($runtime.Version) from $($runtime.Path)"
[void](New-Item -ItemType Directory -Path $OutputDirectory -Force)
$outputPath = (Resolve-Path -LiteralPath $OutputDirectory).Path
$temporary = Join-Path $outputPath ('.packaging-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $temporary)
try {
    $stage = Join-Path $temporary 'runtime'
    [void](New-Item -ItemType Directory -Path $stage)
    Get-ChildItem -LiteralPath $buildPath -Force | Copy-Item -Destination $stage -Recurse -Force
    Get-ChildItem -LiteralPath $stage -File -Recurse |
        Where-Object { $_.Extension -in @('.pdb', '.ilk', '.lib', '.exp') } |
        Remove-Item -Force
    foreach ($dll in (Get-ChildItem -LiteralPath $runtime.Path -Filter '*.dll' -File)) {
        Assert-X64PortableExecutable -Path $dll.FullName
        Copy-Item -LiteralPath $dll.FullName -Destination $stage -Force
    }
    Assert-RuntimeLayout -Directory $stage
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $stage 'runtime-notice.txt'), @"
Kho Hoa Gia Dinh $appVersion / commit $Commit
Microsoft Visual C++ runtime $($runtime.Version), from the Visual Studio redistributable directory.
Microsoft runtime files retain their original copyright and license terms.
https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files
The bundled runtime is updated by installing a new Kho Hoa app release.
"@, $utf8)

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $assetName = 'KhoHoa-Windows-x64.zip'
    $archive = Join-Path $temporary $assetName
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $archive, [IO.Compression.CompressionLevel]::Optimal, $false)
    $unpacked = Join-Path $temporary 'unpacked'
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $unpacked)
    Assert-RuntimeLayout -Directory $unpacked
    Test-PortableRuntime -Directory $unpacked

    $launcherStage = Join-Path $temporary 'launcher'
    [void](New-Item -ItemType Directory -Path $launcherStage)
    foreach ($relative in $launcherFiles) {
        $destination = Join-Path $launcherStage $relative
        [void](New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force)
        Copy-Item -LiteralPath (Join-Path $repoRoot $relative) -Destination $destination
    }
    $launcherZip = Join-Path $temporary 'KhoHoa-Launcher.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($launcherStage, $launcherZip, [IO.Compression.CompressionLevel]::Optimal, $false)
    $manifest = [ordered]@{
        schemaVersion = 1
        version = $appVersion
        commit = $Commit.ToLowerInvariant()
        assetName = $assetName
        downloadUrl = "https://github.com/$Repository/releases/download/$ReleaseTag/$assetName"
        sha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $manifestPath = Join-Path $temporary 'windows-latest.json'
    [IO.File]::WriteAllText($manifestPath, (($manifest | ConvertTo-Json) + [Environment]::NewLine), $utf8)
    foreach ($name in @($assetName, 'KhoHoa-Launcher.zip', 'windows-latest.json')) {
        Move-Item -LiteralPath (Join-Path $temporary $name) -Destination (Join-Path $outputPath $name) -Force
    }
    Write-Host "Packaged $appVersion ($Commit); SHA256 $($manifest.sha256)"
}
finally {
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
}
