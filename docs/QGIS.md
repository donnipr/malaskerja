# Panduan QGIS MCP

Dokumen ini menjelaskan arsitektur, pemasangan, dan aktivasi **QGIS MCP** menggunakan repository resmi [`jjsantos01/qgis_mcp`](https://github.com/jjsantos01/qgis_mcp).

## 1. Arsitektur QGIS MCP

QGIS MCP bekerja dengan arsitektur jembatan dua arah (*two-way socket bridge*):

1. **QGIS Plugin (`qgis_mcp_plugin`)** — berjalan di dalam QGIS Desktop dan membuka local TCP socket server pada `localhost:9876` (port default).
2. **MCP Server (`src/qgis_mcp/qgis_mcp_server.py`)** — dijalankan oleh Antigravity CLI melalui `uv` dengan transport `stdio`, lalu meneruskan perintah ke socket plugin di QGIS Desktop.

---

## 2. Apa yang Dilakukan Installer MalasKerja

Ketika Anda menjalankan menu `[2] Instal QGIS MCP` atau `.\scripts\install-qgis-mcp.ps1`:

1. Memvalidasi URL HTTPS resmi `https://github.com/jjsantos01/qgis_mcp.git`.
2. Meng-clone repository ke `<Workspace>\QGIS\qgis_mcp` (default: `D:\MCP\QGIS\qgis_mcp`).
3. Menjalankan `uv sync` untuk menyiapkan dependensi Python pada lingkungan proyek `pyproject.toml`.
4. Mendeteksi instalasi QGIS Desktop dan profil aktif QGIS melalui `%APPDATA%\QGIS\QGIS3\profiles\profiles.ini` (fallback ke profil `default`).
5. Mem-backup plugin lama (jika ada) ke `<Workspace>\logs\backups\` sebelum menyalin folder `qgis_mcp_plugin` ke `<ProfilQGIS>\python\plugins\qgis_mcp_plugin`.
6. Menambahkan entri `qgis` pada `%USERPROFILE%\.gemini\config\mcp_config.json` dengan path absolut `uv.exe` dan `--directory <Workspace>\QGIS\qgis_mcp\src\qgis_mcp run qgis_mcp_server.py`.

---

## 3. Cara Mengaktifkan Server di QGIS Desktop

Instalasi script saja belum menyalakan socket server di dalam QGIS. Lakukan langkah berikut setiap kali ingin menggunakan QGIS MCP:

1. Buka (atau restart) **QGIS Desktop**.
2. Buka menu **Plugins** -> **Manage and Install Plugins...**.
3. Pilih tab **Installed**, cari **QGIS MCP**, lalu beri tanda centang untuk mengaktifkannya.
4. Buka menu **Plugins** -> **QGIS MCP** -> **QGIS MCP** (atau klik ikon panel QGIS MCP).
5. Klik tombol **Start Server**.
6. Jalankan `.\check-mcp.ps1` untuk memastikan status `QGIS MCP Socket (localhost:9876)` menunjukkan `PASS (TERHUBUNG)`.
7. Buka Antigravity CLI (`agy`) dan ketik `/mcp` untuk memastikan server `qgis` aktif.

---

## 4. Contoh Penggunaan di Antigravity CLI

Setelah server aktif di QGIS Desktop dan terhubung di `agy`, Anda dapat meminta Antigravity untuk:
- Memeriksa informasi proyek dan layer yang sedang terbuka di QGIS.
- Menambahkan layer vektor/raster dari file lokal.
- Menjalankan algoritma Processing QGIS atau merender peta proyek.
- Menyimpan proyek QGIS setelah modifikasi selesai.

---

## 5. Catatan Port & Keamanan

- Plugin mendengarkan secara lokal pada `127.0.0.1:9876` (bukan terbuka ke internet).
- Jika port `9876` bentrok dengan aplikasi lain, variabel lingkungan `QGIS_MCP_PORT` dan pengaturan port pada plugin QGIS dapat disesuaikan agar keduanya menggunakan port yang sama.
