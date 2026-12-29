# Changelog

Seluruh perubahan penting pada proyek **MalasKerja** dicatat dalam dokumen ini.

Format mengikuti [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/) dan [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-30

### Ditambahkan
- Installer utama interaktif berbahasa Indonesia (`install.ps1`) dengan dukungan mode `-DryRun`, pemilihan lokasi workspace kustom, dan mode aksi CLI non-interaktif.
- Modul utilitas inti (`scripts/common.ps1`) kompatibel Windows PowerShell 5.1 dan PowerShell 7+, mencakup validasi keamanan path, HTTPS/npm validator, JSON parser & UTF-8 No-BOM writer, backup/rollback otomatis, serta deteksi aplikasi Windows.
- Pemeriksa dan penawar instalasi dependensi (`scripts/install-dependencies.ps1`) untuk Windows 10/11 64-bit, Antigravity CLI (`agy`), Node.js LTS x64, npm/npx, Git, `uv`, QGIS Desktop, Microsoft Excel Desktop, dan Microsoft PowerPoint Desktop.
- Installer modular untuk:
  - **QGIS MCP** (`scripts/install-qgis-mcp.ps1`) berbasis `https://github.com/jjsantos01/qgis_mcp`, termasuk deteksi profil aktif QGIS, backup plugin lama, instalasi `qgis_mcp_plugin`, `uv sync`, dan panduan aktivasi server.
  - **Excel MCP** (`scripts/install-excel-mcp.ps1`) berbasis `@negokaz/excel-mcp-server` dengan `EXCEL_MCP_PAGING_CELLS_LIMIT=4000`.
  - **PowerPoint MCP** (`scripts/install-powerpoint-mcp.ps1`) berbasis `@sbroenne/mcp-server-powerpoint@0.3.5` (terpin) dengan validasi Windows x64, Node.js x64, dan COM PowerPoint Desktop.
  - **Filesystem MCP** (`scripts/install-filesystem-mcp.ps1`) berbasis `@modelcontextprotocol/server-filesystem` dengan dua server terisolasi: `excel-files` dan `powerpoint-files`.
- Konfigurator & perbaikan `mcp_config.json` (`configure-mcp.ps1`) yang mempertahankan seluruh konfigurasi MCP lain milik pengguna.
- Diagnostik menyeluruh (`check-mcp.ps1` & `scripts/validate-installation.ps1`) dengan status `PASS`, `WARNING`, `FAIL` yang membedakan MCP terkonfigurasi dan MCP benar-benar terhubung.
- Skrip pembaruan aman (`update.ps1`) dengan perlindungan versi terpin PowerPoint MCP dan skrip penghapusan aman (`uninstall.ps1`).
- Identitas visual SVG (`assets/malaskerja-logo.svg`, `assets/malaskerja-banner.svg`) dan dokumentasi lengkap berbahasa Indonesia (`README.md`, `docs/*`, `SECURITY.md`, `CONTRIBUTING.md`, `LICENSE`).
