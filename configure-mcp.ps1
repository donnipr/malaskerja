#Requires -Version 5.1
<#
.SYNOPSIS
    Mengonfigurasi atau memperbaiki file mcp_config.json Antigravity CLI untuk MalasKerja.
.DESCRIPTION
    Menggunakan JSON parser PowerShell untuk menggabungkan (merge) konfigurasi MCP MalasKerja
    secara dinamis (berdasarkan username Windows, lokasi uv, lokasi source QGIS MCP, dan lokasi workspace)
    ke dalam %USERPROFILE%\.gemini\config\mcp_config.json tanpa menghapus atau merusak MCP lain milik pengguna.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$WorkspacePath = "D:\MCP",

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [ValidateSet("qgis", "excel", "powerpoint", "excel-files", "powerpoint-files")]
    [string[]]$Servers = @("qgis", "excel", "powerpoint", "excel-files", "powerpoint-files"),

    [Parameter(Mandatory = $false)]
    [string]$UvPath,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

. (Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath "scripts") -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

$wsCheck = Test-SafeWorkspacePath -Path $WorkspacePath
if (-not $wsCheck.IsValid) {
    throw $wsCheck.Reason
}
$WorkspacePath = $wsCheck.NormalizedPath

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Show-MalasKerjaBanner -Subtitle "Konfigurasi & Perbaikan mcp_config.json Antigravity CLI" -Compact

Write-MkLog -Level "INFO" -Message "Pengguna Windows   : $env:USERNAME"
Write-MkLog -Level "INFO" -Message "Workspace MCP      : $WorkspacePath"
Write-MkLog -Level "INFO" -Message "File konfigurasi   : $ConfigPath"
Write-MkLog -Level "INFO" -Message "Server target      : $($Servers -join ', ')"

# Periksa jika file konfigurasi yang ada rusak (corrupt JSON)
if (Test-Path -LiteralPath $ConfigPath) {
    $validCheck = Test-JsonFileValid -Path $ConfigPath
    if (-not $validCheck.IsValid) {
        Write-MkLog -Level "WARNING" -Message "File konfigurasi lama tidak valid JSON: $($validCheck.Error)"
        if (-not (Confirm-MkAction -Prompt "Buat backup file yang rusak dan bangun ulang mcp_config.json yang valid?" -Force:$Force)) {
            Write-MkLog -Level "WARNING" -Message "Perbaikan konfigurasi dibatalkan oleh pengguna."
            return [PSCustomObject]@{ Success = $false; Cancelled = $true }
        }
        $backupDirErr = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
        Backup-FileSafe -SourcePath $ConfigPath -BackupDirectory $backupDirErr -Prefix "mcp_config_corrupt" -DryRun:$DryRun | Out-Null
        if (-not $DryRun) {
            Write-Utf8NoBomFile -Path $ConfigPath -Content "{`"mcpServers`":{}}"
        }
    }
}

if (-not (Confirm-MkAction -Prompt "Terapkan konfigurasi MCP MalasKerja ke '$ConfigPath'? (Backup otomatis dibuat, MCP lain tetap aman)" -DefaultYes -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Konfigurasi dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Cancelled = $true }
}

Initialize-MkWorkspace -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$result = Merge-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -WorkspacePath $WorkspacePath `
    -TargetServers $Servers `
    -UvPath $UvPath `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

if ($DryRun) {
    Write-Host ""
    Write-Host "--- Pratinjau JSON (Mode Dry-Run) ---" -ForegroundColor DarkYellow
    Write-Host $result.Json -ForegroundColor Gray
    Write-Host "-------------------------------------" -ForegroundColor DarkYellow
}
else {
    Write-MkLog -Level "PASS" -Message "Konfigurasi selesai. Jalankan 'agy' dan ketik '/mcp' untuk memverifikasi koneksi."
}

return [PSCustomObject]@{
    Success    = $true
    DryRun     = $DryRun.IsPresent
    ConfigPath = $ConfigPath
    BackupPath = $result.BackupPath
    Servers    = $Servers
}
