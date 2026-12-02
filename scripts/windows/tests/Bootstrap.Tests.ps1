#requires -Version 5.1
# Self-contained bootstrap integration tests. No Pester or network required.
# Windows PowerShell 5.1:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/windows/tests/Bootstrap.Tests.ps1
# PowerShell 7 (also useful on Linux):
#   pwsh -NoProfile -File scripts/windows/tests/Bootstrap.Tests.ps1
[CmdletBinding()]
param(
    [string]$BootstrapPath,
    [switch]$KeepArtifacts
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

if ([string]::IsNullOrWhiteSpace($BootstrapPath)) {
    $BootstrapPath = [System.IO.Path]::GetFullPath(
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'Start-KhoHoa.ps1')
    )
}
if (-not (Test-Path -LiteralPath $BootstrapPath -PathType Leaf)) {
    throw "Bootstrap script not found: $BootstrapPath"
}

# Import functions without running the launcher or requiring Windows/Flutter.
. $BootstrapPath
# Keep the real HTTP-response parsing path before installing the release mock.
$script:OriginalGetKhoHoaRelease = (Get-Command Get-KhoHoaRelease -CommandType Function).ScriptBlock

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$script:TestWorkspace = Join-Path ([System.IO.Path]::GetTempPath()) (
    'Kho Hoa tests ' + [char]0x0111 + [char]0x1ED3 + ' ' + [guid]::NewGuid().ToString('N')
)
[System.IO.Directory]::CreateDirectory($script:TestWorkspace) | Out-Null
$script:PassedCount = 0
$script:Failures = New-Object 'System.Collections.Generic.List[string]'
$script:CaseRoot = ''
$script:FixtureManifest = $null
$script:FixtureArchive = ''
$script:ReleaseCallCount = 0
$script:DownloadCallCount = 0
$script:NetworkForbidden = $false
$script:DownloadMode = 'ok'
$script:ReleaseError = ''
$script:WebFixtureContent = $null
$script:WebRequestCount = 0
$script:OldAppData = $env:APPDATA
$script:OldLocalAppData = $env:LOCALAPPDATA

function Assert-NxdTrue {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "Assertion failed: $Message" }
}

function Assert-NxdEqual {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -cne $Actual) {
        throw "Assertion failed: $Message`nExpected: $Expected`nActual: $Actual"
    }
}

function Assert-NxdThrows {
    param([scriptblock]$Action, [string]$Message)
    $threw = $false
    try { & $Action | Out-Null } catch { $threw = $true }
    if (-not $threw) { throw "Expected rejection: $Message" }
}

function Write-NxdText {
    param([string]$Path, [string]$Content)
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-NxdSha256 {
    param([string]$Path)
    $stream = [System.IO.File]::OpenRead($Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
        $stream.Dispose()
    }
}

function New-NxdZip {
    param([string]$Path, [System.Collections.IDictionary]$Files)
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    $file = [System.IO.File]::Open($Path, [System.IO.FileMode]::Create, [System.IO.FileAccess]::ReadWrite)
    $zip = New-Object System.IO.Compression.ZipArchive($file, [System.IO.Compression.ZipArchiveMode]::Create, $false)
    try {
        foreach ($name in $Files.Keys) {
            $entry = $zip.CreateEntry([string]$name)
            $entryStream = $entry.Open()
            $writer = New-Object System.IO.StreamWriter($entryStream, (New-Object System.Text.UTF8Encoding($false)))
            try { $writer.Write([string]$Files[$name]) } finally { $writer.Dispose() }
        }
    } finally {
        $zip.Dispose()
        $file.Dispose()
    }
}

function New-NxdFixture {
    param(
        [string]$Version = '0.1.0+1',
        [string]$Commit = ('a' * 40),
        [string]$BuildLabel = 'build-1',
        [string]$OmitPath = '',
        [string]$UnsafeEntry = ''
    )
    $files = [ordered]@{
        'quanlykho_nxd.exe' = "test executable $Version $BuildLabel"
        'flutter_windows.dll' = "test Flutter runtime $Version"
        'msvcp140.dll' = 'test MSVC runtime'
        'vcruntime140.dll' = 'test VC runtime'
        'vcruntime140_1.dll' = 'test VC runtime 1'
        'data/icudtl.dat' = 'test ICU data'
        'data/flutter_assets/AssetManifest.bin' = 'test Flutter assets'
        'data/flutter_assets/assets/fonts/NotoSans-Regular.ttf' = 'test offline font'
        'data/app.so' = "test app AOT $Version $BuildLabel"
    }
    if (-not [string]::IsNullOrWhiteSpace($OmitPath)) { $files.Remove($OmitPath) }
    if (-not [string]::IsNullOrWhiteSpace($UnsafeEntry)) { $files[$UnsafeEntry] = 'must never be extracted' }
    $archive = Join-Path $script:CaseRoot ('fixtures/' + $Commit + '.zip')
    New-NxdZip -Path $archive -Files $files
    $script:FixtureArchive = $archive
    $script:FixtureManifest = [pscustomobject]@{
        schemaVersion = 1
        version = $Version
        commit = $Commit
        assetName = 'KhoHoa-Windows-x64.zip'
        downloadUrl = 'https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-1/KhoHoa-Windows-x64.zip'
        sha256 = Get-NxdSha256 -Path $archive
    }
    $script:DownloadMode = 'ok'
    $script:ReleaseError = ''
}

function Invoke-NxdRealReleaseParser {
    param([object]$Content)
    $script:WebFixtureContent = $Content
    $script:WebRequestCount = 0
    # This function shadows only the HTTP call while executing the original
    # Get-KhoHoaRelease body. A byte[] stays a property value, exactly as an
    # Invoke-WebRequest attachment response, without accidental enumeration.
    function Invoke-WebRequest {
        param(
            [string]$Uri,
            [switch]$UseBasicParsing,
            [hashtable]$Headers,
            [int]$TimeoutSec,
            [int]$MaximumRedirection
        )
        $script:WebRequestCount++
        Assert-NxdEqual $script:KhoHoaManifestUrl $Uri 'Real release parser must request the configured manifest URL.'
        return [pscustomobject]@{ Content = $script:WebFixtureContent }
    }
    $parsed = & $script:OriginalGetKhoHoaRelease
    Assert-NxdEqual 1 $script:WebRequestCount 'Real release parser must consume exactly one mocked HTTP response.'
    # Validate the real schema too: the former byte pipeline bug returned an
    # array of JSON numbers, not the manifest object required by the installer.
    return (ConvertTo-KhoHoaManifest -Value $parsed)
}

# These two mocks are deliberately installed AFTER dot-sourcing the real helper.
# Release validation, hashing, extraction, locking and atomic switching still run.
function Get-KhoHoaRelease {
    $script:ReleaseCallCount++
    if ($script:NetworkForbidden) { throw 'Unexpected release request while offline.' }
    if ($script:ReleaseError) { throw $script:ReleaseError }
    return ($script:FixtureManifest | ConvertTo-Json -Depth 8 | ConvertFrom-Json)
}

function Save-KhoHoaDownload {
    param([string]$Uri, [string]$Destination)
    $script:DownloadCallCount++
    if ($script:NetworkForbidden) { throw 'Unexpected download while offline.' }
    Assert-NxdEqual $script:FixtureManifest.downloadUrl $Uri 'Only the selected release archive may be downloaded.'
    if ($script:DownloadMode -eq 'fail') { throw 'Simulated connection failure.' }
    if ($script:DownloadMode -eq 'partial') {
        Write-NxdText -Path $Destination -Content 'incomplete download'
        throw 'Simulated disconnection halfway through download.'
    }
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Destination)) | Out-Null
    Copy-Item -LiteralPath $script:FixtureArchive -Destination $Destination -Force
}

function New-NxdAppRoot {
    $root = Join-Path $script:CaseRoot ('Ung dung ' + [char]0x0111 + [char]0x1ED3 + ' gia dinh')
    [System.IO.Directory]::CreateDirectory($root) | Out-Null
    return $root
}

function Assert-NxdNoCurrent {
    param([string]$AppRoot)
    Assert-NxdTrue (-not (Test-Path -LiteralPath (Join-Path $AppRoot 'current.json'))) 'A failed first install must not publish current.json.'
}

function Read-NxdCurrent {
    param([string]$AppRoot)
    return [System.IO.File]::ReadAllText((Join-Path $AppRoot 'current.json'))
}

function Assert-NxdOldInstall {
    param([string]$AppRoot, [string]$OriginalPointer, [string]$OriginalExe, [string]$OriginalExeHash)
    Assert-NxdEqual $OriginalPointer (Read-NxdCurrent $AppRoot) 'Failed update must leave current.json byte-for-byte unchanged.'
    Assert-NxdTrue (Test-Path -LiteralPath $OriginalExe -PathType Leaf) 'Previous executable must remain present.'
    Assert-NxdEqual $OriginalExeHash (Get-NxdSha256 $OriginalExe) 'Previous executable must not be overwritten.'
    $script:NetworkForbidden = $true
    $again = Invoke-KhoHoaBootstrap -AppRoot $AppRoot -NoLaunch
    Assert-NxdEqual $OriginalExe $again 'The old complete release must still launch offline after an update failure.'
    $script:NetworkForbidden = $false
}

function Invoke-NxdCase {
    param([string]$Name, [scriptblock]$Test)
    $script:CaseRoot = Join-Path $script:TestWorkspace ([guid]::NewGuid().ToString('N'))
    [System.IO.Directory]::CreateDirectory($script:CaseRoot) | Out-Null
    $script:ReleaseCallCount = 0
    $script:DownloadCallCount = 0
    $script:NetworkForbidden = $false
    $script:DownloadMode = 'ok'
    $script:ReleaseError = ''
    try {
        & $Test
        $script:PassedCount++
        Write-Host "PASS $Name" -ForegroundColor Green
    } catch {
        $failure = "$Name : $($_.Exception.Message)"
        $script:Failures.Add($failure)
        Write-Host "FAIL $failure" -ForegroundColor Red
        Write-Host $_.ScriptStackTrace
    }
}

try {
    Invoke-NxdCase 'Actual release parser accepts Invoke-WebRequest string content' {
        New-NxdFixture
        $json = $script:FixtureManifest | ConvertTo-Json -Depth 8
        $manifest = Invoke-NxdRealReleaseParser -Content $json
        Assert-NxdEqual 1 $manifest.schemaVersion 'String JSON must preserve schemaVersion.'
        Assert-NxdEqual $script:FixtureManifest.commit $manifest.commit 'String JSON must preserve the release commit.'
        Assert-NxdEqual $script:FixtureManifest.sha256 $manifest.sha256 'String JSON must preserve the archive checksum.'
    }

    Invoke-NxdCase 'Actual release parser decodes GitHub attachment byte array as one UTF8 JSON document' {
        New-NxdFixture
        $json = $script:FixtureManifest | ConvertTo-Json -Depth 8
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
        Assert-NxdTrue ($bytes -is [byte[]]) 'Fixture must exercise an actual byte array response.'
        $manifest = Invoke-NxdRealReleaseParser -Content $bytes
        Assert-NxdEqual 1 $manifest.schemaVersion 'Attachment bytes must decode to the manifest, not enumerated JSON numbers.'
        Assert-NxdEqual $script:FixtureManifest.downloadUrl $manifest.downloadUrl 'Decoded attachment must pass trusted download URL validation.'
        Assert-NxdEqual $script:FixtureManifest.sha256 $manifest.sha256 'Attachment decoding must preserve the exact SHA256.'
    }

    Invoke-NxdCase 'Actual release parser accepts UTF8 BOM in byte and string content' {
        New-NxdFixture
        $json = $script:FixtureManifest | ConvertTo-Json -Depth 8
        $bomText = [string][char]0xFEFF + $json
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($bomText)
        $fromBytes = Invoke-NxdRealReleaseParser -Content $bytes
        $fromText = Invoke-NxdRealReleaseParser -Content $bomText
        Assert-NxdEqual 1 $fromBytes.schemaVersion 'UTF8 BOM bytes must be stripped before JSON parsing.'
        Assert-NxdEqual $script:FixtureManifest.sha256 $fromBytes.sha256 'BOM removal must preserve the checksum.'
        Assert-NxdEqual $fromBytes.commit $fromText.commit 'String and byte response parsing must agree.'
    }

    Invoke-NxdCase 'Actual release parser rejects malformed response text and bytes' {
        $invalid = '{"schemaVersion":'
        Assert-NxdThrows { Invoke-NxdRealReleaseParser -Content $invalid } 'Malformed string JSON cannot produce a manifest.'
        Assert-NxdEqual 1 $script:WebRequestCount 'Malformed response test must still execute the real release fetch function.'
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($invalid)
        Assert-NxdThrows { Invoke-NxdRealReleaseParser -Content $bytes } 'Malformed UTF8 attachment cannot produce a manifest.'
        Assert-NxdEqual 1 $script:WebRequestCount 'Malformed byte response must exercise the real HTTP decoding path.'
    }

    Invoke-NxdCase 'First install includes EXE, runtime DLLs and nested data under app root with spaces and Unicode' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $exe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $versionRoot = Join-Path $root ('versions/' + $script:FixtureManifest.commit + '-' + $script:FixtureManifest.sha256.Substring(0, 12))
        Assert-NxdEqual (Join-Path $versionRoot 'quanlykho_nxd.exe') $exe 'Launch path must use the version installed inside this app folder.'
        foreach ($relative in @('quanlykho_nxd.exe', 'flutter_windows.dll', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'data/icudtl.dat', 'data/app.so', 'data/flutter_assets/AssetManifest.bin', 'data/flutter_assets/assets/fonts/NotoSans-Regular.ttf')) {
            Assert-NxdTrue (Test-Path -LiteralPath (Join-Path $versionRoot $relative) -PathType Leaf) "Complete runtime file is missing: $relative"
        }
        $current = Read-NxdCurrent $root | ConvertFrom-Json
        Assert-NxdEqual $script:FixtureManifest.commit $current.commit 'Current pointer must identify the verified release.'
        Assert-NxdEqual 1 $script:ReleaseCallCount 'First install requests release metadata once.'
        Assert-NxdEqual 1 $script:DownloadCallCount 'First install downloads the runtime archive once.'
    }

    Invoke-NxdCase 'Second launch works offline without checking or downloading anything' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $first = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $script:ReleaseCallCount = 0
        $script:DownloadCallCount = 0
        $script:NetworkForbidden = $true
        $second = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        Assert-NxdEqual $first $second 'Offline launch must use the existing verified app.'
        Assert-NxdEqual 0 $script:ReleaseCallCount 'Offline launch must not request metadata.'
        Assert-NxdEqual 0 $script:DownloadCallCount 'Offline launch must not download a file.'
    }

    Invoke-NxdCase 'Missing local runtime DLL is repaired from the same release instead of launching an incomplete app' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $first = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $dll = Join-Path (Split-Path -Parent $first) 'flutter_windows.dll'
        Remove-Item -LiteralPath $dll -Force
        $script:ReleaseCallCount = 0
        $script:DownloadCallCount = 0
        $repaired = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        Assert-NxdEqual $first $repaired 'Repair must restore the same complete release path.'
        Assert-NxdTrue (Test-Path -LiteralPath $dll -PathType Leaf) 'The missing Flutter DLL must be restored.'
        Assert-NxdEqual 1 $script:ReleaseCallCount 'An incomplete installed runtime requires a release lookup.'
        Assert-NxdEqual 1 $script:DownloadCallCount 'An incomplete installed runtime requires a fresh verified download.'
        $script:NetworkForbidden = $true
        Assert-NxdEqual $repaired (Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch) 'Repaired app must then launch offline.'
    }

    Invoke-NxdCase 'Bad SHA256 fails first install without publishing a version or current pointer' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $script:FixtureManifest.sha256 = ('0' * 64)
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'Checksum mismatch must reject the archive.'
        Assert-NxdNoCurrent $root
        $failedVersion = Join-Path $root ('versions/' + $script:FixtureManifest.commit + '-' + $script:FixtureManifest.sha256.Substring(0, 12))
        Assert-NxdTrue (-not (Test-Path -LiteralPath $failedVersion)) 'Checksum failure must not publish an install directory.'
    }

    Invoke-NxdCase 'ZIP parent traversal is rejected before any escaped file is written' {
        $root = New-NxdAppRoot
        New-NxdFixture -UnsafeEntry '../escaped-runtime.txt'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'ZIP entries cannot escape their release directory.'
        Assert-NxdNoCurrent $root
        $escaped = @(Get-ChildItem -LiteralPath $script:CaseRoot -Recurse -File -Filter 'escaped-runtime.txt')
        Assert-NxdEqual 0 $escaped.Count 'Traversal payload must never be extracted, including into temporary staging parents.'
    }

    Invoke-NxdCase 'ZIP Windows-style backslash traversal is rejected' {
        $root = New-NxdAppRoot
        New-NxdFixture -UnsafeEntry '..\escaped-runtime.txt'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'Windows-style ZIP traversal must be normalized and rejected.'
        Assert-NxdNoCurrent $root
        $escaped = @(Get-ChildItem -LiteralPath $script:CaseRoot -Recurse -File -Filter 'escaped-runtime.txt')
        Assert-NxdEqual 0 $escaped.Count 'Backslash traversal payload must never be extracted.'
    }

    Invoke-NxdCase 'Archive with valid hash but missing a required DLL cannot become current' {
        $root = New-NxdAppRoot
        New-NxdFixture -OmitPath 'flutter_windows.dll'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'A partial runtime bundle must not install.'
        Assert-NxdNoCurrent $root
    }

    Invoke-NxdCase 'Archive without compiled app AOT data cannot become current' {
        $root = New-NxdAppRoot
        New-NxdFixture -OmitPath 'data/app.so'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'A runtime without data/app.so cannot run the release app.'
        Assert-NxdNoCurrent $root
    }

    Invoke-NxdCase 'Interrupted first download cannot leave a current pointer or usable partial install' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $script:DownloadMode = 'partial'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'Partial network download must fail.'
        Assert-NxdNoCurrent $root
        $script:DownloadMode = 'ok'
        $exe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        Assert-NxdTrue (Test-Path -LiteralPath $exe -PathType Leaf) 'A subsequent clean retry must install successfully.'
    }

    Invoke-NxdCase 'Failed update keeps old pointer and runtime intact and remains launchable offline' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $oldExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $oldPointer = Read-NxdCurrent $root
        $oldHash = Get-NxdSha256 $oldExe
        New-NxdFixture -Version '0.2.0+2' -Commit ('b' * 40)
        $script:DownloadMode = 'partial'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch -Update } 'An interrupted update must report failure.'
        Assert-NxdOldInstall $root $oldPointer $oldExe $oldHash
    }

    Invoke-NxdCase 'Bad-hash update preserves the old release and current pointer' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $oldExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $oldPointer = Read-NxdCurrent $root
        $oldHash = Get-NxdSha256 $oldExe
        New-NxdFixture -Version '0.2.0+2' -Commit ('b' * 40)
        $script:FixtureManifest.sha256 = ('0' * 64)
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch -Update } 'An invalid update must not replace the installed version.'
        Assert-NxdOldInstall $root $oldPointer $oldExe $oldHash
    }

    Invoke-NxdCase 'Incomplete update bundle preserves the complete installed release' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $oldExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $oldPointer = Read-NxdCurrent $root
        $oldHash = Get-NxdSha256 $oldExe
        New-NxdFixture -Version '0.2.0+2' -Commit ('b' * 40) -OmitPath 'vcruntime140.dll'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch -Update } 'Incomplete update cannot be published.'
        Assert-NxdOldInstall $root $oldPointer $oldExe $oldHash
    }

    Invoke-NxdCase 'Successful update switches only after the full new release exists and keeps stock data' {
        $root = New-NxdAppRoot
        # Real user data lives outside version folders. Both external AppData and
        # a sibling backup are sentinels; a launcher must not relocate/delete them.
        $env:APPDATA = Join-Path $script:CaseRoot 'User AppData Roaming'
        $env:LOCALAPPDATA = Join-Path $script:CaseRoot 'User AppData Local'
        $stock = Join-Path $env:APPDATA 'cuongihere/quanlykho_nxd/inventory.sqlite'
        $backup = Join-Path $root 'ban-sao-luu-kho/backup.json'
        Write-NxdText $stock 'family-stock-data-preserve-exactly'
        Write-NxdText $backup 'family-backup-preserve-exactly'
        $stockHash = Get-NxdSha256 $stock
        $backupHash = Get-NxdSha256 $backup
        New-NxdFixture
        $oldExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        New-NxdFixture -Version '0.2.0+2' -Commit ('b' * 40)
        $newExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch -Update
        Assert-NxdTrue ($oldExe -ne $newExe) 'Update must select a new version directory.'
        Assert-NxdTrue (Test-Path -LiteralPath $oldExe -PathType Leaf) 'Previously installed runtime remains recoverable.'
        $current = Read-NxdCurrent $root | ConvertFrom-Json
        Assert-NxdEqual ('b' * 40) $current.commit 'Current pointer must switch to the complete new release.'
        Assert-NxdTrue (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $newExe) 'data/flutter_assets/AssetManifest.bin') -PathType Leaf) 'New release data must exist when the pointer becomes current.'
        Assert-NxdEqual $stockHash (Get-NxdSha256 $stock) 'External inventory data must remain byte-for-byte unchanged.'
        Assert-NxdEqual $backupHash (Get-NxdSha256 $backup) 'User backup beside runtime must remain byte-for-byte unchanged.'
    }

    Invoke-NxdCase 'Rebuilt archive for the same commit uses a separate version directory and keeps the active release intact' {
        $root = New-NxdAppRoot
        New-NxdFixture -Commit ('a' * 40) -BuildLabel 'build-1'
        $oldArchiveHash = $script:FixtureManifest.sha256
        $oldExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        $oldExeHash = Get-NxdSha256 $oldExe
        New-NxdFixture -Commit ('a' * 40) -BuildLabel 'build-2'
        Assert-NxdTrue ($oldArchiveHash -ne $script:FixtureManifest.sha256) 'Fixture must simulate the same commit rebuilt into different runtime bytes.'
        $newExe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch -Update
        Assert-NxdTrue ($oldExe -ne $newExe) 'A different ZIP hash must use a separate install directory, even for the same commit.'
        Assert-NxdEqual $oldExeHash (Get-NxdSha256 $oldExe) 'The former active runtime must remain unmodified.'
        $current = Read-NxdCurrent $root | ConvertFrom-Json
        Assert-NxdEqual ('a' * 40) $current.commit 'App code commit must remain the same for this rebuild.'
        Assert-NxdEqual $script:FixtureManifest.sha256 $current.sha256 'Current pointer must select the newly verified archive hash.'
        $script:NetworkForbidden = $true
        Assert-NxdEqual $newExe (Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch) 'The rebuilt release must subsequently launch offline.'
    }

    Invoke-NxdCase 'Exclusive installer lock blocks another install before a download or pointer write' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $lock = Open-KhoHoaLock -AppRoot $root
        try {
            Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'Two installers must not modify the app folder simultaneously.'
            Assert-NxdNoCurrent $root
            Assert-NxdEqual 0 $script:DownloadCallCount 'Competing installer must not start a download.'
        } finally { $lock.Dispose() }
        $exe = Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch
        Assert-NxdTrue (Test-Path -LiteralPath $exe -PathType Leaf) 'Install should work after the lock is released.'
    }

    Invoke-NxdCase 'Invalid release destination is rejected before archive download' {
        $root = New-NxdAppRoot
        New-NxdFixture
        $script:FixtureManifest.downloadUrl = 'https://example.invalid/untrusted-runtime.zip'
        Assert-NxdThrows { Invoke-KhoHoaBootstrap -AppRoot $root -NoLaunch } 'An unrelated release download host is not trusted.'
        Assert-NxdNoCurrent $root
        Assert-NxdEqual 0 $script:DownloadCallCount 'Manifest must be validated before download.'
    }
} finally {
    $env:APPDATA = $script:OldAppData
    $env:LOCALAPPDATA = $script:OldLocalAppData
    if ($KeepArtifacts) {
        Write-Host "Test artifacts: $script:TestWorkspace"
    } elseif (Test-Path -LiteralPath $script:TestWorkspace) {
        Remove-Item -LiteralPath $script:TestWorkspace -Recurse -Force
    }
}

Write-Host "`nBootstrap tests: $script:PassedCount passed; $($script:Failures.Count) failed."
if ($script:Failures.Count -gt 0) {
    throw ($script:Failures -join "`n")
}
