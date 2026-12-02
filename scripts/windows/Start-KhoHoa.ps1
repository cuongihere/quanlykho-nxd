#requires -Version 5.1
[CmdletBinding()]
param([string]$AppRoot, [switch]$Update, [switch]$NoLaunch)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:KhoHoaManifestUrl = 'https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/windows-latest.json'
$script:KhoHoaExeName = 'quanlykho_nxd.exe'

function ConvertTo-KhoHoaManifest {
    param([Parameter(Mandatory = $true)]$Value)
    foreach ($name in @('schemaVersion', 'version', 'commit', 'assetName', 'downloadUrl', 'sha256')) {
        if ($Value.PSObject.Properties.Name -notcontains $name) {
            throw "Thông tin bản cài thiếu trường $name. Chưa thay đổi ứng dụng."
        }
    }
    if ($Value.schemaVersion -ne 1 -or
        [string]$Value.version -notmatch '^[0-9A-Za-z][0-9A-Za-z.+_-]{0,79}$' -or
        [string]$Value.commit -notmatch '^[0-9a-fA-F]{40}$' -or
        [string]$Value.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or
        [string]$Value.assetName -cne 'KhoHoa-Windows-x64.zip') {
        throw 'Thông tin bản Windows không hợp lệ. Chưa thay đổi ứng dụng.'
    }
    $uri = $null
    if (-not [Uri]::TryCreate([string]$Value.downloadUrl, [UriKind]::Absolute, [ref]$uri)) {
        throw 'Đường dẫn tải không hợp lệ.'
    }
    if ($uri.Scheme -cne 'https' -or $uri.DnsSafeHost -ine 'github.com' -or
        -not $uri.IsDefaultPort -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or
        $uri.AbsolutePath -cnotmatch '^/cuongihere/quanlykho-nxd/releases/download/windows-build-[0-9]+/KhoHoa-Windows-x64\.zip$') {
        throw 'Chỉ nhận bản Windows từ Releases của cuongihere/quanlykho-nxd.'
    }
    [pscustomobject]@{
        schemaVersion = 1
        version = [string]$Value.version
        commit = ([string]$Value.commit).ToLowerInvariant()
        assetName = 'KhoHoa-Windows-x64.zip'
        downloadUrl = $uri.AbsoluteUri
        sha256 = ([string]$Value.sha256).ToLowerInvariant()
    }
}

function ConvertFrom-KhoHoaJsonContent {
    param([Parameter(Mandatory = $true)]$Content)
    # Windows PowerShell may expose a downloaded attachment as byte[], even for JSON.
    # Never pipe that array: ConvertFrom-Json would receive each byte separately.
    if ($Content -is [byte[]]) { $json = [Text.Encoding]::UTF8.GetString($Content) }
    elseif ($Content -is [string]) { $json = $Content }
    else { throw 'Không đọc được định dạng thông tin bản cài.' }
    $json = $json.TrimStart([char]0xFEFF)
    return (ConvertFrom-Json -InputObject $json -ErrorAction Stop)
}

function Get-KhoHoaRelease {
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $response = Invoke-WebRequest -Uri $script:KhoHoaManifestUrl -UseBasicParsing `
        -Headers @{ 'User-Agent' = 'KhoHoa-NXD-Launcher/1' } -TimeoutSec 45 -MaximumRedirection 5
    ConvertFrom-KhoHoaJsonContent -Content $response.Content
}

function Save-KhoHoaDownload {
    param([Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][string]$Destination)
    $ProgressPreference = 'SilentlyContinue'
    $part = "$Destination.part"
    try {
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            try {
                Invoke-WebRequest -Uri $Uri -OutFile $part -UseBasicParsing `
                    -Headers @{ 'User-Agent' = 'KhoHoa-NXD-Launcher/1' } `
                    -TimeoutSec 180 -MaximumRedirection 5 | Out-Null
                Move-Item -LiteralPath $part -Destination $Destination -Force
                return
            } catch {
                if ($attempt -eq 3) { throw }
                Write-Host "Tải bị gián đoạn, đang thử lại ($attempt/3)..." -ForegroundColor Yellow
                Start-Sleep -Seconds (2 * $attempt)
            }
        }
    } finally {
        if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force }
    }
}

function Test-KhoHoaRuntime {
    param([Parameter(Mandatory = $true)][string]$Directory)
    foreach ($file in @($script:KhoHoaExeName, 'flutter_windows.dll', 'msvcp140.dll',
            'vcruntime140.dll', 'vcruntime140_1.dll', 'data/icudtl.dat', 'data/app.so')) {
        $path = Join-Path $Directory $file
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
        if ((Get-Item -LiteralPath $path).Length -eq 0) { return $false }
    }
    return (Test-Path -LiteralPath (Join-Path $Directory 'data/flutter_assets') -PathType Container)
}

function Get-KhoHoaInstalled {
    param([Parameter(Mandatory = $true)][string]$AppRoot)
    $pointer = Join-Path $AppRoot 'current.json'
    if (-not (Test-Path -LiteralPath $pointer -PathType Leaf)) { return $null }
    try {
        $manifest = ConvertTo-KhoHoaManifest ([IO.File]::ReadAllText($pointer) | ConvertFrom-Json)
        $directory = Join-Path (Join-Path $AppRoot 'versions') (Get-KhoHoaVersionKey $manifest)
        $receipt = Join-Path $directory 'installed-release.json'
        if (-not (Test-KhoHoaRuntime $directory) -or -not (Test-Path -LiteralPath $receipt)) { return $null }
        $record = ConvertTo-KhoHoaManifest ([IO.File]::ReadAllText($receipt) | ConvertFrom-Json)
        if ($record.commit -ne $manifest.commit -or $record.sha256 -ne $manifest.sha256) { return $null }
        [pscustomobject]@{ Manifest = $manifest; Directory = $directory; Exe = (Join-Path $directory $script:KhoHoaExeName) }
    } catch {
        # A broken pointer never authorizes a partial executable.
        return $null
    }
}

function Open-KhoHoaLock {
    param([Parameter(Mandatory = $true)][string]$AppRoot)
    [IO.Directory]::CreateDirectory($AppRoot) | Out-Null
    try {
        return [IO.File]::Open((Join-Path $AppRoot 'launcher.lock'), [IO.FileMode]::OpenOrCreate,
            [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    } catch {
        throw 'Một bộ khởi chạy khác đang tải hoặc mở app. Hãy đợi cửa sổ đó hoàn tất.'
    }
}

function Get-KhoHoaVersionKey {
    param($Manifest)
    # Rebuilding the same commit can update bundled runtime DLLs. Never replace a live version folder.
    return ($Manifest.commit + '-' + $Manifest.sha256.Substring(0, 12))
}

function Expand-KhoHoaArchive {
    param([Parameter(Mandatory = $true)][string]$Archive,
        [Parameter(Mandatory = $true)][string]$Destination)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $root = [IO.Path]::GetFullPath($Destination).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    [IO.Directory]::CreateDirectory($Destination) | Out-Null
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $entries = @()
        [long]$total = 0
        if ($zip.Entries.Count -gt 20000) { throw 'Gói cài có quá nhiều tập tin.' }
        foreach ($entry in $zip.Entries) {
            $name = $entry.FullName.Replace('\', '/')
            $parts = $name.Split('/')
            $kind = (([long]$entry.ExternalAttributes -shr 16) -band 0xF000)
            if ([string]::IsNullOrWhiteSpace($name) -or $name.StartsWith('/') -or
                $name.Contains(':') -or $name.Contains([string][char]0) -or
                $parts -contains '..' -or $parts -contains '.' -or $kind -eq 0xA000) {
                throw "Đường dẫn không an toàn trong gói cài: $name"
            }
            foreach ($part in $parts) {
                if ($part -match '[<>"|?*]' -or $part -match '[ .]$' -or
                    $part -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') {
                    throw "Tên tập tin không hợp lệ trong gói cài: $name"
                }
            }
            $local = $name.Replace('/', [IO.Path]::DirectorySeparatorChar)
            $target = [IO.Path]::GetFullPath((Join-Path $Destination $local))
            if (-not $target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or
                -not $seen.Add($target.TrimEnd([IO.Path]::DirectorySeparatorChar))) {
                throw "Gói cài có đường dẫn vượt thư mục hoặc trùng lặp: $name"
            }
            $total += $entry.Length
            if ($total -gt 2147483648) { throw 'Gói cài giải nén vượt giới hạn 2 GB.' }
            $entries += [pscustomobject]@{ Entry = $entry; Target = $target; IsDirectory = $name.EndsWith('/') }
        }
        # Validate every entry before writing any of them.
        foreach ($item in $entries) {
            if ($item.IsDirectory) {
                [IO.Directory]::CreateDirectory($item.Target) | Out-Null
            } else {
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($item.Target)) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($item.Entry, $item.Target, $false)
            }
        }
    } finally { $zip.Dispose() }
}

function Set-KhoHoaCurrent {
    param([string]$AppRoot, $Manifest)
    $pointer = Join-Path $AppRoot 'current.json'
    $temporary = Join-Path $AppRoot ('current-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($temporary, ($Manifest | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $pointer) { [IO.File]::Replace($temporary, $pointer, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $pointer) }
    } finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force }
    }
}

function Install-KhoHoaRelease {
    param([string]$AppRoot, $Manifest)
    $versions = Join-Path $AppRoot 'versions'
    $downloads = Join-Path $AppRoot 'downloads'
    [IO.Directory]::CreateDirectory($versions) | Out-Null
    [IO.Directory]::CreateDirectory($downloads) | Out-Null
    $directory = Join-Path $versions (Get-KhoHoaVersionKey $Manifest)
    $nonce = [Guid]::NewGuid().ToString('N')
    $staging = Join-Path $versions ('.staging-' + $nonce)
    $archive = Join-Path $downloads ($nonce + '.zip')
    $quarantine = $null
    try {
        Write-Host 'Đang tải ứng dụng Windows và các thư viện cần thiết...' -ForegroundColor Cyan
        Save-KhoHoaDownload -Uri $Manifest.downloadUrl -Destination $archive
        $actual = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -cne $Manifest.sha256) { throw 'Checksum SHA-256 không khớp. Bản tải bị loại bỏ; bản đang dùng được giữ nguyên.' }
        Write-Host 'Đang kiểm tra và giải nén vào thư mục app...' -ForegroundColor Cyan
        Expand-KhoHoaArchive -Archive $archive -Destination $staging
        if (-not (Test-KhoHoaRuntime $staging)) { throw 'Gói tải thiếu EXE, DLL hoặc dữ liệu Flutter. Chưa đổi bản đang dùng.' }
        [IO.File]::WriteAllText((Join-Path $staging 'installed-release.json'), ($Manifest | ConvertTo-Json),
            (New-Object Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $directory) {
            $quarantine = Join-Path $versions ('.previous-' + $nonce)
            [IO.Directory]::Move($directory, $quarantine)
        }
        try {
            [IO.Directory]::Move($staging, $directory)
            Set-KhoHoaCurrent -AppRoot $AppRoot -Manifest $Manifest
        } catch {
            if ($quarantine -and (Test-Path -LiteralPath $quarantine)) {
                if (Test-Path -LiteralPath $directory) { Remove-Item -LiteralPath $directory -Recurse -Force }
                [IO.Directory]::Move($quarantine, $directory)
            }
            throw
        }
        return (Join-Path $directory $script:KhoHoaExeName)
    } finally {
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
        if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
        # Previous runtimes remain available; inventory in AppData is never removed.
    }
}

function Invoke-KhoHoaBootstrap {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$AppRoot, [switch]$Update, [switch]$NoLaunch)
    $AppRoot = [IO.Path]::GetFullPath($AppRoot)
    $mutex = $null
    $ownsMutex = $false
    $lock = $null
    try {
        if (-not $NoLaunch) {
            if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or -not [Environment]::Is64BitOperatingSystem) {
                throw 'Bản này cần Windows 64-bit.'
            }
            $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $mutex = New-Object Threading.Mutex($false, ('Global\NXD.KhoHoa.Launcher.' + $sid))
            try { $ownsMutex = $mutex.WaitOne(0) }
            catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
            if (-not $ownsMutex) {
                Write-Host 'Kho Hoa đang được tải hoặc khởi chạy ở cửa sổ khác.' -ForegroundColor Yellow
                return
            }
            $running = @(Get-Process -Name 'quanlykho_nxd' -ErrorAction SilentlyContinue)
            if ($running.Count -gt 0) {
                if ($Update) { throw 'Hãy đóng Kho Hoa trước khi cập nhật. Dữ liệu kho vẫn được giữ nguyên.' }
                Write-Host 'Kho Hoa đang mở. Hãy dùng cửa sổ ứng dụng hiện tại.' -ForegroundColor Green
                try { $shell = New-Object -ComObject WScript.Shell; [void]$shell.AppActivate($running[0].Id) } catch { }
                return
            }
        }
        $lock = Open-KhoHoaLock -AppRoot $AppRoot
        $installed = Get-KhoHoaInstalled -AppRoot $AppRoot
        $exe = $null
        if ($null -ne $installed -and -not $Update) {
            $exe = $installed.Exe
        } else {
            Write-Host 'Đang tìm bản Windows đã đóng gói...' -ForegroundColor Cyan
            try { $manifest = ConvertTo-KhoHoaManifest (Get-KhoHoaRelease) }
            catch { throw "Không tải được bản Windows. Kiểm tra kết nối mạng rồi chạy lại. Chi tiết: $($_.Exception.Message)" }
            if ($null -ne $installed -and $installed.Manifest.sha256 -eq $manifest.sha256 -and $installed.Manifest.commit -eq $manifest.commit) {
                $exe = $installed.Exe
            } else {
                $exe = Install-KhoHoaRelease -AppRoot $AppRoot -Manifest $manifest
            }
        }
        if ($NoLaunch) { return $exe }
        Write-Host 'Đang mở Kho Hoa...' -ForegroundColor Green
        $process = Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -PassThru
        # Hold the global mutex until the child exists and early startup failures can surface.
        if ($process.WaitForExit(2500)) {
            if ($process.ExitCode -ne 0) { throw "Ứng dụng dừng khi mở (mã $($process.ExitCode)). Thử CAP_NHAT_KHO_HOA.bat để tải lại bản đầy đủ." }
        }
    } finally {
        if ($null -ne $lock) { $lock.Dispose() }
        if ($ownsMutex) { $mutex.ReleaseMutex() }
        if ($null -ne $mutex) { $mutex.Dispose() }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
        if ([string]::IsNullOrWhiteSpace($AppRoot)) {
            $AppRoot = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'app'
        }
        Invoke-KhoHoaBootstrap -AppRoot $AppRoot -Update:$Update -NoLaunch:$NoLaunch
        exit 0
    } catch {
        Write-Host "`nChưa mở được Kho Hoa: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host 'Không cần cài Flutter. Hướng dẫn: https://github.com/cuongihere/quanlykho-nxd/releases/latest'
        exit 1
    }
}
