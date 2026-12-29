#Requires -Version 5.1
<#
.SYNOPSIS
    Menghapus konfigurasi MCP milik MalasKerja secara aman dari Antigravity CLI.
.DESCRIPTION
    - Memungkinkan pengguna memilih MCP tertentu atau semua MCP MalasKerja untuk dihapus.
    - Menghapus HANYA entri konfigurasi milik MalasKerja (qgis, excel, powerpoint, excel-files, powerpoint-files).
    - Mempertahankan seluruh konfigurasi MCP lain milik pengguna.
    - TIDAK menghapus file kerja pengguna (folder EXCEL/POWERPOINT).
    - TIDAK menghapus aplikasi desktop (QGIS, Excel, PowerPoint, Node.js, Git, uv, Antigravity CLI).
    - Membuat backup konfigurasi sebelum perubahan.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$WorkspacePath = "D:\MCP",

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [string]$QgisAppDataRoot,

    [Parameter(Mandatory = $false)]
    [ValidateSet("All", "qgis", "excel", "powerpoint", "excel-files", "powerpoint-files")]
    [string[]]$Servers,

    [Parameter(Mandatory = $false)]
    [switch]$RemoveQgisPlugin,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptsDir = Join-Path -Path $PSScriptRoot -ChildPath "scripts"
. (Join-Path -Path $scriptsDir -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

$wsCheck = Test-SafeWorkspacePath -Path $WorkspacePath
if (-not $wsCheck.IsValid) {
    throw $wsCheck.Reason
}
$WorkspacePath = $wsCheck.NormalizedPath

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Show-MalasKerjaBanner -Subtitle "Uninstall Aman MCP MalasKerja" -Compact

Write-Host " CATATAN KEAMANAN:" -ForegroundColor DarkYellow
Write-Host "  - Hanya entri MCP milik MalasKerja yang dihapus dari mcp_config.json." -ForegroundColor Gray
Write-Host "  - Konfigurasi MCP lain milik Anda TIDAK akan disentuh." -ForegroundColor Gray
Write-Host "  - File kerja di folder EXCEL & POWERPOINT TIDAK akan dihapus." -ForegroundColor Gray
Write-Host "  - Aplikasi desktop (QGIS, Excel, PowerPoint, dll.) TIDAK akan dihapus." -ForegroundColor Gray
Write-Host ""

$selectedServers = @()
if ($Servers -and $Servers.Count -gt 0) {
    if ($Servers -contains "All") {
        $selectedServers = $script:ManagedMcpServers
    }
    else {
        $selectedServers = $Servers
    }
}
else {
    Write-Host " Pilih MCP MalasKerja yang ingin dihapus dari konfigurasi:" -ForegroundColor Cyan
    Write-Host "  [1] Semua MCP MalasKerja (qgis, excel, powerpoint, excel-files, powerpoint-files)"
    Write-Host "  [2] QGIS MCP saja (qgis)"
    Write-Host "  [3] Excel MCP saja (excel)"
    Write-Host "  [4] PowerPoint MCP saja (powerpoint)"
    Write-Host "  [5] Filesystem MCP saja (excel-files, powerpoint-files)"
    Write-Host "  [0] Batal"
    Write-Host ""
    $choice = Read-Host "Pilih nomor"

    switch ($choice.Trim()) {
        "1" { $selectedServers = $script:ManagedMcpServers }
        "2" { $selectedServers = @("qgis") }
        "3" { $selectedServers = @("excel") }
        "4" { $selectedServers = @("powerpoint") }
        "5" { $selectedServers = @("excel-files", "powerpoint-files") }
        "0" {
            Write-MkLog -Level "INFO" -Message "Uninstall dibatalkan oleh pengguna."
            return [PSCustomObject]@{ Success = $false; Cancelled = $true }
        }
        default {
            Write-MkLog -Level "WARNING" -Message "Pilihan tidak valid ('$choice'). Uninstall dibatalkan."
            return [PSCustomObject]@{ Success = $false; Cancelled = $true }
        }
    }
}

Write-MkLog -Level "INFO" -Message "Entri target yang akan dihapus : $($selectedServers -join ', ')"
Write-MkLog -Level "INFO" -Message "File konfigurasi               : $ConfigPath"

if (-not (Confirm-MkAction -Prompt "Lanjutkan penghapusan entri MCP terpilih? (Backup otomatis dibuat sebelum perubahan)" -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Uninstall dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Cancelled = $true }
}

$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$removeResult = Remove-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -TargetServers $selectedServers `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

# Opsi terpisah untuk menghapus plugin qgis_mcp_plugin jika qgis dipilih
$pluginRemoved = $false
if ($selectedServers -contains "qgis") {
    $profileInfo = Get-QgisActiveProfile -QgisAppDataRoot $QgisAppDataRoot
    if ($profileInfo.PluginInstalled) {
        $shouldRemovePlugin = $RemoveQgisPlugin.IsPresent
        if (-not $shouldRemovePlugin -and -not $Force) {
            $shouldRemovePlugin = Confirm-MkAction -Prompt "Plugin QGIS MCP ditemukan di '$($profileInfo.PluginTargetDir)'. Hapus folder plugin juga? (Backup akan dibuat)"
        }

        if ($shouldRemovePlugin) {
            Backup-FileSafe -SourcePath $profileInfo.PluginTargetDir -BackupDirectory $backupDir -Prefix "uninstall-qgis_mcp_plugin" -DryRun:$DryRun | Out-Null
            if ($DryRun) {
                Write-MkLog -Level "DRYRUN" -Message "Akan menghapus folder plugin: $($profileInfo.PluginTargetDir)"
                $pluginRemoved = $true
            }
            else {
                Remove-Item -LiteralPath $profileInfo.PluginTargetDir -Recurse -Force
                Write-MkLog -Level "PASS" -Message "Plugin QGIS MCP dihapus dari profil '$($profileInfo.ProfileName)'."
                $pluginRemoved = $true
            }
        }
    }
}

Write-MkLog -Level "PASS" -Message "Proses uninstall selesai. File kerja pengguna dan aplikasi desktop tetap aman."

return [PSCustomObject]@{
    Success       = $true
    DryRun        = $DryRun.IsPresent
    Removed       = $removeResult.Removed
    Skipped       = $removeResult.Skipped
    BackupPath    = $removeResult.BackupPath
    PluginRemoved = $pluginRemoved
    ConfigPath    = $ConfigPath
}
