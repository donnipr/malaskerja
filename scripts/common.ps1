#Requires -Version 5.1
<#
.SYNOPSIS
    Modul utilitas bersama untuk MalasKerja MCP Installer.
.DESCRIPTION
    Menyediakan fungsi logging, identitas visual terminal, deteksi sistem dan dependensi,
    validasi keamanan path/URL, manipulasi JSON aman (UTF-8 tanpa BOM, kompatibel PS 5.1 & PS 7),
    backup/restore otomatis, dan pembuat konfigurasi MCP dinamis untuk Antigravity CLI.
#>

Set-StrictMode -Version Latest

# ============================================================================
# KONSTANTA GLOBAL MALASKERJA
# ============================================================================
$script:MalasKerjaName = "MALASKERJA"
$script:MalasKerjaTagline = "Biar MCP yang Kerja, Kamu Tinggal Pakai!"
$script:MalasKerjaVersion = "1.0.0"

$script:DefaultWorkspacePath = "D:\MCP"
$script:QgisMcpRepoUrl = "https://github.com/jjsantos01/qgis_mcp.git"
$script:QgisMcpPluginDirName = "qgis_mcp_plugin"
$script:QgisMcpServerScriptName = "qgis_mcp_server.py"
$script:QgisMcpDefaultHost = "127.0.0.1"
$script:QgisMcpDefaultPort = 9876

$script:ExcelMcpPackage = "@negokaz/excel-mcp-server"
$script:ExcelMcpPagingLimitDefault = "4000"

$script:PowerPointMcpPackageName = "@sbroenne/mcp-server-powerpoint"
$script:PowerPointMcpPinnedVersion = "0.3.5"
$script:PowerPointMcpPackage = "@sbroenne/mcp-server-powerpoint@0.3.5"

$script:FilesystemMcpPackage = "@modelcontextprotocol/server-filesystem"

$script:ManagedMcpServers = @(
    "qgis",
    "excel",
    "powerpoint",
    "excel-files",
    "powerpoint-files"
)

$script:MkLogFilePath = $null

# ============================================================================
# HELPER PATH & KEAMANAN
# ============================================================================
function Join-PathMulti {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Parts
    )

    $result = $Parts[0]
    for ($i = 1; $i -lt $Parts.Length; $i++) {
        if (-not [string]::IsNullOrWhiteSpace($Parts[$i])) {
            $result = Join-Path -Path $result -ChildPath $Parts[$i]
        }
    }
    return $result
}

function Get-DefaultMcpConfigPath {
    [CmdletBinding()]
    param()

    if ([string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        throw "Variabel lingkungan USERPROFILE tidak ditemukan."
    }
    return (Join-PathMulti -Parts @($env:USERPROFILE, ".gemini", "config", "mcp_config.json"))
}

function Get-DefaultWorkspacePath {
    [CmdletBinding()]
    param()

    return $script:DefaultWorkspacePath
}

function Test-SafeWorkspacePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $result = [PSCustomObject]@{
        IsValid = $false
        Reason  = ""
        NormalizedPath = $null
    }

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $result.Reason = "Path workspace tidak boleh kosong."
        return $result
    }

    if ($Path -match '(^|[\\/])\.\.([\\/]|$)') {
        $result.Reason = "Path workspace tidak boleh mengandung path traversal ('..')."
        return $result
    }

    if (-not [System.IO.Path]::IsPathRooted($Path)) {
        $result.Reason = "Path workspace harus berupa path absolut (contoh: D:\MCP)."
        return $result
    }

    try {
        $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    }
    catch {
        $result.Reason = "Format path tidak valid: $($_.Exception.Message)"
        return $result
    }

    # Larang root drive (mis. C:, D:, C:\, D:\)
    if ($fullPath -match '^[A-Za-z]:$') {
        $result.Reason = "Demi keamanan, path workspace tidak boleh menunjuk langsung ke root drive ('$fullPath\'). Gunakan subfolder seperti '$fullPath\MCP'."
        return $result
    }

    # Larang path UNC yang berisiko atau tidak sesuai desktop lokal
    if ($fullPath.StartsWith("\\")) {
        $result.Reason = "Path jaringan UNC tidak disarankan sebagai workspace MCP lokal."
        return $result
    }

    # Larang direktori sistem Windows dan root profil pengguna
    $blockedPaths = @(
        $env:SystemRoot,
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:ProgramData,
        $env:USERPROFILE,
        "C:\Users"
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object {
        try { [System.IO.Path]::GetFullPath($_).TrimEnd('\', '/').ToLowerInvariant() } catch { $null }
    } | Where-Object { $null -ne $_ }

    $lowerPath = $fullPath.ToLowerInvariant()
    foreach ($blocked in $blockedPaths) {
        if ($lowerPath -eq $blocked) {
            $result.Reason = "Demi keamanan, path workspace tidak boleh menunjuk ke folder sistem atau root profil ('$fullPath')."
            return $result
        }
        if (($blocked -like "*\windows" -or $blocked -like "*\program files*") -and $lowerPath.StartsWith("$blocked\")) {
            $result.Reason = "Demi keamanan, path workspace tidak boleh berada di dalam folder sistem ('$fullPath')."
            return $result
        }
    }

    $result.IsValid = $true
    $result.NormalizedPath = $fullPath
    return $result
}

function Test-HttpsUrl {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $false)]
        [string[]]$AllowedHosts = @("github.com", "raw.githubusercontent.com", "registry.npmjs.org")
    )

    try {
        $uri = [System.Uri]$Url
        if ($uri.Scheme -ne "https") {
            return $false
        }
        if ($AllowedHosts.Count -gt 0 -and ($AllowedHosts -notcontains $uri.Host.ToLowerInvariant())) {
            return $false
        }
        return $true
    }
    catch {
        return $false
    }
}

function Test-AllowedNpmPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageSpec
    )

    # Validasi ketat nama paket npm yang diizinkan (scoped/unscoped + optional semver)
    return ($PackageSpec -match '^(@[a-z0-9\-_]+/)?[a-z0-9\-_\.]+(@[0-9]+\.[0-9]+\.[0-9]+(-[a-z0-9\.]+)?)?$')
}

# ============================================================================
# LOGGING & IDENTITAS VISUAL TERMINAL
# ============================================================================
function Initialize-MkLogging {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    if ($DryRun) {
        $script:MkLogFilePath = $null
        return $null
    }

    try {
        $logsDir = Join-Path -Path $WorkspacePath -ChildPath "logs"
        if (-not (Test-Path -LiteralPath $logsDir)) {
            New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
        }
        $dateStamp = Get-Date -Format "yyyyMMdd"
        $script:MkLogFilePath = Join-Path -Path $logsDir -ChildPath "malaskerja-$dateStamp.log"
        return $script:MkLogFilePath
    }
    catch {
        $script:MkLogFilePath = $null
        return $null
    }
}

function Write-MkLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [ValidateSet("INFO", "PASS", "WARNING", "FAIL", "STEP", "DRYRUN")]
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$timestamp] [$Level] $Message"

    $color = "Gray"
    $prefix = "[INFO]"
    switch ($Level) {
        "INFO"    { $color = "Gray";       $prefix = "[INFO]   " }
        "PASS"    { $color = "Green";      $prefix = "[PASS]   " }
        "WARNING" { $color = "Yellow";     $prefix = "[WARNING]" }
        "FAIL"    { $color = "Red";        $prefix = "[FAIL]   " }
        "STEP"    { $color = "Cyan";       $prefix = "[STEP]   " }
        "DRYRUN"  { $color = "DarkYellow"; $prefix = "[DRY-RUN]" }
    }

    Write-Host "$prefix $Message" -ForegroundColor $color

    if (-not [string]::IsNullOrWhiteSpace($script:MkLogFilePath)) {
        try {
            $logDir = Split-Path -Path $script:MkLogFilePath -Parent
            if (-not (Test-Path -LiteralPath $logDir)) {
                New-Item -ItemType Directory -Path $logDir -Force | Out-Null
            }
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::AppendAllText($script:MkLogFilePath, "$line$([Environment]::NewLine)", $utf8NoBom)
        }
        catch {
            # Jangan hentikan installer jika penulisan file log gagal
        }
    }
}

function Show-MalasKerjaBanner {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Subtitle = $script:MalasKerjaTagline,

        [Parameter(Mandatory = $false)]
        [switch]$Compact
    )

    Write-Host ""
    if (-not $Compact) {
        Write-Host "    +-------+   ================================================" -ForegroundColor DarkCyan
        Write-Host "    | [o_o] |             MALASKERJA  v$($script:MalasKerjaVersion)" -ForegroundColor Cyan
        Write-Host "    | /|_|\ |     $Subtitle" -ForegroundColor DarkYellow
        Write-Host "    +-------+   ================================================" -ForegroundColor DarkCyan
    }
    else {
        Write-Host "========================================" -ForegroundColor DarkCyan
        Write-Host "          MALASKERJA INSTALLER" -ForegroundColor Cyan
        Write-Host "     $Subtitle" -ForegroundColor DarkYellow
        Write-Host "========================================" -ForegroundColor DarkCyan
    }
    Write-Host ""
}

function Confirm-MkAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,

        [Parameter(Mandatory = $false)]
        [switch]$DefaultYes,

        [Parameter(Mandatory = $false)]
        [switch]$Force
    )

    if ($Force) {
        return $true
    }

    $hint = if ($DefaultYes) { "[Y/n]" } else { "[y/N]" }
    $answer = Read-Host "$Prompt $hint"

    if ([string]::IsNullOrWhiteSpace($answer)) {
        return [bool]$DefaultYes
    }

    $normalized = $answer.Trim().ToLowerInvariant()
    return ($normalized -eq "y" -or $normalized -eq "ya" -or $normalized -eq "yes")
}

# ============================================================================
# FILE UTF-8 NO-BOM, JSON PARSER & BACKUP/RESTORE (PS 5.1 & PS 7 SAFE)
# ============================================================================
function Read-Utf8File {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Write-Utf8NoBomFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Content
    )

    $parent = Split-Path -Path $Path -Parent
    if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

function ConvertTo-OrderedMap {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        $InputObject
    )

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        $ordered = New-Object System.Collections.Specialized.OrderedDictionary
        foreach ($key in $InputObject.Keys) {
            $ordered[$key] = ConvertTo-OrderedMap -InputObject $InputObject[$key]
        }
        return $ordered
    }

    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $ordered = New-Object System.Collections.Specialized.OrderedDictionary
        foreach ($prop in $InputObject.PSObject.Properties) {
            $ordered[$prop.Name] = ConvertTo-OrderedMap -InputObject $prop.Value
        }
        return $ordered
    }

    if (($InputObject -is [System.Collections.IEnumerable]) -and -not ($InputObject -is [string])) {
        $list = New-Object System.Collections.ArrayList
        foreach ($item in $InputObject) {
            [void]$list.Add((ConvertTo-OrderedMap -InputObject $item))
        }
        return ,$list.ToArray()
    }

    return $InputObject
}

function Test-JsonContentValid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$JsonText
    )

    try {
        $null = $JsonText | ConvertFrom-Json -ErrorAction Stop
        return $true
    }
    catch {
        return $false
    }
}

function Test-JsonFileValid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $result = [PSCustomObject]@{
        Exists  = $false
        IsValid = $false
        Error   = $null
        Object  = $null
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        $result.Error = "File tidak ditemukan: $Path"
        return $result
    }

    $result.Exists = $true
    try {
        $raw = Read-Utf8File -Path $Path
        if ([string]::IsNullOrWhiteSpace($raw)) {
            $result.Error = "File JSON kosong."
            return $result
        }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        $result.IsValid = $true
        $result.Object = $parsed
        return $result
    }
    catch {
        $result.Error = $_.Exception.Message
        return $result
    }
}

function Read-McpConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath
    )

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        $newConfig = New-Object System.Collections.Specialized.OrderedDictionary
        $newConfig["mcpServers"] = New-Object System.Collections.Specialized.OrderedDictionary
        return $newConfig
    }

    $raw = Read-Utf8File -Path $ConfigPath
    if ([string]::IsNullOrWhiteSpace($raw)) {
        $newConfig = New-Object System.Collections.Specialized.OrderedDictionary
        $newConfig["mcpServers"] = New-Object System.Collections.Specialized.OrderedDictionary
        return $newConfig
    }

    $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
    $configMap = ConvertTo-OrderedMap -InputObject $parsed

    if (-not ($configMap -is [System.Collections.IDictionary])) {
        throw "Struktur root file JSON bukan objek JSON yang valid: $ConfigPath"
    }

    if (-not $configMap.Contains("mcpServers") -or $null -eq $configMap["mcpServers"]) {
        $configMap["mcpServers"] = New-Object System.Collections.Specialized.OrderedDictionary
    }
    elseif (-not ($configMap["mcpServers"] -is [System.Collections.IDictionary])) {
        throw "Properti 'mcpServers' di '$ConfigPath' bukan objek JSON yang valid."
    }

    return $configMap
}

function Backup-FileSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourcePath,

        [Parameter(Mandatory = $true)]
        [string]$BackupDirectory,

        [Parameter(Mandatory = $false)]
        [string]$Prefix = "backup",

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    if (-not (Test-Path -LiteralPath $SourcePath)) {
        return $null
    }

    $stamp = Get-Date -Format "yyyyMMdd-HHmmss-fff"
    $leaf = Split-Path -Path $SourcePath -Leaf
    $destPath = Join-Path -Path $BackupDirectory -ChildPath "$Prefix-$stamp-$leaf"

    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan membuat backup '$SourcePath' ke '$destPath'."
        return $destPath
    }

    if (-not (Test-Path -LiteralPath $BackupDirectory)) {
        New-Item -ItemType Directory -Path $BackupDirectory -Force | Out-Null
    }

    if (Test-Path -LiteralPath $SourcePath -PathType Container) {
        Copy-Item -LiteralPath $SourcePath -Destination $destPath -Recurse -Force
    }
    else {
        Copy-Item -LiteralPath $SourcePath -Destination $destPath -Force
    }

    Write-MkLog -Level "INFO" -Message "Backup dibuat: $destPath"
    return $destPath
}

function Save-McpConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$ConfigObject,

        [Parameter(Mandatory = $true)]
        [string]$BackupDirectory,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    $jsonOutput = $ConfigObject | ConvertTo-Json -Depth 10

    if (-not (Test-JsonContentValid -JsonText $jsonOutput)) {
        throw "Hasil serialisasi JSON tidak valid. Perubahan dibatalkan."
    }

    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan menyimpan konfigurasi MCP ke '$ConfigPath' (JSON valid)."
        return [PSCustomObject]@{
            Saved      = $false
            DryRun     = $true
            ConfigPath = $ConfigPath
            BackupPath = $null
            Json       = $jsonOutput
        }
    }

    $backupPath = $null
    if (Test-Path -LiteralPath $ConfigPath) {
        $backupPath = Backup-FileSafe -SourcePath $ConfigPath -BackupDirectory $BackupDirectory -Prefix "mcp_config"
    }

    try {
        Write-Utf8NoBomFile -Path $ConfigPath -Content ($jsonOutput + [Environment]::NewLine)

        $verify = Test-JsonFileValid -Path $ConfigPath
        if (-not $verify.IsValid) {
            throw "Validasi pasca-tulis gagal: $($verify.Error)"
        }

        Write-MkLog -Level "PASS" -Message "Konfigurasi MCP berhasil disimpan dan tervalidasi: $ConfigPath"
        return [PSCustomObject]@{
            Saved      = $true
            DryRun     = $false
            ConfigPath = $ConfigPath
            BackupPath = $backupPath
            Json       = $jsonOutput
        }
    }
    catch {
        Write-MkLog -Level "FAIL" -Message "Gagal menyimpan konfigurasi MCP: $($_.Exception.Message)"
        if ($backupPath -and (Test-Path -LiteralPath $backupPath)) {
            try {
                Copy-Item -LiteralPath $backupPath -Destination $ConfigPath -Force
                Write-MkLog -Level "WARNING" -Message "Konfigurasi dikembalikan otomatis dari backup: $backupPath"
            }
            catch {
                Write-MkLog -Level "FAIL" -Message "Gagal mengembalikan backup: $($_.Exception.Message)"
            }
        }
        throw
    }
}

# ============================================================================
# INISIALISASI STRUKTUR WORKSPACE
# ============================================================================
function Initialize-MkWorkspace {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    $check = Test-SafeWorkspacePath -Path $WorkspacePath
    if (-not $check.IsValid) {
        throw $check.Reason
    }

    $root = $check.NormalizedPath
    $subDirs = @(
        "QGIS",
        (Join-PathMulti -Parts @("EXCEL", "input")),
        (Join-PathMulti -Parts @("EXCEL", "output")),
        (Join-PathMulti -Parts @("EXCEL", "backup")),
        (Join-PathMulti -Parts @("EXCEL", "reports")),
        (Join-PathMulti -Parts @("POWERPOINT", "input")),
        (Join-PathMulti -Parts @("POWERPOINT", "output")),
        (Join-PathMulti -Parts @("POWERPOINT", "backup")),
        (Join-PathMulti -Parts @("POWERPOINT", "reports")),
        "logs",
        (Join-PathMulti -Parts @("logs", "backups"))
    )

    $created = @()
    $existingCount = 0
    foreach ($rel in $subDirs) {
        $full = Join-Path -Path $root -ChildPath $rel
        if (-not (Test-Path -LiteralPath $full)) {
            if ($DryRun) {
                Write-MkLog -Level "DRYRUN" -Message "Akan membuat folder workspace: $full"
            }
            else {
                New-Item -ItemType Directory -Path $full -Force | Out-Null
                Write-MkLog -Level "PASS" -Message "Folder workspace dibuat: $full"
            }
            $created += $full
        }
        else {
            $existingCount++
        }
    }

    if ($existingCount -gt 0) {
        Write-MkLog -Level "INFO" -Message "Struktur workspace terverifikasi ($existingCount folder sudah tersedia di '$root')."
    }

    return [PSCustomObject]@{
        WorkspacePath = $root
        CreatedCount  = $created.Count
        CreatedPaths  = $created
    }
}

# ============================================================================
# DETEKSI LINGKUNGAN, DEPENDENSI & APLIKASI WINDOWS
# ============================================================================
function Get-WindowsSystemInfo {
    [CmdletBinding()]
    param()

    $osCaption = "Windows"
    $osVersion = [System.Environment]::OSVersion.Version.ToString()
    $osBuild = [System.Environment]::OSVersion.Version.Build
    $is64BitOs = [System.Environment]::Is64BitOperatingSystem
    $is64BitProcess = [System.Environment]::Is64BitProcess
    $arch = $env:PROCESSOR_ARCHITECTURE

    try {
        $cimOs = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ($cimOs) {
            $osCaption = $cimOs.Caption
            $osVersion = $cimOs.Version
            $osBuild = [int]$cimOs.BuildNumber
        }
    }
    catch {
        # Fallback ke System.Environment jika CIM tidak tersedia
    }

    $isAdmin = $false
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        $isAdmin = $false
    }

    $isSupportedWindows = ($osBuild -ge 10240) -and $is64BitOs

    return [PSCustomObject]@{
        Caption            = $osCaption
        Version            = $osVersion
        Build              = $osBuild
        Architecture       = $arch
        Is64BitOS          = $is64BitOs
        Is64BitProcess     = $is64BitProcess
        IsSupportedWindows = $isSupportedWindows
        PowerShellVersion  = $PSVersionTable.PSVersion.ToString()
        PowerShellEdition  = if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { "Desktop" }
        UserName           = $env:USERNAME
        UserProfile        = $env:USERPROFILE
        IsAdministrator    = $isAdmin
    }
}

function Invoke-QuickCommandVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable,

        [Parameter(Mandatory = $false)]
        [string[]]$Arguments = @("--version")
    )

    try {
        $output = & $Executable @Arguments 2>&1 | Select-Object -First 2
        if ($null -eq $output) { return "" }
        return (($output | ForEach-Object { $_.ToString().Trim() }) -join " ").Trim()
    }
    catch {
        return ""
    }
}

function Find-AntigravityCli {
    [CmdletBinding()]
    param()

    $candidates = @()
    foreach ($cmdName in @("agy", "antigravity")) {
        $cmd = Get-Command -Name $cmdName -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd -and $cmd.Source) {
            $candidates += $cmd.Source
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $candidates += (Join-PathMulti -Parts @($env:LOCALAPPDATA, "agy", "bin", "agy.exe"))
        $candidates += (Join-PathMulti -Parts @($env:LOCALAPPDATA, "Programs", "Antigravity", "bin", "agy.exe"))
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $candidates += (Join-PathMulti -Parts @($env:APPDATA, "npm", "agy.cmd"))
    }

    foreach ($path in ($candidates | Select-Object -Unique)) {
        if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path)) {
            $ver = Invoke-QuickCommandVersion -Executable $path -Arguments @("--version")
            return [PSCustomObject]@{
                Found   = $true
                Path    = $path
                Version = $ver
            }
        }
    }

    return [PSCustomObject]@{
        Found   = $false
        Path    = $null
        Version = $null
    }
}

function Find-NodeJs {
    [CmdletBinding()]
    param()

    $cmd = Get-Command -Name "node" -ErrorAction SilentlyContinue | Select-Object -First 1
    $nodePath = if ($cmd) { $cmd.Source } else { $null }

    if (-not $nodePath -and $env:ProgramFiles) {
        $fallback = Join-PathMulti -Parts @($env:ProgramFiles, "nodejs", "node.exe")
        if (Test-Path -LiteralPath $fallback) { $nodePath = $fallback }
    }

    if (-not $nodePath) {
        return [PSCustomObject]@{
            Found        = $false
            Path         = $null
            Version      = $null
            MajorVersion = 0
            Architecture = $null
            IsX64        = $false
        }
    }

    $ver = Invoke-QuickCommandVersion -Executable $nodePath -Arguments @("-v")
    $arch = Invoke-QuickCommandVersion -Executable $nodePath -Arguments @("-p", "process.arch")
    $major = 0
    if ($ver -match 'v?(\d+)\.') {
        $major = [int]$Matches[1]
    }

    return [PSCustomObject]@{
        Found        = $true
        Path         = $nodePath
        Version      = $ver
        MajorVersion = $major
        Architecture = $arch
        IsX64        = ($arch -eq "x64")
    }
}

function Find-Npm {
    [CmdletBinding()]
    param()

    $npmCmd = Get-Command -Name "npm" -ErrorAction SilentlyContinue | Select-Object -First 1
    $npxCmd = Get-Command -Name "npx" -ErrorAction SilentlyContinue | Select-Object -First 1

    $npmPath = if ($npmCmd) { $npmCmd.Source } else { $null }
    $npxPath = if ($npxCmd) { $npxCmd.Source } else { $null }

    $ver = if ($npmPath) { Invoke-QuickCommandVersion -Executable $npmPath -Arguments @("-v") } else { $null }

    return [PSCustomObject]@{
        Found   = ($null -ne $npmPath)
        Path    = $npmPath
        NpxPath = $npxPath
        HasNpx  = ($null -ne $npxPath)
        Version = $ver
    }
}

function Find-Git {
    [CmdletBinding()]
    param()

    $cmd = Get-Command -Name "git" -ErrorAction SilentlyContinue | Select-Object -First 1
    $gitPath = if ($cmd) { $cmd.Source } else { $null }

    if (-not $gitPath -and $env:ProgramFiles) {
        $fallback = Join-PathMulti -Parts @($env:ProgramFiles, "Git", "cmd", "git.exe")
        if (Test-Path -LiteralPath $fallback) { $gitPath = $fallback }
    }

    if (-not $gitPath) {
        return [PSCustomObject]@{
            Found   = $false
            Path    = $null
            Version = $null
        }
    }

    $ver = Invoke-QuickCommandVersion -Executable $gitPath -Arguments @("--version")
    return [PSCustomObject]@{
        Found   = $true
        Path    = $gitPath
        Version = $ver
    }
}

function Find-Uv {
    [CmdletBinding()]
    param()

    $candidates = @()
    $cmd = Get-Command -Name "uv" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) { $candidates += $cmd.Source }

    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        $candidates += (Join-PathMulti -Parts @($env:USERPROFILE, ".local", "bin", "uv.exe"))
        $candidates += (Join-PathMulti -Parts @($env:USERPROFILE, ".cargo", "bin", "uv.exe"))
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $candidates += (Join-PathMulti -Parts @($env:LOCALAPPDATA, "Programs", "uv", "uv.exe"))
        $candidates += (Join-PathMulti -Parts @($env:LOCALAPPDATA, "Microsoft", "WinGet", "Links", "uv.exe"))
    }

    foreach ($path in ($candidates | Select-Object -Unique)) {
        if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path)) {
            $ver = Invoke-QuickCommandVersion -Executable $path -Arguments @("--version")
            return [PSCustomObject]@{
                Found   = $true
                Path    = $path
                Version = $ver
            }
        }
    }

    return [PSCustomObject]@{
        Found   = $false
        Path    = $null
        Version = $null
    }
}

function Find-QgisDesktop {
    [CmdletBinding()]
    param()

    $foundPaths = New-Object System.Collections.ArrayList

    # 1. Cek PATH
    foreach ($name in @("qgis-bin.exe", "qgis-ltr-bin.exe", "qgis.bat", "qgis-ltr.bat")) {
        $cmd = Get-Command -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd -and $cmd.Source) {
            [void]$foundPaths.Add($cmd.Source)
        }
    }

    # 2. Cek folder standar QGIS di Program Files, OSGeo4W, dan LocalAppData
    $searchBases = @()
    if ($env:ProgramFiles) {
        $searchBases += (Get-ChildItem -Path $env:ProgramFiles -Directory -Filter "QGIS*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { $_.FullName })
    }
    foreach ($osgeo in @("C:\OSGeo4W", "C:\OSGeo4W64")) {
        if (Test-Path -LiteralPath $osgeo) { $searchBases += $osgeo }
    }
    if ($env:LOCALAPPDATA) {
        $localProg = Join-Path -Path $env:LOCALAPPDATA -ChildPath "Programs"
        if (Test-Path -LiteralPath $localProg) {
            $searchBases += (Get-ChildItem -Path $localProg -Directory -Filter "QGIS*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { $_.FullName })
        }
    }

    foreach ($base in $searchBases) {
        foreach ($relBin in @("bin\qgis-bin.exe", "bin\qgis-ltr-bin.exe", "bin\qgis.bat", "bin\qgis-ltr.bat")) {
            $candidate = Join-Path -Path $base -ChildPath $relBin
            if (Test-Path -LiteralPath $candidate) {
                [void]$foundPaths.Add($candidate)
                break
            }
        }
    }

    # 3. Cek Registry Uninstall
    $regRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $regDisplayName = $null
    $regDisplayVersion = $null
    foreach ($regRoot in $regRoots) {
        try {
            $entry = Get-ItemProperty -Path $regRoot -ErrorAction SilentlyContinue |
                Where-Object { $_.PSObject.Properties["DisplayName"] -and $_.DisplayName -match '^QGIS\b' } |
                Sort-Object DisplayVersion -Descending |
                Select-Object -First 1
            if ($entry) {
                $regDisplayName = $entry.DisplayName
                if ($entry.PSObject.Properties["DisplayVersion"]) {
                    $regDisplayVersion = $entry.DisplayVersion
                }
                if ($entry.PSObject.Properties["InstallLocation"] -and -not [string]::IsNullOrWhiteSpace($entry.InstallLocation)) {
                    foreach ($relBin in @("bin\qgis-bin.exe", "bin\qgis-ltr-bin.exe")) {
                        $cand = Join-Path -Path $entry.InstallLocation -ChildPath $relBin
                        if (Test-Path -LiteralPath $cand) { [void]$foundPaths.Add($cand) }
                    }
                }
                break
            }
        }
        catch { }
    }

    $uniquePaths = @($foundPaths | Select-Object -Unique)
    $primaryPath = if ($uniquePaths.Count -gt 0) { $uniquePaths[0] } else { $null }
    $isFound = ($null -ne $primaryPath) -or ($null -ne $regDisplayName)

    return [PSCustomObject]@{
        Found          = $isFound
        Path           = $primaryPath
        AllPaths       = $uniquePaths
        DisplayName    = $regDisplayName
        DisplayVersion = $regDisplayVersion
    }
}

function Get-QgisActiveProfile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string]$QgisAppDataRoot
    )

    $qgisBase = $QgisAppDataRoot
    if ([string]::IsNullOrWhiteSpace($qgisBase)) {
        $appDataQgis = Join-Path -Path $env:APPDATA -ChildPath "QGIS"
        $qgis4 = Join-Path -Path $appDataQgis -ChildPath "QGIS4"
        $qgis3 = Join-Path -Path $appDataQgis -ChildPath "QGIS3"
        if ((Test-Path -LiteralPath $qgis3) -or -not (Test-Path -LiteralPath $qgis4)) {
            $qgisBase = $qgis3
        }
        else {
            $qgisBase = $qgis4
        }
    }

    $profilesDir = Join-Path -Path $qgisBase -ChildPath "profiles"
    $profileName = "default"
    $detectedFromIni = $false

    # QGIS menyimpan profiles.ini di QGIS3\profiles\profiles.ini atau QGIS3\profiles.ini
    $iniCandidates = @(
        (Join-Path -Path $profilesDir -ChildPath "profiles.ini"),
        (Join-Path -Path $qgisBase -ChildPath "profiles.ini")
    )

    foreach ($iniPath in $iniCandidates) {
        if (Test-Path -LiteralPath $iniPath) {
            try {
                $lines = Get-Content -LiteralPath $iniPath -ErrorAction Stop
                foreach ($line in $lines) {
                    if ($line -match '^\s*defaultProfile\s*=\s*(.+?)\s*$') {
                        $val = $Matches[1].Trim().Trim('"')
                        if (-not [string]::IsNullOrWhiteSpace($val)) {
                            $profileName = $val
                            $detectedFromIni = $true
                            break
                        }
                    }
                }
            }
            catch { }
            if ($detectedFromIni) { break }
        }
    }

    $profilePath = Join-Path -Path $profilesDir -ChildPath $profileName
    $pluginsDir = Join-PathMulti -Parts @($profilePath, "python", "plugins")
    $pluginTargetDir = Join-Path -Path $pluginsDir -ChildPath $script:QgisMcpPluginDirName

    return [PSCustomObject]@{
        QgisBaseDir     = $qgisBase
        ProfilesDir     = $profilesDir
        ProfileName     = $profileName
        DetectedFromIni = $detectedFromIni
        ProfileExists   = (Test-Path -LiteralPath $profilePath)
        ProfilePath     = $profilePath
        PluginsDir      = $pluginsDir
        PluginTargetDir = $pluginTargetDir
        PluginInstalled = (Test-Path -LiteralPath (Join-Path -Path $pluginTargetDir -ChildPath "metadata.txt"))
    }
}

function Find-OfficeApplication {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("Excel", "PowerPoint")]
        [string]$AppName
    )

    $exeName = if ($AppName -eq "Excel") { "EXCEL.EXE" } else { "POWERPNT.EXE" }
    $progId = if ($AppName -eq "Excel") { "Excel.Application" } else { "PowerPoint.Application" }

    $exePath = $null
    $appPathRegKeys = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$exeName",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\$exeName",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$exeName"
    )

    foreach ($regKey in $appPathRegKeys) {
        if (Test-Path -LiteralPath $regKey) {
            try {
                $item = Get-ItemProperty -LiteralPath $regKey -ErrorAction Stop
                $defaultVal = $item.'(default)'
                if (-not [string]::IsNullOrWhiteSpace($defaultVal)) {
                    $cleanVal = $defaultVal.Trim('"')
                    if (Test-Path -LiteralPath $cleanVal) {
                        $exePath = $cleanVal
                        break
                    }
                }
            }
            catch { }
        }
    }

    if (-not $exePath) {
        $officeFolders = @(
            (Join-PathMulti -Parts @($env:ProgramFiles, "Microsoft Office", "root", "Office16", $exeName)),
            (Join-PathMulti -Parts @($env:ProgramFiles, "Microsoft Office", "Office16", $exeName)),
            (Join-PathMulti -Parts @(${env:ProgramFiles(x86)}, "Microsoft Office", "root", "Office16", $exeName)),
            (Join-PathMulti -Parts @(${env:ProgramFiles(x86)}, "Microsoft Office", "Office16", $exeName)),
            (Join-PathMulti -Parts @($env:ProgramFiles, "Microsoft Office", "Office15", $exeName)),
            (Join-PathMulti -Parts @(${env:ProgramFiles(x86)}, "Microsoft Office", "Office15", $exeName))
        )
        foreach ($cand in $officeFolders) {
            if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath $cand)) {
                $exePath = $cand
                break
            }
        }
    }

    $comRegistered = $false
    try {
        $comRegistered = Test-Path -LiteralPath "Registry::HKEY_CLASSES_ROOT\$progId"
    }
    catch {
        $comRegistered = $false
    }

    $fileVersion = $null
    if ($exePath -and (Test-Path -LiteralPath $exePath)) {
        try {
            $fileVersion = (Get-Item -LiteralPath $exePath).VersionInfo.ProductVersion
        }
        catch { }
    }

    return [PSCustomObject]@{
        AppName       = $AppName
        Found         = (($null -ne $exePath) -or $comRegistered)
        Path          = $exePath
        Version       = $fileVersion
        ComRegistered = $comRegistered
        ProgId        = $progId
    }
}

function Find-ExcelDesktop {
    [CmdletBinding()]
    param()
    return (Find-OfficeApplication -AppName "Excel")
}

function Find-PowerPointDesktop {
    [CmdletBinding()]
    param()
    return (Find-OfficeApplication -AppName "PowerPoint")
}

function Test-LocalTcpPort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string]$HostName = "127.0.0.1",

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [Parameter(Mandatory = $false)]
        [int]$TimeoutMs = 500
    )

    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $async = $client.BeginConnect($HostName, $Port, $null, $null)
        $connected = $async.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        if ($connected -and $client.Connected) {
            $client.EndConnect($async)
            return $true
        }
        return $false
    }
    catch {
        return $false
    }
    finally {
        if ($null -ne $client) {
            try { $client.Close() } catch { }
            try { $client.Dispose() } catch { }
        }
    }
}

# ============================================================================
# PEMBUAT DEFINISI SERVER MCP DINAMIS
# ============================================================================
function Get-QgisServerDirectory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath
    )

    $repoDir = Join-PathMulti -Parts @($WorkspacePath, "QGIS", "qgis_mcp")
    $srcDir = Join-PathMulti -Parts @($repoDir, "src", "qgis_mcp")

    # Jika repo sudah ada dan qgis_mcp_server.py ada di src/qgis_mcp (struktur standar jjsantos01/qgis_mcp)
    if (Test-Path -LiteralPath (Join-Path -Path $srcDir -ChildPath $script:QgisMcpServerScriptName)) {
        return $srcDir
    }
    # Fallback jika struktur upstream berubah dan server script ada di root repo
    if (Test-Path -LiteralPath (Join-Path -Path $repoDir -ChildPath $script:QgisMcpServerScriptName)) {
        return $repoDir
    }
    return $srcDir
}

function Get-MalasKerjaServerDefinitions {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath,

        [Parameter(Mandatory = $false)]
        [string]$UvPath,

        [Parameter(Mandatory = $false)]
        [string]$ExcelPagingCellsLimit = $script:ExcelMcpPagingLimitDefault,

        [Parameter(Mandatory = $false)]
        [string]$PowerPointPackage = $script:PowerPointMcpPackage
    )

    $wsCheck = Test-SafeWorkspacePath -Path $WorkspacePath
    if (-not $wsCheck.IsValid) {
        throw $wsCheck.Reason
    }
    $wsRoot = $wsCheck.NormalizedPath

    $resolvedUv = $UvPath
    if ([string]::IsNullOrWhiteSpace($resolvedUv)) {
        $uvInfo = Find-Uv
        if ($uvInfo.Found -and -not [string]::IsNullOrWhiteSpace($uvInfo.Path)) {
            $resolvedUv = $uvInfo.Path
        }
        else {
            $resolvedUv = "uv"
        }
    }

    $qgisServerDir = Get-QgisServerDirectory -WorkspacePath $wsRoot
    $excelDir = Join-Path -Path $wsRoot -ChildPath "EXCEL"
    $pptDir = Join-Path -Path $wsRoot -ChildPath "POWERPOINT"

    # Validasi tambahan agar Filesystem MCP tidak pernah membuka akses drive root
    foreach ($fsDir in @($excelDir, $pptDir)) {
        $fsCheck = Test-SafeWorkspacePath -Path $fsDir
        if (-not $fsCheck.IsValid) {
            throw "Folder Filesystem MCP tidak aman ('$fsDir'): $($fsCheck.Reason)"
        }
    }

    $servers = New-Object System.Collections.Specialized.OrderedDictionary

    # 1. QGIS MCP
    $qgisEntry = New-Object System.Collections.Specialized.OrderedDictionary
    $qgisEntry["command"] = $resolvedUv
    $qgisEntry["args"] = [string[]]@("--directory", $qgisServerDir, "run", $script:QgisMcpServerScriptName)
    $servers["qgis"] = $qgisEntry

    # 2. Excel MCP
    $excelEnv = New-Object System.Collections.Specialized.OrderedDictionary
    $excelEnv["EXCEL_MCP_PAGING_CELLS_LIMIT"] = [string]$ExcelPagingCellsLimit

    $excelEntry = New-Object System.Collections.Specialized.OrderedDictionary
    $excelEntry["command"] = "cmd"
    $excelEntry["args"] = [string[]]@("/c", "npx", "--yes", $script:ExcelMcpPackage)
    $excelEntry["env"] = $excelEnv
    $servers["excel"] = $excelEntry

    # 3. PowerPoint MCP (dipin ke 0.3.5 secara default)
    $pptEntry = New-Object System.Collections.Specialized.OrderedDictionary
    $pptEntry["command"] = "cmd"
    $pptEntry["args"] = [string[]]@("/c", "npx", "--yes", $PowerPointPackage)
    $servers["powerpoint"] = $pptEntry

    # 4. Filesystem MCP - excel-files (terbatas hanya folder EXCEL workspace)
    $excelFsEntry = New-Object System.Collections.Specialized.OrderedDictionary
    $excelFsEntry["command"] = "cmd"
    $excelFsEntry["args"] = [string[]]@("/c", "npx", "--yes", $script:FilesystemMcpPackage, $excelDir)
    $servers["excel-files"] = $excelFsEntry

    # 5. Filesystem MCP - powerpoint-files (terbatas hanya folder POWERPOINT workspace)
    $pptFsEntry = New-Object System.Collections.Specialized.OrderedDictionary
    $pptFsEntry["command"] = "cmd"
    $pptFsEntry["args"] = [string[]]@("/c", "npx", "--yes", $script:FilesystemMcpPackage, $pptDir)
    $servers["powerpoint-files"] = $pptFsEntry

    return $servers
}

function Merge-MalasKerjaMcpServers {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [Parameter(Mandatory = $true)]
        [string]$WorkspacePath,

        [Parameter(Mandatory = $false)]
        [string[]]$TargetServers = $script:ManagedMcpServers,

        [Parameter(Mandatory = $false)]
        [string]$UvPath,

        [Parameter(Mandatory = $false)]
        [string]$ExcelPagingCellsLimit = $script:ExcelMcpPagingLimitDefault,

        [Parameter(Mandatory = $false)]
        [string]$BackupDirectory,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    $config = Read-McpConfig -ConfigPath $ConfigPath
    $definitions = Get-MalasKerjaServerDefinitions -WorkspacePath $WorkspacePath -UvPath $UvPath -ExcelPagingCellsLimit $ExcelPagingCellsLimit

    $existingNames = @($config["mcpServers"].Keys)
    $preservedOtherCount = @($existingNames | Where-Object { $script:ManagedMcpServers -notcontains $_ }).Count

    foreach ($serverKey in $TargetServers) {
        if (-not $definitions.Contains($serverKey)) {
            throw "Server MCP tidak dikenal oleh MalasKerja: '$serverKey'"
        }
        $config["mcpServers"][$serverKey] = $definitions[$serverKey]
        Write-MkLog -Level "INFO" -Message "Entri konfigurasi MCP disiapkan: $serverKey"
    }

    if ($preservedOtherCount -gt 0) {
        Write-MkLog -Level "INFO" -Message "Mempertahankan $preservedOtherCount konfigurasi MCP lain milik pengguna."
    }

    $effectiveBackupDir = $BackupDirectory
    if ([string]::IsNullOrWhiteSpace($effectiveBackupDir)) {
        $effectiveBackupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
    }

    return (Save-McpConfig -ConfigPath $ConfigPath -ConfigObject $config -BackupDirectory $effectiveBackupDir -DryRun:$DryRun)
}

function Remove-MalasKerjaMcpServers {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [Parameter(Mandatory = $true)]
        [string[]]$TargetServers,

        [Parameter(Mandatory = $true)]
        [string]$BackupDirectory,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        Write-MkLog -Level "WARNING" -Message "File konfigurasi MCP tidak ditemukan: $ConfigPath"
        return [PSCustomObject]@{
            Removed = @()
            Skipped = $TargetServers
            Saved   = $false
        }
    }

    $config = Read-McpConfig -ConfigPath $ConfigPath
    $removed = @()
    $skipped = @()

    foreach ($serverKey in $TargetServers) {
        # Pengaman keras: hanya boleh menghapus server milik MalasKerja
        if ($script:ManagedMcpServers -notcontains $serverKey) {
            Write-MkLog -Level "WARNING" -Message "Melewati '$serverKey' karena bukan entri milik MalasKerja."
            $skipped += $serverKey
            continue
        }

        if ($config["mcpServers"].Contains($serverKey)) {
            $config["mcpServers"].Remove($serverKey)
            $removed += $serverKey
            Write-MkLog -Level "INFO" -Message "Entri MCP dihapus dari konfigurasi: $serverKey"
        }
        else {
            $skipped += $serverKey
            Write-MkLog -Level "INFO" -Message "Entri MCP tidak ada di konfigurasi (dilewati): $serverKey"
        }
    }

    if ($removed.Count -eq 0) {
        Write-MkLog -Level "INFO" -Message "Tidak ada entri MalasKerja yang perlu dihapus."
        return [PSCustomObject]@{
            Removed = $removed
            Skipped = $skipped
            Saved   = $false
        }
    }

    $saveResult = Save-McpConfig -ConfigPath $ConfigPath -ConfigObject $config -BackupDirectory $BackupDirectory -DryRun:$DryRun
    return [PSCustomObject]@{
        Removed    = $removed
        Skipped    = $skipped
        Saved      = $saveResult.Saved
        BackupPath = $saveResult.BackupPath
        DryRun     = $DryRun.IsPresent
    }
}
