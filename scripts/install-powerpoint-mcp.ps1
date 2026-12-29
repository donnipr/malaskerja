#Requires -Version 5.1
<#
.SYNOPSIS
    Installer PowerPoint MCP (@sbroenne/mcp-server-powerpoint@0.3.5) untuk MalasKerja.
.DESCRIPTION
    Memvalidasi Windows x64, Node.js x64, npm/npx, dan Microsoft PowerPoint Desktop (COM Automation),
    membuat struktur workspace POWERPOINT, memverifikasi paket versi terpin 0.3.5,
    dan mengonfigurasi entri 'powerpoint' di Antigravity CLI (mcp_config.json)
    tanpa memerlukan instalasi .NET SDK secara terpisah.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$WorkspacePath = "D:\MCP",

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [switch]$SkipPackageVerify,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

. (Join-Path -Path $PSScriptRoot -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

$wsCheck = Test-SafeWorkspacePath -Path $WorkspacePath
if (-not $wsCheck.IsValid) {
    throw $wsCheck.Reason
}
$WorkspacePath = $wsCheck.NormalizedPath

if (-not (Test-AllowedNpmPackage -PackageSpec $script:PowerPointMcpPackage)) {
    throw "Nama paket PowerPoint MCP tidak valid: $($script:PowerPointMcpPackage)"
}

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Write-MkLog -Level "STEP" -Message "=== Memulai Instalasi PowerPoint MCP ($($script:PowerPointMcpPackage)) ==="

$sysInfo = Get-WindowsSystemInfo
$nodeInfo = Find-NodeJs
$npmInfo = Find-Npm
$pptInfo = Find-PowerPointDesktop

# Validasi Windows x64
if (-not $sysInfo.Is64BitOS) {
    Write-MkLog -Level "FAIL" -Message "PowerPoint MCP memerlukan Windows 64-bit (x64)."
    return [PSCustomObject]@{ Success = $false; Component = "PowerPoint MCP"; Reason = "OS bukan 64-bit" }
}
else {
    Write-MkLog -Level "PASS" -Message "Sistem operasi 64-bit terverifikasi: $($sysInfo.Caption)"
}

# Validasi Node.js x64
if (-not $nodeInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "Node.js x64 tidak ditemukan. PowerPoint MCP via npx memerlukan Node.js x64."
    return [PSCustomObject]@{ Success = $false; Component = "PowerPoint MCP"; Reason = "Node.js tidak ditemukan" }
}
elseif (-not $nodeInfo.IsX64) {
    Write-MkLog -Level "FAIL" -Message "Arsitektur Node.js terdeteksi '$($nodeInfo.Architecture)'. PowerPoint MCP memerlukan Node.js x64."
    return [PSCustomObject]@{ Success = $false; Component = "PowerPoint MCP"; Reason = "Node.js bukan x64" }
}
else {
    Write-MkLog -Level "PASS" -Message "Node.js x64 terverifikasi: $($nodeInfo.Version) ($($nodeInfo.Architecture))"
}

if (-not $npmInfo.Found -or -not $npmInfo.HasNpx) {
    Write-MkLog -Level "FAIL" -Message "npm/npx tidak ditemukan."
    return [PSCustomObject]@{ Success = $false; Component = "PowerPoint MCP"; Reason = "npm/npx tidak ditemukan" }
}

# Validasi Microsoft PowerPoint Desktop
if ($pptInfo.Found) {
    Write-MkLog -Level "PASS" -Message "Microsoft PowerPoint Desktop terdeteksi (COM=$($pptInfo.ComRegistered)). Jalur npm tidak memerlukan .NET SDK terpisah."
}
else {
    Write-MkLog -Level "WARNING" -Message "Microsoft PowerPoint Desktop tidak terdeteksi. PowerPoint MCP memerlukan PowerPoint Desktop (COM Automation) agar dapat berfungsi."
}

if (-not (Confirm-MkAction -Prompt "Lanjutkan instalasi & konfigurasi PowerPoint MCP ($($script:PowerPointMcpPackage)) ke workspace '$WorkspacePath'?" -DefaultYes -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Instalasi PowerPoint MCP dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Component = "PowerPoint MCP"; Cancelled = $true }
}

# 1. Buat struktur workspace
Initialize-MkWorkspace -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

# 2. Verifikasi paket terpin di npm registry
$verifiedVersion = $null
if (-not $SkipPackageVerify) {
    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan memeriksa ketersediaan paket '$($script:PowerPointMcpPackage)' di npm registry."
    }
    else {
        Write-MkLog -Level "STEP" -Message "Memverifikasi ketersediaan paket $($script:PowerPointMcpPackage) di npm registry..."
        try {
            $verOut = & $npmInfo.Path view $script:PowerPointMcpPackage version 2>&1 | Select-Object -First 1
            if ($LASTEXITCODE -eq 0 -and $verOut) {
                $verifiedVersion = $verOut.ToString().Trim()
                Write-MkLog -Level "PASS" -Message "Paket terpin terverifikasi di npm registry: $($script:PowerPointMcpPackageName)@$verifiedVersion"
            }
            else {
                Write-MkLog -Level "WARNING" -Message "Tidak dapat memeriksa registry npm saat ini (mungkin offline). Konfigurasi tetap dilanjutkan."
            }
        }
        catch {
            Write-MkLog -Level "WARNING" -Message "Pengecekan registry npm dilewati: $($_.Exception.Message)"
        }
    }
}

# 3. Simpan konfigurasi ke mcp_config.json
$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$mergeResult = Merge-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -WorkspacePath $WorkspacePath `
    -TargetServers @("powerpoint") `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

Write-MkLog -Level "PASS" -Message "Konfigurasi PowerPoint MCP selesai (versi dipin ke $($script:PowerPointMcpPinnedVersion) untuk stabilitas)."

return [PSCustomObject]@{
    Success         = $true
    Component       = "PowerPoint MCP"
    DryRun          = $DryRun.IsPresent
    Package         = $script:PowerPointMcpPackage
    RegistryVersion = $verifiedVersion
    ConfigPath      = $ConfigPath
    BackupPath      = $mergeResult.BackupPath
}
