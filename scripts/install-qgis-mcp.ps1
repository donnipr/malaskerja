#Requires -Version 5.1
<#
.SYNOPSIS
    Installer QGIS MCP (jjsantos01/qgis_mcp) untuk MalasKerja.
.DESCRIPTION
    Meng-clone repository resmi https://github.com/jjsantos01/qgis_mcp,
    memasang dependensi Python menggunakan uv, mendeteksi QGIS Desktop dan profil aktif,
    mem-backup plugin lama sebelum memasang qgis_mcp_plugin, mengonfigurasi Antigravity CLI
    (mcp_config.json), dan menampilkan panduan aktivasi di QGIS Desktop.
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
    [switch]$SkipGitClone,

    [Parameter(Mandatory = $false)]
    [switch]$SkipUvSync,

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

Initialize-MkLogging -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

Write-MkLog -Level "STEP" -Message "=== Memulai Instalasi QGIS MCP ==="

# Validasi URL repository resmi (HTTPS)
if (-not (Test-HttpsUrl -Url $script:QgisMcpRepoUrl -AllowedHosts @("github.com"))) {
    throw "URL repository QGIS MCP tidak memenuhi kebijakan keamanan HTTPS: $($script:QgisMcpRepoUrl)"
}

# Cek dependensi kritis
$gitInfo = Find-Git
$uvInfo = Find-Uv
$qgisInfo = Find-QgisDesktop

if (-not $SkipGitClone -and -not $gitInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "Git tidak ditemukan. Jalankan pemeriksaan dependensi atau instal Git terlebih dahulu."
    return [PSCustomObject]@{ Success = $false; Component = "QGIS MCP"; Reason = "Git tidak ditemukan" }
}

if (-not $SkipUvSync -and -not $uvInfo.Found) {
    Write-MkLog -Level "FAIL" -Message "uv tidak ditemukan. Instal uv terlebih dahulu agar QGIS MCP dapat dijalankan."
    return [PSCustomObject]@{ Success = $false; Component = "QGIS MCP"; Reason = "uv tidak ditemukan" }
}

if ($qgisInfo.Found) {
    $qgisLabel = if ($qgisInfo.DisplayName) { $qgisInfo.DisplayName } else { $qgisInfo.Path }
    Write-MkLog -Level "PASS" -Message "QGIS Desktop terdeteksi: $qgisLabel"
}
else {
    Write-MkLog -Level "WARNING" -Message "QGIS Desktop tidak terdeteksi di komputer ini. Source dan konfigurasi tetap dapat disiapkan, namun plugin baru aktif setelah QGIS Desktop terpasang."
}

if (-not (Confirm-MkAction -Prompt "Lanjutkan instalasi & konfigurasi QGIS MCP ke workspace '$WorkspacePath'?" -DefaultYes -Force:$Force)) {
    Write-MkLog -Level "WARNING" -Message "Instalasi QGIS MCP dibatalkan oleh pengguna."
    return [PSCustomObject]@{ Success = $false; Component = "QGIS MCP"; Cancelled = $true }
}

# 1. Buat struktur workspace
Initialize-MkWorkspace -WorkspacePath $WorkspacePath -DryRun:$DryRun | Out-Null

$qgisRootDir = Join-Path -Path $WorkspacePath -ChildPath "QGIS"
$repoDir = Join-Path -Path $qgisRootDir -ChildPath "qgis_mcp"
$backupDir = Join-PathMulti -Parts @($WorkspacePath, "logs", "backups")

# 2. Clone atau perbarui source code QGIS MCP
if (-not $SkipGitClone) {
    if (Test-Path -LiteralPath (Join-Path -Path $repoDir -ChildPath ".git")) {
        Write-MkLog -Level "INFO" -Message "Repository QGIS MCP sudah ada di: $repoDir"
        if ($DryRun) {
            Write-MkLog -Level "DRYRUN" -Message "Akan memeriksa status git dan memperbarui repository (git pull --ff-only) di '$repoDir'."
        }
        else {
            Write-MkLog -Level "STEP" -Message "Memperbarui repository QGIS MCP secara aman (git pull --ff-only)..."
            Push-Location -LiteralPath $repoDir
            try {
                & $gitInfo.Path pull --ff-only
                if ($LASTEXITCODE -ne 0) {
                    Write-MkLog -Level "WARNING" -Message "git pull --ff-only gagal (kode $LASTEXITCODE). Menggunakan source lokal yang sudah ada."
                }
                else {
                    Write-MkLog -Level "PASS" -Message "Repository QGIS MCP berhasil diperbarui."
                }
            }
            finally {
                Pop-Location
            }
        }
    }
    elseif (Test-Path -LiteralPath $repoDir) {
        Write-MkLog -Level "WARNING" -Message "Folder '$repoDir' sudah ada tetapi bukan repository git. Mem-backup sebelum clone ulang."
        Backup-FileSafe -SourcePath $repoDir -BackupDirectory $backupDir -Prefix "qgis_mcp_non_git" -DryRun:$DryRun | Out-Null
        if (-not $DryRun) {
            Remove-Item -LiteralPath $repoDir -Recurse -Force
            & $gitInfo.Path clone --depth 1 $script:QgisMcpRepoUrl $repoDir
            if ($LASTEXITCODE -ne 0) {
                throw "Gagal melakukan git clone repository QGIS MCP."
            }
            Write-MkLog -Level "PASS" -Message "Repository QGIS MCP berhasil di-clone ke $repoDir"
        }
        else {
            Write-MkLog -Level "DRYRUN" -Message "Akan melakukan git clone '$($script:QgisMcpRepoUrl)' ke '$repoDir'."
        }
    }
    else {
        if ($DryRun) {
            Write-MkLog -Level "DRYRUN" -Message "Akan melakukan git clone '$($script:QgisMcpRepoUrl)' ke '$repoDir'."
        }
        else {
            Write-MkLog -Level "STEP" -Message "Mengunduh source QGIS MCP dari $($script:QgisMcpRepoUrl)..."
            & $gitInfo.Path clone --depth 1 $script:QgisMcpRepoUrl $repoDir
            if ($LASTEXITCODE -ne 0) {
                throw "Gagal mengunduh repository QGIS MCP (git clone kode $LASTEXITCODE)."
            }
            Write-MkLog -Level "PASS" -Message "Source QGIS MCP berhasil diunduh ke $repoDir"
        }
    }
}
else {
    Write-MkLog -Level "INFO" -Message "Melewati tahap git clone (SkipGitClone aktif)."
}

# 3. Instal dependensi Python menggunakan uv
if (-not $SkipUvSync) {
    $pyprojectDirs = @(
        $repoDir,
        (Join-PathMulti -Parts @($repoDir, "src", "qgis_mcp"))
    )
    $uvProjectDir = $null
    foreach ($cand in $pyprojectDirs) {
        if (Test-Path -LiteralPath (Join-Path -Path $cand -ChildPath "pyproject.toml")) {
            $uvProjectDir = $cand
            break
        }
    }

    if ($DryRun) {
        $targetDirMsg = if ($uvProjectDir) { $uvProjectDir } else { $repoDir }
        Write-MkLog -Level "DRYRUN" -Message "Akan menjalankan '$($uvInfo.Path) sync' di '$targetDirMsg'."
    }
    elseif ($uvProjectDir) {
        Write-MkLog -Level "STEP" -Message "Memasang dependensi Python QGIS MCP dengan uv sync di '$uvProjectDir'..."
        Push-Location -LiteralPath $uvProjectDir
        try {
            & $uvInfo.Path sync
            if ($LASTEXITCODE -ne 0) {
                throw "Perintah 'uv sync' gagal dengan kode keluar $LASTEXITCODE."
            }
            Write-MkLog -Level "PASS" -Message "Dependensi Python QGIS MCP berhasil disiapkan oleh uv."
        }
        finally {
            Pop-Location
        }
    }
    else {
        Write-MkLog -Level "WARNING" -Message "File pyproject.toml tidak ditemukan di '$repoDir'. Melewati uv sync."
    }
}
else {
    Write-MkLog -Level "INFO" -Message "Melewati tahap uv sync (SkipUvSync aktif)."
}

# 4. Deteksi profil QGIS aktif & pasang plugin qgis_mcp_plugin
$profileInfo = Get-QgisActiveProfile -QgisAppDataRoot $QgisAppDataRoot
Write-MkLog -Level "INFO" -Message "Profil QGIS terdeteksi: '$($profileInfo.ProfileName)' (dari profiles.ini=$($profileInfo.DetectedFromIni))"
Write-MkLog -Level "INFO" -Message "Folder plugin target: $($profileInfo.PluginTargetDir)"

$pluginSourceDir = Join-Path -Path $repoDir -ChildPath $script:QgisMcpPluginDirName
$pluginInstalled = $false

if ($DryRun) {
    Write-MkLog -Level "DRYRUN" -Message "Akan mem-backup plugin lama (jika ada) di '$($profileInfo.PluginTargetDir)' dan menyalin '$pluginSourceDir'."
}
elseif (Test-Path -LiteralPath $pluginSourceDir) {
    if (-not (Test-Path -LiteralPath $profileInfo.PluginsDir)) {
        New-Item -ItemType Directory -Path $profileInfo.PluginsDir -Force | Out-Null
    }

    if (Test-Path -LiteralPath $profileInfo.PluginTargetDir) {
        Write-MkLog -Level "INFO" -Message "Plugin QGIS MCP lama terdeteksi. Membuat backup sebelum pembaruan..."
        Backup-FileSafe -SourcePath $profileInfo.PluginTargetDir -BackupDirectory $backupDir -Prefix "qgis_mcp_plugin" | Out-Null
        Remove-Item -LiteralPath $profileInfo.PluginTargetDir -Recurse -Force
    }

    Copy-Item -LiteralPath $pluginSourceDir -Destination $profileInfo.PluginTargetDir -Recurse -Force
    if (Test-Path -LiteralPath (Join-Path -Path $profileInfo.PluginTargetDir -ChildPath "metadata.txt")) {
        $pluginInstalled = $true
        Write-MkLog -Level "PASS" -Message "Plugin QGIS MCP berhasil dipasang ke: $($profileInfo.PluginTargetDir)"
    }
    else {
        Write-MkLog -Level "WARNING" -Message "Plugin disalin tetapi metadata.txt tidak ditemukan di $($profileInfo.PluginTargetDir)."
    }
}
else {
    Write-MkLog -Level "WARNING" -Message "Folder source plugin '$pluginSourceDir' tidak ditemukan. Pastikan repository QGIS MCP sudah di-clone dengan benar."
}

# 5. Konfigurasi Antigravity CLI (mcp_config.json)
$uvCommandPath = if ($uvInfo.Found) { $uvInfo.Path } else { "uv" }
$mergeResult = Merge-MalasKerjaMcpServers `
    -ConfigPath $ConfigPath `
    -WorkspacePath $WorkspacePath `
    -TargetServers @("qgis") `
    -UvPath $uvCommandPath `
    -BackupDirectory $backupDir `
    -DryRun:$DryRun

# 6. Validasi akhir & panduan aktivasi di QGIS Desktop
$serverDir = Get-QgisServerDirectory -WorkspacePath $WorkspacePath
$serverScript = Join-Path -Path $serverDir -ChildPath $script:QgisMcpServerScriptName
$serverReady = Test-Path -LiteralPath $serverScript

if (-not $DryRun) {
    if ($serverReady) {
        Write-MkLog -Level "PASS" -Message "Script server QGIS MCP terverifikasi: $serverScript"
    }
    else {
        Write-MkLog -Level "WARNING" -Message "Script server '$serverScript' belum ditemukan."
    }
}

Write-Host ""
Write-Host "------------------------------------------------------------" -ForegroundColor DarkCyan
Write-Host " PANDUAN MENGAKTIFKAN QGIS MCP SERVER DI QGIS DESKTOP" -ForegroundColor Cyan
Write-Host "------------------------------------------------------------" -ForegroundColor DarkCyan
Write-Host " 1. Buka (atau restart) aplikasi QGIS Desktop." -ForegroundColor Gray
Write-Host " 2. Buka menu: Plugins -> Manage and Install Plugins..." -ForegroundColor Gray
Write-Host " 3. Pilih tab 'Installed', cari dan centang 'QGIS MCP'." -ForegroundColor Gray
Write-Host " 4. Buka menu: Plugins -> QGIS MCP -> QGIS MCP." -ForegroundColor Gray
Write-Host " 5. Klik tombol 'Start Server' (port default localhost:9876)." -ForegroundColor Gray
Write-Host " 6. Jalankan Antigravity CLI (agy) lalu ketik /mcp untuk cek status." -ForegroundColor Gray
Write-Host "------------------------------------------------------------" -ForegroundColor DarkCyan
Write-Host ""

return [PSCustomObject]@{
    Success         = $true
    Component       = "QGIS MCP"
    DryRun          = $DryRun.IsPresent
    RepoDir         = $repoDir
    ServerScript    = $serverScript
    PluginTargetDir = $profileInfo.PluginTargetDir
    PluginInstalled = $pluginInstalled
    ConfigPath      = $ConfigPath
    BackupPath      = $mergeResult.BackupPath
}
