#Requires -Version 5.1
<#
.SYNOPSIS
    Installer utama interaktif & otomatis MalasKerja untuk Antigravity CLI di Windows.
.DESCRIPTION
    MALASKERJA - Biar MCP yang Kerja, Kamu Tinggal Pakai!
    Memasang dan mengonfigurasi QGIS MCP, Excel MCP, PowerPoint MCP, dan Filesystem MCP
    untuk Antigravity CLI di Windows 10/11 64-bit tanpa kewajiban Administrator.
.EXAMPLE
    .\install.ps1
    Menjalankan menu interaktif MalasKerja.
.EXAMPLE
    .\install.ps1 -DryRun
    Menjalankan menu dalam mode simulasi (dry-run) tanpa mengubah sistem.
.EXAMPLE
    .\install.ps1 -WorkspacePath "E:\WorkMCP" -Action All -DryRun -Force
    Menjalankan simulasi instalasi seluruh MCP ke workspace kustom.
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
    [ValidateSet("", "All", "QGIS", "Excel", "PowerPoint", "Filesystem", "Configure", "Check", "Update", "Uninstall")]
    [string]$Action = "",

    [Parameter(Mandatory = $false)]
    [switch]$SkipNetworkOperations,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = $PSScriptRoot
$scriptsDir = Join-Path -Path $repoRoot -ChildPath "scripts"
. (Join-Path -Path $scriptsDir -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

function Prompt-WorkspaceLocation {
    param(
        [string]$CurrentPath
    )

    Write-Host " Lokasi Workspace saat ini : $CurrentPath" -ForegroundColor Cyan
    $change = Confirm-MkAction -Prompt "Apakah Anda ingin mengganti lokasi workspace?"
    if (-not $change) {
        return $CurrentPath
    }

    while ($true) {
        $inputPath = Read-Host "Masukkan lokasi workspace baru (contoh: D:\MCP atau C:\Users\$env:USERNAME\MCP)"
        if ([string]::IsNullOrWhiteSpace($inputPath)) {
            return $CurrentPath
        }
        $check = Test-SafeWorkspacePath -Path $inputPath
        if ($check.IsValid) {
            return $check.NormalizedPath
        }
        Write-Host " [FAIL] $($check.Reason)" -ForegroundColor Red
    }
}

function Show-FinalReport {
    param(
        [string]$Title,
        [array]$Results,
        [string]$Workspace,
        [string]$Config,
        [bool]$IsDryRun
    )

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host " LAPORAN AKHIR: $Title" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host " Mode          : $(if ($IsDryRun) { 'DRY-RUN (Simulasi - tidak ada perubahan ditulis)' } else { 'AKTIF' })" -ForegroundColor DarkYellow
    Write-Host " Workspace     : $Workspace" -ForegroundColor Gray
    Write-Host " Config MCP    : $Config" -ForegroundColor Gray
    if (-not [string]::IsNullOrWhiteSpace($script:MkLogFilePath)) {
        Write-Host " File Log      : $($script:MkLogFilePath)" -ForegroundColor Gray
    }
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkCyan
    foreach ($r in $Results) {
        if ($null -eq $r) { continue }
        $comp = if ($r.PSObject.Properties["Component"]) { $r.Component } else { "Operasi" }
        $statusText = if ($r.PSObject.Properties["Cancelled"] -and $r.Cancelled) { "DIBATALKAN" }
                      elseif ($r.PSObject.Properties["Success"] -and $r.Success) { "BERHASIL" }
                      else { "GAGAL" }
        $color = switch ($statusText) {
            "BERHASIL"   { "Green" }
            "DIBATALKAN" { "Yellow" }
            default      { "Red" }
        }
        $reason = if ($r.PSObject.Properties["Reason"] -and $r.Reason) { " - $($r.Reason)" } else { "" }
        Write-Host ("  [{0,-10}] {1}{2}" -f $statusText, $comp, $reason) -ForegroundColor $color
    }
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host ""
}

function Invoke-MenuAction {
    param(
        [string]$ActionName,
        [string]$Workspace,
        [string]$Config,
        [string]$QgisAppData,
        [bool]$IsDryRun,
        [bool]$IsForce,
        [bool]$SkipNet
    )

    $wsCheck = Test-SafeWorkspacePath -Path $Workspace
    if (-not $wsCheck.IsValid) {
        throw $wsCheck.Reason
    }
    $Workspace = $wsCheck.NormalizedPath
    Initialize-MkLogging -WorkspacePath $Workspace -DryRun:$IsDryRun | Out-Null

    $depScript  = Join-Path -Path $scriptsDir -ChildPath "install-dependencies.ps1"
    $qgisScript = Join-Path -Path $scriptsDir -ChildPath "install-qgis-mcp.ps1"
    $xlsScript  = Join-Path -Path $scriptsDir -ChildPath "install-excel-mcp.ps1"
    $pptScript  = Join-Path -Path $scriptsDir -ChildPath "install-powerpoint-mcp.ps1"
    $fsScript   = Join-Path -Path $scriptsDir -ChildPath "install-filesystem-mcp.ps1"
    $cfgScript  = Join-Path -Path $repoRoot   -ChildPath "configure-mcp.ps1"
    $chkScript  = Join-Path -Path $repoRoot   -ChildPath "check-mcp.ps1"
    $updScript  = Join-Path -Path $repoRoot   -ChildPath "update.ps1"
    $uniScript  = Join-Path -Path $repoRoot   -ChildPath "uninstall.ps1"

    $commonQgis = @{
        WorkspacePath = $Workspace
        ConfigPath    = $Config
        DryRun        = $IsDryRun
        Force         = $IsForce
    }
    if (-not [string]::IsNullOrWhiteSpace($QgisAppData)) {
        $commonQgis["QgisAppDataRoot"] = $QgisAppData
    }
    if ($SkipNet) {
        $commonQgis["SkipGitClone"] = $true
        $commonQgis["SkipUvSync"] = $true
    }

    $commonNode = @{
        WorkspacePath = $Workspace
        ConfigPath    = $Config
        DryRun        = $IsDryRun
        Force         = $IsForce
    }
    if ($SkipNet) {
        $commonNode["SkipPackageVerify"] = $true
    }

    switch ($ActionName) {
        "All" {
            Write-MkLog -Level "STEP" -Message "Menjalankan Instalasi Semua MCP (QGIS, Excel, PowerPoint, Filesystem)..."
            if (-not (Confirm-MkAction -Prompt "Mulai instalasi seluruh MCP MalasKerja ke workspace '$Workspace'?" -DefaultYes -Force:$IsForce)) {
                Write-MkLog -Level "WARNING" -Message "Instalasi Semua MCP dibatalkan oleh pengguna."
                return
            }

            # 1. Audit & tawarkan instalasi dependensi
            & $depScript -WorkspacePath $Workspace -OfferInstall:(-not $IsForce) -DryRun:$IsDryRun -Force:$IsForce | Out-Null

            # 2. Buat struktur workspace
            Initialize-MkWorkspace -WorkspacePath $Workspace -DryRun:$IsDryRun | Out-Null

            # 3. Pasang setiap MCP secara berurutan (Force diteruskan karena pengguna sudah menyetujui paket penuh)
            $allQgis = $commonQgis.Clone(); $allQgis["Force"] = $true
            $allNode = $commonNode.Clone(); $allNode["Force"] = $true

            $results = @()
            $results += (& $qgisScript @allQgis)
            $results += (& $xlsScript @allNode)
            $results += (& $pptScript @allNode)
            $results += (& $fsScript @allNode)

            # 4. Validasi akhir
            $chkParams = @{ WorkspacePath = $Workspace; ConfigPath = $Config }
            if (-not [string]::IsNullOrWhiteSpace($QgisAppData)) { $chkParams["QgisAppDataRoot"] = $QgisAppData }
            & $chkScript @chkParams | Out-Null

            Show-FinalReport -Title "Instalasi Semua MCP" -Results $results -Workspace $Workspace -Config $Config -IsDryRun $IsDryRun
            return $results
        }
        "QGIS" {
            $res = & $qgisScript @commonQgis
            Show-FinalReport -Title "Instalasi QGIS MCP" -Results @($res) -Workspace $Workspace -Config $Config -IsDryRun $IsDryRun
            return $res
        }
        "Excel" {
            $res = & $xlsScript @commonNode
            Show-FinalReport -Title "Instalasi Excel MCP" -Results @($res) -Workspace $Workspace -Config $Config -IsDryRun $IsDryRun
            return $res
        }
        "PowerPoint" {
            $res = & $pptScript @commonNode
            Show-FinalReport -Title "Instalasi PowerPoint MCP" -Results @($res) -Workspace $Workspace -Config $Config -IsDryRun $IsDryRun
            return $res
        }
        "Filesystem" {
            $res = & $fsScript @commonNode
            Show-FinalReport -Title "Instalasi Filesystem MCP" -Results @($res) -Workspace $Workspace -Config $Config -IsDryRun $IsDryRun
            return $res
        }
        "Configure" {
            return (& $cfgScript -WorkspacePath $Workspace -ConfigPath $Config -DryRun:$IsDryRun -Force:$IsForce)
        }
        "Check" {
            $chkParams = @{ WorkspacePath = $Workspace; ConfigPath = $Config }
            if (-not [string]::IsNullOrWhiteSpace($QgisAppData)) { $chkParams["QgisAppDataRoot"] = $QgisAppData }
            return (& $chkScript @chkParams)
        }
        "Update" {
            $updParams = @{
                WorkspacePath     = $Workspace
                ConfigPath        = $Config
                SkipNetworkChecks = $SkipNet
                DryRun            = $IsDryRun
                Force             = $IsForce
            }
            if (-not [string]::IsNullOrWhiteSpace($QgisAppData)) { $updParams["QgisAppDataRoot"] = $QgisAppData }
            return (& $updScript @updParams)
        }
        "Uninstall" {
            $uniParams = @{
                WorkspacePath = $Workspace
                ConfigPath    = $Config
                DryRun        = $IsDryRun
                Force         = $IsForce
            }
            if (-not [string]::IsNullOrWhiteSpace($QgisAppData)) { $uniParams["QgisAppDataRoot"] = $QgisAppData }
            if ($IsForce) { $uniParams["Servers"] = @("All") }
            return (& $uniScript @uniParams)
        }
    }
}

function Show-InteractiveMenu {
    param(
        [string]$Workspace,
        [string]$Config,
        [bool]$IsDryRun
    )

    Write-Host ""
    Write-Host "    +-------+" -ForegroundColor DarkCyan
    Write-Host "    | [o_o] |  MALASKERJA v$($script:MalasKerjaVersion)" -ForegroundColor Cyan
    Write-Host "    | /|_|\ |" -ForegroundColor DarkYellow
    Write-Host "    +-------+" -ForegroundColor DarkCyan
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "          MALASKERJA INSTALLER" -ForegroundColor Cyan
    Write-Host "     Biar MCP yang Kerja, Kamu Tinggal Pakai!" -ForegroundColor DarkYellow
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host ""
    Write-Host " Workspace : $Workspace" -ForegroundColor Gray
    Write-Host " Config    : $Config" -ForegroundColor Gray
    if ($IsDryRun) {
        Write-Host " Mode      : DRY-RUN (Simulasi)" -ForegroundColor DarkYellow
    }
    Write-Host ""
    Write-Host "[1] Instal Semua MCP" -ForegroundColor White
    Write-Host "[2] Instal QGIS MCP" -ForegroundColor White
    Write-Host "[3] Instal Excel MCP" -ForegroundColor White
    Write-Host "[4] Instal PowerPoint MCP" -ForegroundColor White
    Write-Host "[5] Instal Filesystem MCP" -ForegroundColor White
    Write-Host "[6] Perbaiki Konfigurasi MCP" -ForegroundColor White
    Write-Host "[7] Periksa Instalasi" -ForegroundColor White
    Write-Host "[8] Update MCP" -ForegroundColor White
    Write-Host "[9] Uninstall MCP" -ForegroundColor White
    Write-Host "[0] Keluar" -ForegroundColor Gray
    Write-Host ""
}

# Validasi awal workspace
$wsInitCheck = Test-SafeWorkspacePath -Path $WorkspacePath
if (-not $wsInitCheck.IsValid) {
    throw $wsInitCheck.Reason
}
$WorkspacePath = $wsInitCheck.NormalizedPath

# Mode Non-Interaktif (jika -Action diberikan)
if (-not [string]::IsNullOrWhiteSpace($Action)) {
    Show-MalasKerjaBanner
    $actionResult = Invoke-MenuAction `
        -ActionName $Action `
        -Workspace $WorkspacePath `
        -Config $ConfigPath `
        -QgisAppData $QgisAppDataRoot `
        -IsDryRun $DryRun.IsPresent `
        -IsForce $Force.IsPresent `
        -SkipNet $SkipNetworkOperations.IsPresent
    return $actionResult
}

# Mode Interaktif
Show-MalasKerjaBanner

# Cek apakah drive workspace default ada; tawarkan mengganti lokasi workspace di awal
$defaultDrive = [System.IO.Path]::GetPathRoot($WorkspacePath)
if (-not [string]::IsNullOrWhiteSpace($defaultDrive) -and -not (Test-Path -LiteralPath $defaultDrive)) {
    Write-Host " [WARNING] Drive '$defaultDrive' tidak ditemukan pada komputer ini." -ForegroundColor Yellow
    $fallbackWs = Join-Path -Path $env:USERPROFILE -ChildPath "MCP"
    Write-Host "           Disarankan menggunakan: $fallbackWs" -ForegroundColor Yellow
    $WorkspacePath = $fallbackWs
}

$WorkspacePath = Prompt-WorkspaceLocation -CurrentPath $WorkspacePath

$keepRunning = $true
while ($keepRunning) {
    Show-InteractiveMenu -Workspace $WorkspacePath -Config $ConfigPath -IsDryRun $DryRun.IsPresent
    $selection = Read-Host "Pilih menu"

    try {
        switch ($selection.Trim()) {
            "1" { Invoke-MenuAction -ActionName "All"        -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "2" { Invoke-MenuAction -ActionName "QGIS"       -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "3" { Invoke-MenuAction -ActionName "Excel"      -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "4" { Invoke-MenuAction -ActionName "PowerPoint" -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "5" { Invoke-MenuAction -ActionName "Filesystem" -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "6" { Invoke-MenuAction -ActionName "Configure"  -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "7" { Invoke-MenuAction -ActionName "Check"      -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "8" { Invoke-MenuAction -ActionName "Update"     -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "9" { Invoke-MenuAction -ActionName "Uninstall"  -Workspace $WorkspacePath -Config $ConfigPath -QgisAppData $QgisAppDataRoot -IsDryRun $DryRun.IsPresent -IsForce $Force.IsPresent -SkipNet $SkipNetworkOperations.IsPresent | Out-Null }
            "0" {
                Write-Host ""
                Write-Host "Terima kasih telah menggunakan MALASKERJA!" -ForegroundColor Cyan
                Write-Host "Biar MCP yang Kerja, Kamu Tinggal Pakai!" -ForegroundColor DarkYellow
                Write-Host ""
                $keepRunning = $false
            }
            default {
                Write-Host "Pilihan '$selection' tidak dikenal. Masukkan angka 0 sampai 9." -ForegroundColor Yellow
            }
        }
    }
    catch {
        Write-MkLog -Level "FAIL" -Message "Terjadi kesalahan saat menjalankan menu '$selection': $($_.Exception.Message)"
    }

    if ($keepRunning) {
        Write-Host ""
        $null = Read-Host "Tekan Enter untuk kembali ke menu utama"
    }
}
