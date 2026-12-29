<p align="center">
  <img src="assets/malaskerja-banner.svg" alt="MALASKERJA - Biar MCP yang Kerja, Kamu Tinggal Pakai!" width="100%">
</p>

<h1 align="center">MalasKerja</h1>
<p align="center"><strong>Biar MCP yang Kerja, Kamu Tinggal Pakai!</strong></p>

<p align="center">
  Toolkit installer otomatis <strong>Model Context Protocol (MCP)</strong> untuk <strong>Antigravity CLI</strong> di Windows 10 &amp; Windows 11 64-bit, yang mengintegrasikan <strong>QGIS</strong>, <strong>Microsoft Excel</strong>, <strong>Microsoft PowerPoint</strong>, dan <strong>Filesystem</strong> secara aman, idempotent, dan siap pakai ulang di komputer baru.
</p>

---

## Fitur Utama

- **Installer Interaktif Berbahasa Indonesia:** Pasang semua MCP sekaligus atau pilih satu per satu lewat menu yang jelas.
- **Konfigurasi Antigravity Otomatis & Dinamis:** Mengisi `%USERPROFILE%\.gemini\config\mcp_config.json` otomatis sesuai username Windows, lokasi `uv`, lokasi source QGIS MCP, dan folder workspace Anda menggunakan JSON parser PowerShell (UTF-8 tanpa BOM).
- **Aman untuk Konfigurasi Lama:** Menggabungkan (*merge*) entri MalasKerja tanpa menghapus atau merusak server MCP lain milik Anda, lengkap dengan backup bertimestamp dan rollback otomatis.
- **Kompatibel PowerShell 5.1 & PowerShell 7:** Berjalan di Windows 10 & Windows 11 64-bit menggunakan akun pengguna biasa tanpa kewajiban Administrator.
- **Mode Simulasi (`-DryRun`):** Uji seluruh alur instalasi, update, konfigurasi, maupun uninstall sebelum melakukan perubahan nyata.
- **Diagnostik Terkonfigurasi vs Terhubung:** `check-mcp.ps1` menampilkan status `PASS`, `WARNING`, dan `FAIL` secara rinci serta membedakan antara MCP yang sekadar tertulis di JSON dan yang benar-benar aktif/siap terhubung.
- **Pembatasan Akses Filesystem Ketat:** `excel-files` dan `powerpoint-files` hanya diizinkan mengakses folder workspace masing-masing — tidak pernah seluruh drive.

---

## Daftar MCP yang Didukung

| Nama Server di `mcp_config.json` | Sumber / Paket | Fungsi Utama | Panduan |
| :--- | :--- | :--- | :--- |
| `qgis` | [`jjsantos01/qgis_mcp`](https://github.com/jjsantos01/qgis_mcp) (via `uv`) | Otomatisasi proyek, layer, geoprocessing, dan rendering peta QGIS Desktop | [docs/QGIS.md](docs/QGIS.md) |
| `excel` | `@negokaz/excel-mcp-server` | Baca/tulis data, rumus, sheet `.xlsx/.xlsm`, serta Live Editing & Screen Capture di Windows | [docs/EXCEL.md](docs/EXCEL.md) |
| `powerpoint` | `@sbroenne/mcp-server-powerpoint@0.3.5` | Pembuatan & pengeditan presentasi via live COM Automation PowerPoint Desktop (tanpa perlu .NET SDK terpisah) | [docs/POWERPOINT.md](docs/POWERPOINT.md) |
| `excel-files` | `@modelcontextprotocol/server-filesystem` | Akses file aman khusus di dalam `<Workspace>\EXCEL` | [docs/EXCEL.md](docs/EXCEL.md) |
| `powerpoint-files` | `@modelcontextprotocol/server-filesystem` | Akses file aman khusus di dalam `<Workspace>\POWERPOINT` | [docs/POWERPOINT.md](docs/POWERPOINT.md) |

---

## Persyaratan Sistem

- **OS:** Windows 10 atau Windows 11 64-bit (x64)
- **Shell:** Windows PowerShell 5.1 atau PowerShell 7+
- **CLI AI:** Antigravity CLI (`agy`)
- **Runtime & Alat:**
  - Node.js LTS 20+ **x64** & `npm` / `npx`
  - Git for Windows
  - `uv` (Astral)
- **Aplikasi Desktop:**
  - QGIS Desktop (untuk QGIS MCP)
  - Microsoft Excel Desktop (disarankan untuk Live Editing & Screen Capture)
  - Microsoft PowerPoint Desktop (wajib untuk PowerPoint MCP)

> Installer akan memeriksa seluruh persyaratan ini secara otomatis dan menawarkan pemasangan dependensi yang belum tersedia (dengan persetujuan Anda).

---

## Cara Instalasi

### 1. Clone dari GitHub (Disarankan)

Setelah repository dipublikasikan ke GitHub (ganti `<USERNAME_GITHUB>` dengan akun atau organisasi Anda):

```powershell
git clone https://github.com/<USERNAME_GITHUB>/malaskerja.git
cd malaskerja
```

### 2. Periksa Script Sebelum Menjalankan (Praktik Keamanan)

Selalu tinjau script yang Anda unduh sebelum mengeksekusinya:

```powershell
# Lihat struktur seluruh file di repository
Get-ChildItem -Recurse -File | Select-Object FullName

# Tinjau isi script utama dan modul utilitas
Get-Content .\install.ps1 | Select-Object -First 80
Get-Content .\config\mcp-template.json

# Uji simulasi tanpa mengubah sistem apa pun (Dry-Run)
.\install.ps1 -DryRun
```

### 3. Jalankan Installer

```powershell
.\install.ps1
```

Jika PowerShell memblokir eksekusi script lokal karena kebijakan `ExecutionPolicy`:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Panduan instalasi rinci tersedia di [docs/INSTALLATION.md](docs/INSTALLATION.md).

---

## Menu Installer

Saat menjalankan `.\install.ps1`, Anda dapat memilih lokasi workspace (default `D:\MCP`) lalu mengakses menu interaktif berikut:

```text
========================================
          MALASKERJA INSTALLER
     Biar MCP yang Kerja, Kamu Tinggal Pakai!
========================================

[1] Instal Semua MCP
[2] Instal QGIS MCP
[3] Instal Excel MCP
[4] Instal PowerPoint MCP
[5] Instal Filesystem MCP
[6] Perbaiki Konfigurasi MCP
[7] Periksa Instalasi
[8] Update MCP
[9] Uninstall MCP
[0] Keluar

Pilih menu:
```

---

## Cara Penggunaan

1. **Jalankan Diagnostik:**
   ```powershell
   .\check-mcp.ps1
   ```
2. **Khusus QGIS MCP:** Buka QGIS Desktop -> aktifkan plugin **QGIS MCP** (`Plugins -> Manage and Install Plugins`) -> buka `Plugins -> QGIS MCP -> QGIS MCP` -> klik **Start Server**.
3. **Jalankan Antigravity CLI:**
   ```powershell
   agy
   ```
4. **Verifikasi Koneksi MCP Aktif:** Di dalam `agy`, ketik:
   ```text
   /mcp
   ```
5. Letakkan bahan kerja Anda di `D:\MCP\EXCEL\input\` atau `D:\MCP\POWERPOINT\input\` lalu minta Antigravity memprosesnya!

---

## Struktur Folder

### Struktur Workspace Default (`D:\MCP`)

```text
D:\MCP\
├── QGIS\
│   └── qgis_mcp\
├── EXCEL\
│   ├── input\
│   ├── output\
│   ├── backup\
│   └── reports\
├── POWERPOINT\
│   ├── input\
│   ├── output\
│   ├── backup\
│   └── reports\
└── logs\
    └── backups\
```

*(Lokasi workspace dapat diganti saat instalasi atau melalui parameter `-WorkspacePath`.)*

### Struktur Repository MalasKerja

```text
malaskerja/
├── install.ps1
├── uninstall.ps1
├── update.ps1
├── check-mcp.ps1
├── configure-mcp.ps1
├── config/
│   └── mcp-template.json
├── scripts/
│   ├── common.ps1
│   ├── install-dependencies.ps1
│   ├── install-qgis-mcp.ps1
│   ├── install-excel-mcp.ps1
│   ├── install-powerpoint-mcp.ps1
│   ├── install-filesystem-mcp.ps1
│   └── validate-installation.ps1
├── docs/
│   ├── INSTALLATION.md
│   ├── TROUBLESHOOTING.md
│   ├── QGIS.md
│   ├── EXCEL.md
│   └── POWERPOINT.md
├── assets/
│   ├── malaskerja-logo.svg
│   └── malaskerja-banner.svg
├── LICENSE
├── SECURITY.md
├── CONTRIBUTING.md
├── CHANGELOG.md
├── README.md
└── .gitignore
```

---

## Update dan Uninstall

### Memperbarui MCP secara Aman

```powershell
# Simulasi update terlebih dahulu
.\update.ps1 -DryRun

# Jalankan update
.\update.ps1
```

- Memeriksa versi paket npm terbaru untuk Excel, PowerPoint, dan Filesystem MCP.
- Memperbarui source dan plugin QGIS MCP dengan backup otomatis sebelum perubahan.
- **Tidak** menaikkan versi PowerPoint MCP (`0.3.5`) secara otomatis demi menjaga kompatibilitas Windows COM.

### Menghapus Konfigurasi MCP (Uninstall)

```powershell
# Simulasi uninstall terlebih dahulu
.\uninstall.ps1 -DryRun

# Jalankan uninstall interaktif
.\uninstall.ps1
```

- Memilih MCP tertentu atau semua entri milik MalasKerja untuk dihapus dari `mcp_config.json`.
- Membuat backup otomatis sebelum penghapusan.
- **Tidak pernah** menghapus MCP lain milik Anda, file kerja pengguna, maupun aplikasi desktop.

---

## Troubleshooting

Menemui kendala seperti `ExecutionPolicy`, port `9876` QGIS MCP belum aktif, arsitektur Node.js bukan `x64`, atau JSON rusak? Baca panduan lengkap di [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) dan jalankan `.\check-mcp.ps1`.

---

## Keamanan & Kontribusi

- Baca kebijakan keamanan di [SECURITY.md](SECURITY.md).
- Ingin berkontribusi? Baca panduan di [CONTRIBUTING.md](CONTRIBUTING.md) dan catatan rilis di [CHANGELOG.md](CHANGELOG.md).

---

## Lisensi

Proyek ini dilisensikan di bawah [MIT License](LICENSE).
