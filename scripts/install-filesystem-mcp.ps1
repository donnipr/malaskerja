#Requires -Version 5.1
<#
.SYNOPSIS
    Installer Filesystem MCP (@modelcontextprotocol/server-filesystem) untuk MalasKerja.
.DESCRIPTION
    Mengonfigurasi dua server Filesystem MCP terpisah pada Antigravity CLI:
    - 'excel-files'     : akses dibatasi HANYA pada <Workspace>\EXCEL
    - 'powerpoint-files': akses dibatasi HANYA pada <Workspace>\POWERPOINT
    Mencegah pemberian akses ke root drive atau folder sistem Windows.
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

if (-not (Test-AllowedNpmPackage -PackageSpec $script:FilesystemMcpPackage)) {
    throw "Nama paket Filesystem MCP tidak valid: $($script:FilesystemMcpPackage)"
}

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Write-MkLog -Level "STEP" -Message "=== Memulai Instalasi Filesystem MCP ($($script:FilesystemMcpPackage)) ==="

$nodeInfo = Find-NodeJs
$npmInfo = Find-Npm

if (-not $nodeInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "Node.js tidak ditemukan. Filesystem MCP memerlukan Node.js dan npx."
    return [PSCustomObject]@{ Success = $false; Component = "Filesystem MCP"; Reason = "Node.js tidak ditemukan" }
}
if (-not $npmInfo.Found -or -not $npmInfo.HasNpx) {
    Write-MkLog -Level "FAIL" -Message "npm/npx tidak ditemukan."
    return [PSCustomObject]@{ Success = $false; Component = "Filesystem MCP"; Reason = "npm/npx tidak ditemukan" }
}

$excelDir = Join-Path -Path $WorkspacePath -ChildPath "EXCEL"
$pptDir = Join-Path -Path $WorkspacePath -ChildPath "POWERPOINT"

Write-MkLog -Level "INFO" -Message "Cakupan akses 'excel-files'      : $excelDir"
Write-MkLog -Level "INFO" -Message "Cakupan akses 'powerpoint-files' : $pptDir"

if (-not (Confirm-MkAction -Prompt "Lanjutkan konfigurasi Filesystem MCP (terbatas pada folder EXCEL dan POWERPOINT)?" -DefaultYes -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Instalasi Filesystem MCP dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Component = "Filesystem MCP"; Cancelled = $true }
}

# 1. Buat struktur workspace
Initialize-MkWorkspace -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

# 2. Verifikasi paket di npm registry
$latestVersion = $null
if (-not $SkipPackageVerify) {
    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan memeriksa ketersediaan paket '$($script:FilesystemMcpPackage)' di npm registry."
    }
    else {
        Write-MkLog -Level "STEP" -Message "Memverifikasi ketersediaan paket $($script:FilesystemMcpPackage) di npm registry..."
        try {
            $verOut = & $npmInfo.Path view $script:FilesystemMcpPackage version 2>&1 | Select-Object -First 1
            if ($LASTEXITCODE -eq 0 -and $verOut) {
                $latestVersion = $verOut.ToString().Trim()
                Write-MkLog -Level "PASS" -Message "Paket terverifikasi di npm registry: $($script:FilesystemMcpPackage)@$latestVersion"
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

# 3. Simpan konfigurasi dua server terpisah: excel-files dan powerpoint-files
$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$mergeResult = Merge-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -WorkspacePath $WorkspacePath `
    -TargetServers @("excel-files", "powerpoint-files") `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

Write-MkLog -Level "PASS" -Message "Konfigurasi Filesystem MCP selesai (excel-files & powerpoint-files)."

return [PSCustomObject]@{
    Success         = $true
    Component       = "Filesystem MCP"
    DryRun          = $DryRun.IsPresent
    Package         = $script:FilesystemMcpPackage
    RegistryVersion = $latestVersion
    ExcelDir        = $excelDir
    PowerPointDir   = $pptDir
    ConfigPath      = $ConfigPath
    BackupPath      = $mergeResult.BackupPath
}
