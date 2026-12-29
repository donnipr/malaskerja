#Requires -Version 5.1
<#
.SYNOPSIS
    Pemeriksa dan installer dependensi lingkungan untuk MalasKerja.
.DESCRIPTION
    Memeriksa Windows 10/11 64-bit, Antigravity CLI, Node.js LTS x64, npm, Git, uv,
    QGIS Desktop, Microsoft Excel Desktop, dan Microsoft PowerPoint Desktop.
    Menawarkan instalasi otomatis untuk dependensi yang belum tersedia dengan persetujuan pengguna.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$WorkspacePath = "D:\MCP",

    [Parameter(Mandatory = $false)]
    [switch]$OfferInstall,

    [Parameter(Mandatory = $false)]
    [switch]$DryRun,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

. (Join-Path -Path $PSScriptRoot -ChildPath "common.ps1")

function Invoke-WingetInstall {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageId,

        [Parameter(Mandatory = $true)]
        [string]$DisplayName,

        [Parameter(Mandatory = $false)]
        [string[]]$ExtraArgs = @(),

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    $winget = Get-Command -Name "winget" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $winget) {
        Write-MkLog -Level "WARNING" -Message "winget tidak ditemukan. Silakan instal $DisplayName secara manual."
        return $false
    }

    $argsList = @(
        "install",
        "--id", $PackageId,
        "--exact",
        "--source", "winget",
        "--accept-package-agreements",
        "--accept-source-agreements"
    ) + $ExtraArgs

    if ($DryRun) {
        Write-MkLog -Level "DRYRUN" -Message "Akan menjalankan: winget $($argsList -join ' ')"
        return $true
    }

    Write-MkLog -Level "STEP" -Message "Menginstal $DisplayName menggunakan winget ($PackageId)..."
    & $winget.Source @argsList
    if ($LASTEXITCODE -eq 0) {
        Write-MkLog -Level "PASS" -Message "$DisplayName berhasil diinstal."
        return $true
    }

    Write-MkLog -Level "WARNING" -Message "Instalasi $DisplayName via winget selesai dengan kode keluar $LASTEXITCODE."
    return $false
}

function Invoke-UvInstall {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    # Prioritaskan winget agar tidak perlu mengeksekusi remote script tanpa audit; fallback instruksi resmi Astral
    $winget = Get-Command -Name "winget" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($winget) {
        return (Invoke-WingetInstall -PackageId "astral-sh.uv" -DisplayName "uv (Astral)" -ExtraArgs @("--scope", "user") -DryRun:$DryRun)
    }

    Write-MkLog -Level "WARNING" -Message "winget tidak tersedia untuk memasang uv secara otomatis."
    Write-MkLog -Level "INFO" -Message "Instal uv secara manual dari sumber resmi: https://docs.astral.sh/uv/getting-started/installation/"
    return $false
}

function Get-EnvironmentAudit {
    [CmdletBinding()]
    param()

    return [PSCustomObject]@{
        System      = Get-WindowsSystemInfo
        Antigravity = Find-AntigravityCli
        Node        = Find-NodeJs
        Npm         = Find-Npm
        Git         = Find-Git
        Uv          = Find-Uv
        Qgis        = Find-QgisDesktop
        Excel       = Find-ExcelDesktop
        PowerPoint  = Find-PowerPointDesktop
    }
}

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Write-MkLog -Level "STEP" -Message "Memeriksa lingkungan sistem dan dependensi MalasKerja..."
$audit = Get-EnvironmentAudit

# 1. Windows OS & Arsitektur
if ($audit.System.IsSupportedWindows) {
    Write-MkLog -Level "PASS" -Message "Sistem Operasi: $($audit.System.Caption) (Build $($audit.System.Build), 64-bit) | PowerShell $($audit.System.PowerShellVersion)"
}
else {
    Write-MkLog -Level "FAIL" -Message "Sistem Operasi tidak memenuhi syarat Windows 10/11 64-bit: $($audit.System.Caption) (64-bit=$($audit.System.Is64BitOS))"
}

if ($audit.System.IsAdministrator) {
    Write-MkLog -Level "WARNING" -Message "Anda menjalankan terminal sebagai Administrator. Disarankan menjalankan dengan akun pengguna biasa agar profil Antigravity & QGIS sesuai."
}
else {
    Write-MkLog -Level "INFO" -Message "Akun pengguna aktif: $($audit.System.UserName) (mode standar, tanpa kewajiban Administrator)."
}

# 2. Antigravity CLI
if ($audit.Antigravity.Found) {
    Write-MkLog -Level "PASS" -Message "Antigravity CLI ditemukan: $($audit.Antigravity.Path) ($($audit.Antigravity.Version))"
}
else {
    Write-MkLog -Level "WARNING" -Message "Antigravity CLI (agy) tidak ditemukan di PATH. Konfigurasi tetap dapat dibuat, namun pasang Antigravity CLI dari https://antigravity.google untuk menjalankan MCP."
}

# 3. Node.js & npm
if ($audit.Node.Found) {
    if ($audit.Node.IsX64 -and $audit.Node.MajorVersion -ge 20) {
        Write-MkLog -Level "PASS" -Message "Node.js ditemukan: $($audit.Node.Version) ($($audit.Node.Architecture)) di $($audit.Node.Path)"
    }
    elseif (-not $audit.Node.IsX64) {
        Write-MkLog -Level "FAIL" -Message "Node.js terdeteksi arsitektur '$($audit.Node.Architecture)', bukan x64. PowerPoint MCP memerlukan Node.js x64."
    }
    else {
        Write-MkLog -Level "WARNING" -Message "Node.js $($audit.Node.Version) terdeteksi. Disarankan Node.js LTS 20+ x64 untuk Excel MCP dan PowerPoint MCP."
    }
}
else {
    Write-MkLog -Level "FAIL" -Message "Node.js LTS x64 tidak ditemukan."
    if ($OfferInstall) {
        if (Confirm-MkAction -Prompt "Apakah Anda ingin menginstal Node.js LTS x64 sekarang menggunakan winget?" -Force:$Force) {
            Invoke-WingetInstall -PackageId "OpenJS.NodeJS.LTS" -DisplayName "Node.js LTS x64" -ExtraArgs @("--architecture", "x64") -DryRun:$DryRun | Out-Null
        }
    }
}

if ($audit.Npm.Found -and $audit.Npm.HasNpx) {
    Write-MkLog -Level "PASS" -Message "npm ($($audit.Npm.Version)) dan npx tersedia."
}
else {
    Write-MkLog -Level "FAIL" -Message "npm atau npx tidak ditemukan. Instal Node.js LTS x64 untuk mendapatkannya."
}

# 4. Git
if ($audit.Git.Found) {
    Write-MkLog -Level "PASS" -Message "Git ditemukan: $($audit.Git.Version)"
}
else {
    Write-MkLog -Level "FAIL" -Message "Git tidak ditemukan (diperlukan untuk mengunduh source QGIS MCP)."
    if ($OfferInstall) {
        if (Confirm-MkAction -Prompt "Apakah Anda ingin menginstal Git sekarang menggunakan winget?" -Force:$Force) {
            Invoke-WingetInstall -PackageId "Git.Git" -DisplayName "Git for Windows" -DryRun:$DryRun | Out-Null
        }
    }
}

# 5. uv
if ($audit.Uv.Found) {
    Write-MkLog -Level "PASS" -Message "uv ditemukan: $($audit.Uv.Version) di $($audit.Uv.Path)"
}
else {
    Write-MkLog -Level "FAIL" -Message "uv tidak ditemukan (diperlukan untuk menjalankan QGIS MCP)."
    if ($OfferInstall) {
        if (Confirm-MkAction -Prompt "Apakah Anda ingin menginstal uv (Astral) sekarang?" -Force:$Force) {
            Invoke-UvInstall -DryRun:$DryRun | Out-Null
        }
    }
}

# 6. QGIS Desktop
if ($audit.Qgis.Found) {
    $qgisLabel = if ($audit.Qgis.DisplayName) { "$($audit.Qgis.DisplayName)" } else { $audit.Qgis.Path }
    Write-MkLog -Level "PASS" -Message "QGIS Desktop ditemukan: $qgisLabel"
}
else {
    Write-MkLog -Level "WARNING" -Message "QGIS Desktop tidak terdeteksi. Diperlukan jika Anda ingin menggunakan QGIS MCP."
    if ($OfferInstall) {
        if (Confirm-MkAction -Prompt "Apakah Anda ingin menginstal QGIS Desktop LTR menggunakan winget?" -Force:$Force) {
            Invoke-WingetInstall -PackageId "OSGeo.QGIS_LTR" -DisplayName "QGIS Desktop LTR" -DryRun:$DryRun | Out-Null
        }
    }
}

# 7. Microsoft Excel Desktop
if ($audit.Excel.Found) {
    Write-MkLog -Level "PASS" -Message "Microsoft Excel Desktop terdeteksi (COM=$($audit.Excel.ComRegistered))."
}
else {
    Write-MkLog -Level "WARNING" -Message "Microsoft Excel Desktop tidak terdeteksi. Excel MCP tetap dapat membaca/menulis file .xlsx, namun fitur live editing & screen capture memerlukan Excel Desktop."
}

# 8. Microsoft PowerPoint Desktop
if ($audit.PowerPoint.Found) {
    Write-MkLog -Level "PASS" -Message "Microsoft PowerPoint Desktop terdeteksi (COM=$($audit.PowerPoint.ComRegistered))."
}
else {
    Write-MkLog -Level "WARNING" -Message "Microsoft PowerPoint Desktop tidak terdeteksi. PowerPoint MCP memerlukan Microsoft PowerPoint Desktop (COM Automation)."
}

# Kembalikan objek hasil audit agar bisa digunakan oleh installer utama
return (Get-EnvironmentAudit)
