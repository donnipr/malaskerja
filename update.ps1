#Requires -Version 5.1
<#
.SYNOPSIS
    Memperbarui komponen MCP MalasKerja secara aman.
.DESCRIPTION
    - Memeriksa versi paket npm untuk Excel MCP, PowerPoint MCP, dan Filesystem MCP.
    - Memperbarui source QGIS MCP dan plugin qgis_mcp_plugin secara aman dengan backup terlebih dahulu.
    - Mempertahankan seluruh konfigurasi MCP pengguna.
    - TIDAK memperbarui versi PowerPoint MCP (0.3.5) secara otomatis tanpa pemeriksaan kompatibilitas.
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
    [switch]$SkipNetworkChecks,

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

Show-MalasKerjaBanner -Subtitle "Pembaruan Aman MalasKerja MCP" -Compact

$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")
$npmInfo = Find-Npm
$gitInfo = Find-Git
$uvInfo = Find-Uv

# 1. Backup konfigurasi MCP yang ada sebelum perubahan apa pun
if (Test-Path -LiteralPath $ConfigPath) {
    Backup-FileSafe -SourcePath $ConfigPath -BackupDirectory $backupDir -Prefix "pre-update-mcp_config" -DryRun:$DryRun | Out-Null
}

# 2. Pemeriksaan versi paket npm
Write-MkLog -Level "STEP" -Message "Memeriksa versi paket MCP berbasis npm..."
$packageReport = @()

$npmTargets = @(
    [PSCustomObject]@{ Name = "Excel MCP";      Package = $script:ExcelMcpPackage;           Pinned = $null;                              AutoUpdate = $true },
    [PSCustomObject]@{ Name = "PowerPoint MCP"; Package = $script:PowerPointMcpPackageName;  Pinned = $script:PowerPointMcpPinnedVersion; AutoUpdate = $false },
    [PSCustomObject]@{ Name = "Filesystem MCP"; Package = $script:FilesystemMcpPackage;      Pinned = $null;                              AutoUpdate = $true }
)

foreach ($pkg in $npmTargets) {
    $latestVer = "tidak diperiksa"
    if (-not $SkipNetworkChecks -and $npmInfo.Found) {
        if ($DryRun) {
            Write-MkLog -Level "DRYRUN" -Message "Akan memeriksa versi terbaru '$($pkg.Package)' melalui npm view."
            $latestVer = "(dry-run)"
        }
        else {
            try {
                $out = & $npmInfo.Path view $pkg.Package version 2>&1 | Select-Object -First 1
                if ($LASTEXITCODE -eq 0 -and $out) {
                    $latestVer = $out.ToString().Trim()
                }
                else {
                    $latestVer = "gagal memeriksa (offline?)"
                }
            }
            catch {
                $latestVer = "gagal memeriksa"
            }
        }
    }

    if ($pkg.Name -eq "PowerPoint MCP") {
        Write-MkLog -Level "INFO" -Message "PowerPoint MCP: versi terpin MalasKerja = $($pkg.Pinned) | versi terbaru di npm = $latestVer"
        if (($latestVer -match '^\d+\.\d+\.\d+') -and ($latestVer -ne $pkg.Pinned)) {
            Write-MkLog -Level "WARNING" -Message "Tersedia versi baru PowerPoint MCP ($latestVer), namun MalasKerja TIDAK memperbarui otomatis dari $($pkg.Pinned) demi kompatibilitas COM/Windows x64. Periksa catatan rilis terlebih dahulu sebelum menaikkan versi secara manual."
        }
        else {
            Write-MkLog -Level "PASS" -Message "PowerPoint MCP tetap menggunakan versi stabil terverifikasi ($($pkg.Pinned))."
        }
    }
    else {
        Write-MkLog -Level "INFO" -Message "$($pkg.Name) ($($pkg.Package)): versi terbaru di npm = $latestVer (npx --yes otomatis menggunakan rilis terbaru saat dijalankan)."
    }

    $packageReport += [PSCustomObject]@{
        Name          = $pkg.Name
        Package       = $pkg.Package
        PinnedVersion = $pkg.Pinned
        LatestVersion = $latestVer
    }
}

# 3. Pembaruan source QGIS MCP secara aman
Write-MkLog -Level "STEP" -Message "Memeriksa pembaruan source QGIS MCP..."
$qgisRepoDir = Join-PathMulti -Parts @($WorkspacePath, "QGIS", "qgis_mcp")
$qgisUpdated = $false

if (-not (Test-Path -LiteralPath $qgisRepoDir)) {
    Write-MkLog -Level "WARNING" -Message "Source QGIS MCP belum terpasang di '$qgisRepoDir'. Gunakan menu Instal QGIS MCP jika ingin memasangnya."
}
elseif (-not (Test-Path -LiteralPath (Join-Path -Path $qgisRepoDir -ChildPath ".git"))) {
    Write-MkLog -Level "WARNING" -Message "Folder '$qgisRepoDir' bukan repository git. Melewati update git otomatis."
}
elseif (-not $gitInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "Git tidak ditemukan. Tidak dapat memperbarui source QGIS MCP."
}
else {
    if (Confirm-MkAction -Prompt "Perbarui source QGIS MCP dan plugin QGIS MCP di '$qgisRepoDir'? (Backup akan dibuat)" -DefaultYes -Force:$Force) {
        # Cek apakah ada perubahan lokal (dirty working tree)
        $isDirty = $false
        if (-not $DryRun) {
            Push-Location -LiteralPath $qgisRepoDir
            try {
                $statusOut = @(& $gitInfo.Path status --porcelain 2>&1 | Where-Object { -not [string]::IsNullOrWhiteSpace($_.ToString()) })
                if ($statusOut.Count -gt 0) {
                    $isDirty = $true
                }
            }
            finally {
                Pop-Location
            }
        }

        if ($isDirty) {
            Write-MkLog -Level "WARNING" -Message "Ditemukan perubahan lokal yang belum di-commit di '$qgisRepoDir'. Update git dibatalkan agar perubahan lokal Anda tidak hilang."
        }
        else {
            Backup-FileSafe -SourcePath $qgisRepoDir -BackupDirectory $backupDir -Prefix "qgis_mcp_src" -DryRun:$DryRun | Out-Null

            if ($DryRun) {
                Write-MkLog -Level "DRYRUN" -Message "Akan menjalankan 'git pull --ff-only' di '$qgisRepoDir', lalu 'uv sync' dan memperbarui plugin QGIS MCP."
                $qgisUpdated = $true
            }
            else {
                if (-not $SkipNetworkChecks) {
                    Push-Location -LiteralPath $qgisRepoDir
                    try {
                        & $gitInfo.Path pull --ff-only
                        if ($LASTEXITCODE -ne 0) {
                            Write-MkLog -Level "WARNING" -Message "git pull --ff-only gagal (kode $LASTEXITCODE). Mempertahankan source saat ini."
                        }
                        else {
                            Write-MkLog -Level "PASS" -Message "Source QGIS MCP berhasil diperbarui."
                            $qgisUpdated = $true
                        }
                    }
                    finally {
                        Pop-Location
                    }
                }
                else {
                    Write-MkLog -Level "INFO" -Message "Mode SkipNetworkChecks aktif: melewati git pull."
                }

                # Sync dependensi uv jika tersedia
                if ($uvInfo.Found) {
                    $pyprojectDir = $null
                    foreach ($cand in @($qgisRepoDir, (Join-PathMulti -Parts @($qgisRepoDir, "src", "qgis_mcp")))) {
                        if (Test-Path -LiteralPath (Join-Path -Path $cand -ChildPath "pyproject.toml")) {
                            $pyprojectDir = $cand
                            break
                        }
                    }
                    if ($pyprojectDir -and -not $SkipNetworkChecks) {
                        Push-Location -LiteralPath $pyprojectDir
                        try {
                            & $uvInfo.Path sync
                            if ($LASTEXITCODE -eq 0) {
                                Write-MkLog -Level "PASS" -Message "Dependensi Python QGIS MCP berhasil disinkronkan via uv."
                            }
                            else {
                                Write-MkLog -Level "WARNING" -Message "uv sync selesai dengan kode keluar $LASTEXITCODE."
                            }
                        }
                        finally {
                            Pop-Location
                        }
                    }
                }

                # Perbarui plugin QGIS MCP dengan backup terlebih dahulu
                $pluginSrc = Join-Path -Path $qgisRepoDir -ChildPath $script:QgisMcpPluginDirName
                $profileInfo = Get-QgisActiveProfile -QgisAppDataRoot $QgisAppDataRoot
                if (Test-Path -LiteralPath $pluginSrc) {
                    if (-not (Test-Path -LiteralPath $profileInfo.PluginsDir)) {
                        New-Item -ItemType Directory -Path $profileInfo.PluginsDir -Force | Out-Null
                    }
                    if (Test-Path -LiteralPath $profileInfo.PluginTargetDir) {
                        Backup-FileSafe -SourcePath $profileInfo.PluginTargetDir -BackupDirectory $backupDir -Prefix "qgis_mcp_plugin" | Out-Null
                        Remove-Item -LiteralPath $profileInfo.PluginTargetDir -Recurse -Force
                    }
                    Copy-Item -LiteralPath $pluginSrc -Destination $profileInfo.PluginTargetDir -Recurse -Force
                    Write-MkLog -Level "PASS" -Message "Plugin QGIS MCP diperbarui di profil '$($profileInfo.ProfileName)'."
                    $qgisUpdated = $true
                }
            }
        }
    }
    else {
        Write-MkLog -Level "INFO" -Message "Pembaruan QGIS MCP dilewati oleh pengguna."
    }
}

# 4. Pastikan file konfigurasi pengguna tetap valid & utuh
if (Test-Path -LiteralPath $ConfigPath) {
    $valid = Test-JsonFileValid -Path $ConfigPath
    if ($valid.IsValid) {
        Write-MkLog -Level "PASS" -Message "Konfigurasi pengguna di '$ConfigPath' tetap utuh dan valid JSON."
    }
    else {
        Write-MkLog -Level "WARNING" -Message "Konfigurasi di '$ConfigPath' tidak valid JSON. Jalankan configure-mcp.ps1 untuk memperbaikinya."
    }
}

Write-MkLog -Level "PASS" -Message "Proses update selesai."

return [PSCustomObject]@{
    Success        = $true
    DryRun         = $DryRun.IsPresent
    Packages       = $packageReport
    QgisUpdated    = $qgisUpdated
    ConfigPath     = $ConfigPath
}
