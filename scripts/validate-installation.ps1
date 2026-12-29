#Requires -Version 5.1
<#
.SYNOPSIS
    Modul validasi menyeluruh instalasi MalasKerja MCP.
.DESCRIPTION
    Menghasilkan hasil diagnostic terstruktur dengan status PASS, WARNING, dan FAIL,
    serta membedakan dengan jelas antara MCP yang sudah TERKONFIGURASI dan MCP yang
    BENAR-BENAR TERHUBUNG / SIAP DIJALANKAN secara runtime.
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
    [switch]$ReturnObject
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

. (Join-Path -Path $PSScriptRoot -ChildPath "common.ps1")

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $ConfigPath = Get-DefaultMcpConfigPath
}

$checks = New-Object System.Collections.ArrayList

function Add-CheckResult {
    param(
        [string]$Category,
        [string]$Item,
        [ValidateSet("PASS", "WARNING", "FAIL")]
        [string]$Status,
        [string]$Detail
    )

    $obj = [PSCustomObject]@{
        Category = $Category
        Item     = $Item
        Status   = $Status
        Detail   = $Detail
    }
    [void]$checks.Add($obj)
}

# ============================================================================
# 1. PEMERIKSAAN LINGKUNGAN & DEPENDENSI
# ============================================================================
$sys = Get-WindowsSystemInfo
if ($sys.IsSupportedWindows) {
    Add-CheckResult -Category "Lingkungan" -Item "Windows OS & Arsitektur" -Status "PASS" -Detail "$($sys.Caption) (Build $($sys.Build), 64-bit) | PS $($sys.PowerShellVersion)"
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "Windows OS & Arsitektur" -Status "FAIL" -Detail "$($sys.Caption) (64-bit=$($sys.Is64BitOS)) - butuh Windows 10/11 64-bit"
}

$agy = Find-AntigravityCli
if ($agy.Found) {
    Add-CheckResult -Category "Lingkungan" -Item "Antigravity CLI" -Status "PASS" -Detail "$($agy.Path) ($($agy.Version))"
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "Antigravity CLI" -Status "FAIL" -Detail "Perintah 'agy' tidak ditemukan di PATH maupun folder standar."
}

$node = Find-NodeJs
if ($node.Found -and $node.MajorVersion -ge 20) {
    Add-CheckResult -Category "Lingkungan" -Item "Node.js" -Status "PASS" -Detail "$($node.Version) di $($node.Path)"
}
elseif ($node.Found) {
    Add-CheckResult -Category "Lingkungan" -Item "Node.js" -Status "WARNING" -Detail "$($node.Version) ditemukan, tetapi disarankan Node.js LTS 20+."
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "Node.js" -Status "FAIL" -Detail "Node.js tidak ditemukan."
}

if ($node.Found -and $node.IsX64) {
    Add-CheckResult -Category "Lingkungan" -Item "Arsitektur Node.js" -Status "PASS" -Detail "x64 (memenuhi syarat PowerPoint MCP)"
}
elseif ($node.Found) {
    Add-CheckResult -Category "Lingkungan" -Item "Arsitektur Node.js" -Status "FAIL" -Detail "Arsitektur '$($node.Architecture)' bukan x64. PowerPoint MCP memerlukan Node.js x64."
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "Arsitektur Node.js" -Status "FAIL" -Detail "Tidak dapat diperiksa karena Node.js tidak ditemukan."
}

$npm = Find-Npm
if ($npm.Found -and $npm.HasNpx) {
    Add-CheckResult -Category "Lingkungan" -Item "npm & npx" -Status "PASS" -Detail "npm $($npm.Version) | npx tersedia"
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "npm & npx" -Status "FAIL" -Detail "npm atau npx tidak ditemukan."
}

$git = Find-Git
if ($git.Found) {
    Add-CheckResult -Category "Lingkungan" -Item "Git" -Status "PASS" -Detail "$($git.Version)"
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "Git" -Status "FAIL" -Detail "Git tidak ditemukan."
}

$uv = Find-Uv
if ($uv.Found) {
    Add-CheckResult -Category "Lingkungan" -Item "uv" -Status "PASS" -Detail "$($uv.Version) di $($uv.Path)"
}
else {
    Add-CheckResult -Category "Lingkungan" -Item "uv" -Status "FAIL" -Detail "uv tidak ditemukan (diperlukan untuk QGIS MCP)."
}

$qgis = Find-QgisDesktop
if ($qgis.Found) {
    $qgisDesc = if ($qgis.DisplayName) { "$($qgis.DisplayName) ($($qgis.Path))" } else { $qgis.Path }
    Add-CheckResult -Category "Aplikasi Desktop" -Item "QGIS Desktop" -Status "PASS" -Detail $qgisDesc
}
else {
    Add-CheckResult -Category "Aplikasi Desktop" -Item "QGIS Desktop" -Status "WARNING" -Detail "QGIS Desktop tidak terdeteksi."
}

$excel = Find-ExcelDesktop
if ($excel.Found) {
    Add-CheckResult -Category "Aplikasi Desktop" -Item "Microsoft Excel Desktop" -Status "PASS" -Detail "Terdeteksi (COM=$($excel.ComRegistered), Path=$($excel.Path))"
}
else {
    Add-CheckResult -Category "Aplikasi Desktop" -Item "Microsoft Excel Desktop" -Status "WARNING" -Detail "Excel Desktop tidak terdeteksi (Live Editing & Screen Capture tidak aktif)."
}

$ppt = Find-PowerPointDesktop
if ($ppt.Found) {
    Add-CheckResult -Category "Aplikasi Desktop" -Item "Microsoft PowerPoint Desktop" -Status "PASS" -Detail "Terdeteksi (COM=$($ppt.ComRegistered), Path=$($ppt.Path))"
}
else {
    Add-CheckResult -Category "Aplikasi Desktop" -Item "Microsoft PowerPoint Desktop" -Status "WARNING" -Detail "PowerPoint Desktop tidak terdeteksi (diperlukan untuk PowerPoint MCP COM Automation)."
}

# ============================================================================
# 2. PEMERIKSAAN WORKSPACE & KOMPONEN LOKAL (TERPASANG / TERKONFIGURASI)
# ============================================================================
$wsCheck = Test-SafeWorkspacePath -Path $WorkspacePath
if (-not $wsCheck.IsValid) {
    Add-CheckResult -Category "Workspace" -Item "Keamanan Path Workspace" -Status "FAIL" -Detail $wsCheck.Reason
}
else {
    $wsRoot = $wsCheck.NormalizedPath
    $requiredFolders = @(
        "QGIS",
        "EXCEL",
        (Join-PathMulti -Parts @("EXCEL", "input")),
        (Join-PathMulti -Parts @("EXCEL", "output")),
        (Join-PathMulti -Parts @("EXCEL", "backup")),
        (Join-PathMulti -Parts @("EXCEL", "reports")),
        "POWERPOINT",
        (Join-PathMulti -Parts @("POWERPOINT", "input")),
        (Join-PathMulti -Parts @("POWERPOINT", "output")),
        (Join-PathMulti -Parts @("POWERPOINT", "backup")),
        (Join-PathMulti -Parts @("POWERPOINT", "reports")),
        "logs"
    )
    $missingFolders = @()
    foreach ($rel in $requiredFolders) {
        if (-not (Test-Path -LiteralPath (Join-Path -Path $wsRoot -ChildPath $rel))) {
            $missingFolders += $rel
        }
    }

    if ($missingFolders.Count -eq 0) {
        # Uji akses baca/tulis tanpa meninggalkan file sampah
        $probeFile = Join-PathMulti -Parts @($wsRoot, "logs", ".malaskerja-access-probe")
        try {
            Write-Utf8NoBomFile -Path $probeFile -Content "ok"
            Remove-Item -LiteralPath $probeFile -Force -ErrorAction SilentlyContinue
            Add-CheckResult -Category "Workspace" -Item "Akses Folder Workspace" -Status "PASS" -Detail "Seluruh struktur folder ada dan dapat diakses tulis: $wsRoot"
        }
        catch {
            Add-CheckResult -Category "Workspace" -Item "Akses Folder Workspace" -Status "FAIL" -Detail "Folder ada tetapi gagal uji tulis: $($_.Exception.Message)"
        }
    }
    else {
        Add-CheckResult -Category "Workspace" -Item "Akses Folder Workspace" -Status "WARNING" -Detail "Sebagian folder workspace belum dibuat di '$wsRoot': $($missingFolders -join ', ')"
    }
}

# Source QGIS MCP
$qgisRepoDir = Join-PathMulti -Parts @($WorkspacePath, "QGIS", "qgis_mcp")
$qgisServerDir = Get-QgisServerDirectory -WorkspacePath $WorkspacePath
$qgisServerScript = Join-Path -Path $qgisServerDir -ChildPath $script:QgisMcpServerScriptName
if (Test-Path -LiteralPath $qgisServerScript) {
    Add-CheckResult -Category "Komponen Lokal" -Item "Source QGIS MCP" -Status "PASS" -Detail "Ditemukan: $qgisServerScript"
}
elseif (Test-Path -LiteralPath $qgisRepoDir) {
    Add-CheckResult -Category "Komponen Lokal" -Item "Source QGIS MCP" -Status "WARNING" -Detail "Folder '$qgisRepoDir' ada tetapi '$($script:QgisMcpServerScriptName)' tidak ditemukan."
}
else {
    Add-CheckResult -Category "Komponen Lokal" -Item "Source QGIS MCP" -Status "FAIL" -Detail "Source QGIS MCP belum terpasang di $qgisRepoDir"
}

# Plugin QGIS MCP
$profileInfo = Get-QgisActiveProfile -QgisAppDataRoot $QgisAppDataRoot
if ($profileInfo.PluginInstalled) {
    Add-CheckResult -Category "Komponen Lokal" -Item "Plugin QGIS MCP" -Status "PASS" -Detail "Terpasang di profil '$($profileInfo.ProfileName)': $($profileInfo.PluginTargetDir)"
}
else {
    Add-CheckResult -Category "Komponen Lokal" -Item "Plugin QGIS MCP" -Status "FAIL" -Detail "Plugin belum terpasang di profil '$($profileInfo.ProfileName)' ($($profileInfo.PluginTargetDir))."
}

# Validitas JSON mcp_config.json & Kelengkapan Entri MCP
$jsonCheck = Test-JsonFileValid -Path $ConfigPath
$configuredMap = @{}
if ($jsonCheck.IsValid) {
    Add-CheckResult -Category "Konfigurasi MCP" -Item "Validitas JSON mcp_config.json" -Status "PASS" -Detail "JSON valid: $ConfigPath"
    $cfgOrdered = ConvertTo-OrderedMap -InputObject $jsonCheck.Object
    if ($cfgOrdered.Contains("mcpServers") -and ($cfgOrdered["mcpServers"] -is [System.Collections.IDictionary])) {
        $serversObj = $cfgOrdered["mcpServers"]
        $missingEntries = @()
        foreach ($srv in $script:ManagedMcpServers) {
            if ($serversObj.Contains($srv)) {
                $configuredMap[$srv] = $serversObj[$srv]
            }
            else {
                $missingEntries += $srv
            }
        }

        if ($missingEntries.Count -eq 0) {
            Add-CheckResult -Category "Konfigurasi MCP" -Item "Kelengkapan Entri MCP" -Status "PASS" -Detail "Semua 5 entri MalasKerja terkonfigurasi: $($script:ManagedMcpServers -join ', ')"
        }
        else {
            Add-CheckResult -Category "Konfigurasi MCP" -Item "Kelengkapan Entri MCP" -Status "WARNING" -Detail "Entri yang belum dikonfigurasi: $($missingEntries -join ', ')"
        }

        # Validasi keamanan path Filesystem MCP di konfigurasi
        foreach ($fsKey in @("excel-files", "powerpoint-files")) {
            if ($configuredMap.ContainsKey($fsKey)) {
                $fsArgs = @($configuredMap[$fsKey]["args"])
                $targetDir = if ($fsArgs.Count -gt 0) { $fsArgs[$fsArgs.Count - 1] } else { "" }
                $fsSafety = Test-SafeWorkspacePath -Path $targetDir
                if ($fsSafety.IsValid) {
                    Add-CheckResult -Category "Konfigurasi MCP" -Item "Pembatasan Akses $fsKey" -Status "PASS" -Detail "Terkonfigurasi terbatas ke: $targetDir"
                }
                else {
                    Add-CheckResult -Category "Konfigurasi MCP" -Item "Pembatasan Akses $fsKey" -Status "FAIL" -Detail "Path Filesystem MCP tidak aman ('$targetDir'): $($fsSafety.Reason)"
                }
            }
        }
    }
    else {
        Add-CheckResult -Category "Konfigurasi MCP" -Item "Kelengkapan Entri MCP" -Status "FAIL" -Detail "Objek 'mcpServers' tidak ditemukan di $ConfigPath"
    }
}
elseif ($jsonCheck.Exists) {
    Add-CheckResult -Category "Konfigurasi MCP" -Item "Validitas JSON mcp_config.json" -Status "FAIL" -Detail "JSON rusak/tidak valid ($ConfigPath): $($jsonCheck.Error)"
    Add-CheckResult -Category "Konfigurasi MCP" -Item "Kelengkapan Entri MCP" -Status "FAIL" -Detail "Tidak dapat dibaca karena JSON tidak valid."
}
else {
    Add-CheckResult -Category "Konfigurasi MCP" -Item "Validitas JSON mcp_config.json" -Status "FAIL" -Detail "File belum ada: $ConfigPath"
    Add-CheckResult -Category "Konfigurasi MCP" -Item "Kelengkapan Entri MCP" -Status "FAIL" -Detail "Belum ada entri MCP yang dikonfigurasi."
}

# ============================================================================
# 3. STATUS RUNTIME / KONEKSI AKTUAL (TERKONFIGURASI vs BENAR-BENAR TERHUBUNG)
# ============================================================================
# 3a. QGIS MCP Runtime Socket (127.0.0.1:9876)
$qgisConfigured = $configuredMap.ContainsKey("qgis")
$qgisPortOpen = Test-LocalTcpPort -HostName $script:QgisMcpDefaultHost -Port $QgisPort -TimeoutMs 400
if ($qgisConfigured -and $qgisPortOpen) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "QGIS MCP Socket (localhost:$QgisPort)" -Status "PASS" -Detail "TERHUBUNG: QGIS MCP dikonfigurasi DAN server plugin aktif mendengarkan di localhost:$QgisPort."
}
elseif ($qgisConfigured -and -not $qgisPortOpen) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "QGIS MCP Socket (localhost:$QgisPort)" -Status "WARNING" -Detail "TERKONFIGURASI, BELUM TERHUBUNG: Port $QgisPort tidak aktif. Buka QGIS Desktop -> Plugins -> QGIS MCP -> Start Server."
}
else {
    Add-CheckResult -Category "Koneksi Runtime" -Item "QGIS MCP Socket (localhost:$QgisPort)" -Status "WARNING" -Detail "BELUM TERKONFIGURASI dan server socket tidak aktif."
}

# 3b. Excel MCP Runtime Readiness
$excelConfigured = $configuredMap.ContainsKey("excel")
if ($excelConfigured -and $node.Found -and $npm.HasNpx) {
    $excelMode = if ($excel.Found) { "Live Editing + File .xlsx" } else { "File .xlsx saja (tanpa Excel Desktop)" }
    Add-CheckResult -Category "Koneksi Runtime" -Item "Excel MCP (Stdio on-demand)" -Status "PASS" -Detail "TERKONFIGURASI & SIAP JALAN ($excelMode). Antigravity CLI akan menyalakan proses stdio saat sesi aktif; verifikasi koneksi live via /mcp di agy."
}
elseif ($excelConfigured) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "Excel MCP (Stdio on-demand)" -Status "FAIL" -Detail "TERKONFIGURASI, TETAPI TIDAK BISA TERHUBUNG: Node.js/npx belum siap."
}
else {
    Add-CheckResult -Category "Koneksi Runtime" -Item "Excel MCP (Stdio on-demand)" -Status "WARNING" -Detail "BELUM TERKONFIGURASI."
}

# 3c. PowerPoint MCP Runtime Readiness
$pptConfigured = $configuredMap.ContainsKey("powerpoint")
if ($pptConfigured -and $node.Found -and $node.IsX64 -and $npm.HasNpx -and $ppt.Found) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "PowerPoint MCP (Stdio + COM)" -Status "PASS" -Detail "TERKONFIGURASI & SIAP TERHUBUNG (Node x64 + PowerPoint COM siap). Verifikasi koneksi live via /mcp di agy."
}
elseif ($pptConfigured -and $node.Found -and $node.IsX64 -and $npm.HasNpx -and -not $ppt.Found) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "PowerPoint MCP (Stdio + COM)" -Status "WARNING" -Detail "TERKONFIGURASI, BERISIKO GAGAL TERHUBUNG: Microsoft PowerPoint Desktop tidak terdeteksi untuk COM Automation."
}
elseif ($pptConfigured) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "PowerPoint MCP (Stdio + COM)" -Status "FAIL" -Detail "TERKONFIGURASI, TIDAK DAPAT TERHUBUNG: butuh Node.js x64 & npx."
}
else {
    Add-CheckResult -Category "Koneksi Runtime" -Item "PowerPoint MCP (Stdio + COM)" -Status "WARNING" -Detail "BELUM TERKONFIGURASI."
}

# 3d. Filesystem MCP Runtime Readiness
$fsExcelCfg = $configuredMap.ContainsKey("excel-files")
$fsPptCfg = $configuredMap.ContainsKey("powerpoint-files")
if ($fsExcelCfg -and $fsPptCfg -and $node.Found -and $npm.HasNpx) {
    $excelExists = Test-Path -LiteralPath (Join-Path -Path $WorkspacePath -ChildPath "EXCEL")
    $pptExists = Test-Path -LiteralPath (Join-Path -Path $WorkspacePath -ChildPath "POWERPOINT")
    if ($excelExists -and $pptExists) {
        Add-CheckResult -Category "Koneksi Runtime" -Item "Filesystem MCP (excel-files & powerpoint-files)" -Status "PASS" -Detail "TERKONFIGURASI & SIAP TERHUBUNG (folder target ada & terbatas). Verifikasi koneksi live via /mcp di agy."
    }
    else {
        Add-CheckResult -Category "Koneksi Runtime" -Item "Filesystem MCP (excel-files & powerpoint-files)" -Status "WARNING" -Detail "TERKONFIGURASI, TETAPI FOLDER TARGET BELUM ADA: buat folder EXCEL & POWERPOINT di workspace."
    }
}
elseif ($fsExcelCfg -or $fsPptCfg) {
    Add-CheckResult -Category "Koneksi Runtime" -Item "Filesystem MCP (excel-files & powerpoint-files)" -Status "WARNING" -Detail "Hanya sebagian server Filesystem MCP yang terkonfigurasi atau Node/npx belum siap."
}
else {
    Add-CheckResult -Category "Koneksi Runtime" -Item "Filesystem MCP (excel-files & powerpoint-files)" -Status "WARNING" -Detail "BELUM TERKONFIGURASI."
}

$passCount = @($checks | Where-Object { $_.Status -eq "PASS" }).Count
$warnCount = @($checks | Where-Object { $_.Status -eq "WARNING" }).Count
$failCount = @($checks | Where-Object { $_.Status -eq "FAIL" }).Count

$summary = [PSCustomObject]@{
    WorkspacePath = $WorkspacePath
    ConfigPath    = $ConfigPath
    PassCount     = $passCount
    WarningCount  = $warnCount
    FailCount     = $failCount
    Checks        = @($checks)
}

if ($ReturnObject) {
    return $summary
}

# Tampilkan laporan terstruktur
$currentCategory = ""
foreach ($c in $checks) {
    if ($c.Category -ne $currentCategory) {
        $currentCategory = $c.Category
        Write-Host ""
        Write-Host "[$currentCategory]" -ForegroundColor Cyan
    }
    $color = switch ($c.Status) {
        "PASS"    { "Green" }
        "WARNING" { "Yellow" }
        "FAIL"    { "Red" }
    }
    $tag = ("[{0,-7}]" -f $c.Status)
    Write-Host ("  {0} {1,-45} : {2}" -f $tag, $c.Item, $c.Detail) -ForegroundColor $color
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor DarkCyan
Write-Host (" RINGKASAN: PASS={0}  |  WARNING={1}  |  FAIL={2}" -f $passCount, $warnCount, $failCount) -ForegroundColor White
Write-Host " CATATAN  : MCP Stdio (excel, powerpoint, excel-files, powerpoint-files)" -ForegroundColor Gray
Write-Host "            aktif saat Antigravity CLI dijalankan. Ketik '/mcp' di 'agy'" -ForegroundColor Gray
Write-Host "            untuk memverifikasi status koneksi live ke seluruh tool." -ForegroundColor Gray
Write-Host "============================================================" -ForegroundColor DarkCyan

return $summary
