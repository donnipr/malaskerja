#Requires -Version 5.1
<#
.SYNOPSIS
    Installer Excel MCP (@negokaz/excel-mcp-server) untuk MalasKerja.
.DESCRIPTION
    Memeriksa Node.js LTS x64, npm/npx, dan Microsoft Excel Desktop, membuat struktur workspace EXCEL,
    memverifikasi akses paket npm (opsional pre-cache), dan mengonfigurasi entri 'excel' pada
    Antigravity CLI (mcp_config.json) dengan EXCEL_MCP_PAGING_CELLS_LIMIT=4000.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$WorkspacePath = "D:\MCP",

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [string]$PagingCellsLimit = "4000",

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

if (-not (Test-AllowedNpmPackage -PackageSpec $script:ExcelMcpPackage)) {
    throw "Nama paket Excel MCP tidak valid: $($script:ExcelMcpPackage)"
}

if ($PagingCellsLimit -notmatch '^\d+$' -or [int]$PagingCellsLimit -lt 100) {
    throw "Nilai PagingCellsLimit harus angka bulat >= 100 (diterima: '$PagingCellsLimit')."
}

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Write-MkLog -Level "STEP" -Message "=== Memulai Instalasi Excel MCP ($($script:ExcelMcpPackage)) ==="

$nodeInfo = Find-NodeJs
$npmInfo = Find-Npm
$excelInfo = Find-ExcelDesktop

if (-not $nodeInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "Node.js tidak ditemukan. Excel MCP memerlukan Node.js 20+ (LTS x64)."
    return [PSCustomObject]@{ Success = $false; Component = "Excel MCP"; Reason = "Node.js tidak ditemukan" }
}
elseif ($nodeInfo.MajorVersion -lt 20) {
    Write-MkLog -Level "WARNING" -Message "Node.js $($nodeInfo.Version) terdeteksi. Disarankan Node.js 20+ LTS x64 untuk @negokaz/excel-mcp-server."
}
else {
    Write-MkLog -Level "PASS" -Message "Node.js ditemukan: $($nodeInfo.Version) ($($nodeInfo.Architecture))"
}

if (-not $npmInfo.Found -or -not $npmInfo.HasNpx) {
    Write-MkLog -Level "FAIL" -Message "npm/npx tidak ditemukan."
    return [PSCustomObject]@{ Success = $false; Component = "Excel MCP"; Reason = "npm/npx tidak ditemukan" }
}

if ($excelInfo.Found) {
    Write-MkLog -Level "PASS" -Message "Microsoft Excel Desktop terdeteksi (fitur Live Editing & Screen Capture didukung)."
}
else {
    Write-MkLog -Level "WARNING" -Message "Microsoft Excel Desktop tidak terdeteksi. Operasi file .xlsx tetap berjalan, namun Live Editing & Screen Capture tidak tersedia."
}

if (-not (Confirm-MkAction -Prompt "Lanjutkan instalasi & konfigurasi Excel MCP ke workspace '$WorkspacePath'?" -DefaultYes -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Instalasi Excel MCP dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Component = "Excel MCP"; Cancelled = $true }
}

# 1. Buat struktur workspace
Initialize-MkWorkspace -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

# 2. Verifikasi paket di npm registry (tanpa menginstal global)
$latestVersion = $null
if (-not $SkipPackageVerify) {
    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan memeriksa ketersediaan paket '$($script:ExcelMcpPackage)' di npm registry."
    }
    else {
        Write-MkLog -Level "STEP" -Message "Memverifikasi ketersediaan paket $($script:ExcelMcpPackage) di npm registry..."
        try {
            $verOut = & $npmInfo.Path view $script:ExcelMcpPackage version 2>&1 | Select-Object -First 1
            if ($LASTEXITCODE -eq 0 -and $verOut) {
                $latestVersion = $verOut.ToString().Trim()
                Write-MkLog -Level "PASS" -Message "Paket terverifikasi di npm registry: $($script:ExcelMcpPackage)@$latestVersion"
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

# 3. Simpan konfigurasi ke mcp_config.json (dengan EXCEL_MCP_PAGING_CELLS_LIMIT)
$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$saveResult = Merge-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -WorkspacePath $WorkspacePath `
    -TargetServers @("excel") `
    -ExcelPagingCellsLimit $PagingCellsLimit `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

Write-MkLog -Level "PASS" -Message "Konfigurasi Excel MCP selesai (EXCEL_MCP_PAGING_CELLS_LIMIT=$PagingCellsLimit)."

return [PSCustomObject]@{
    Success        = $true
    Component      = "Excel MCP"
    DryRun         = $DryRun.IsPresent
    Package        = $script:ExcelMcpPackage
    RegistryVersion = $latestVersion
    ConfigPath     = $ConfigPath
    BackupPath     = $saveResult.BackupPath
}
