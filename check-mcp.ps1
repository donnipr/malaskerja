#Requires -Version 5.1
<#
.SYNOPSIS
    Alat diagnostik MalasKerja untuk memeriksa instalasi dan status koneksi MCP.
.DESCRIPTION
    Menampilkan status PASS, WARNING, dan FAIL untuk:
    Antigravity CLI, Node.js & npm, Arsitektur Node.js, Git, uv, QGIS Desktop,
    Source QGIS MCP, Plugin QGIS MCP, Excel Desktop, PowerPoint Desktop,
    Validitas JSON, Kelengkapan entri MCP, Akses folder workspace,
    serta membedakan MCP yang sudah TERKONFIGURASI dan BENAR-BENAR TERHUBUNG.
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
    [int]$QgisPort = 9876,

    [Parameter(Mandatory = $false)]
    [switch]$AsObject
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptsDir = Join-Path -Path $PSScriptRoot -ChildPath "scripts"
. (Join-Path -Path $scriptsDir -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

if (-not $AsObject) {
    Show-MalasKerjaBanner -Subtitle "Diagnostik Instalasi & Status Koneksi MCP" -Compact
    Write-Host " Workspace : $WorkspacePath" -ForegroundColor Gray
    Write-Host " Config    : $ConfigPath" -ForegroundColor Gray
}

$validateScript = Join-Path -Path $scriptsDir -ChildPath "validate-installation.ps1"
$validateParams = @{
    WorkspacePath = $WorkspacePath
    ConfigPath    = $ConfigPath
    QgisPort      = $QgisPort
    ReturnObject  = $AsObject.IsPresent
}
if (-not [string]::IsNullOrWhiteSpace($QgisAppDataRoot)) {
    $validateParams["QgisAppDataRoot"] = $QgisAppDataRoot
}

$report = & $validateScript @validateParams

if ($AsObject) {
    return $report
}

if ($report.FailCount -gt 0) {
    $global:LASTEXITCODE = 1
}
else {
    $global:LASTEXITCODE = 0
}
return $report
