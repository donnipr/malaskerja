# Panduan Pemecahan Masalah (Troubleshooting)

Dokumen ini merangkum kendala umum saat memasang atau menjalankan MCP MalasKerja pada Windows dan cara menyelesaikannya.

## 1. PowerShell Menolak Menjalankan Script (`ExecutionPolicy`)

**Gejala:** Muncul pesan `cannot be loaded because running scripts is disabled on this system`.

**Solusi:** Jalankan dengan bypass khusus proses (tidak mengubah kebijakan permanen komputer):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

---

## 2. Perbedaan Status "TERKONFIGURASI" vs "TERHUBUNG" di `check-mcp.ps1`

`check-mcp.ps1` memisahkan dua hal penting:
- **Terkonfigurasi:** Entri server sudah tertulis valid di `%USERPROFILE%\.gemini\config\mcp_config.json` dan file/folder pendukung tersedia.
- **Benar-benar Terhubung:**
  - Untuk **QGIS MCP**, `check-mcp.ps1` memeriksa apakah port TCP `127.0.0.1:9876` sedang aktif didengarkan oleh plugin QGIS Desktop.
  - Untuk **Excel MCP**, **PowerPoint MCP**, dan **Filesystem MCP**, server berjalan dengan transport **Stdio on-demand** yang dinyalakan langsung oleh Antigravity CLI. Verifikasi koneksi live dilakukan dengan menjalankan `/mcp` di dalam `agy`.

---

## 3. QGIS MCP Terkonfigurasi tetapi Gagal Terhubung (`localhost:9876`)

**Penyebab umum:**
1. QGIS Desktop belum dibuka atau plugin **QGIS MCP** belum dinyalakan.
2. Tombol **Start Server** di panel `Plugins -> QGIS MCP -> QGIS MCP` belum diklik.
3. Konflik port `9876` (misalnya dipakai oleh `blender-mcp` atau layanan lain).

**Solusi:**
1. Buka QGIS Desktop -> `Plugins` -> `Manage and Install Plugins...` -> tab `Installed` -> centang **QGIS MCP**.
2. Buka `Plugins` -> `QGIS MCP` -> `QGIS MCP` -> klik **Start Server**.
3. Periksa port aktif di PowerShell:
   ```powershell
   netstat -ano | Select-String "9876"
   ```
4. Jalankan ulang `.\check-mcp.ps1` untuk memastikan status berubah menjadi `PASS`.

---

## 4. PowerPoint MCP Gagal Start di Windows

**Penyebab umum:**
1. Node.js yang terpasang adalah versi **32-bit (ia32)**, bukan **x64**.
2. Microsoft PowerPoint Desktop belum terpasang atau COM Automation diblokir.
3. Antigravity CLI dijalankan dari sesi non-interaktif/service yang tidak memiliki akses desktop Windows.

**Solusi:**
1. Periksa arsitektur Node.js:
   ```powershell
   node -p "process.arch"
   ```
   Hasil wajib `x64`. Jika bukan, instal Node.js LTS x64.
2. Pastikan Microsoft PowerPoint Desktop dapat dibuka secara normal.
3. Pastikan versi paket tetap terpin di `@sbroenne/mcp-server-powerpoint@0.3.5` (jangan ubah versi tanpa uji kompatibilitas).

---

## 5. Excel MCP Error Payload Terlalu Besar / Timeout

**Penyebab:** Sheet Excel sangat besar sehingga melebihi batas sel per halaman.

**Solusi:** Nilai default `EXCEL_MCP_PAGING_CELLS_LIMIT` adalah `4000`. Anda dapat menurunkannya (mis. `2000` atau `1000`) saat menjalankan ulang installer Excel:

```powershell
.\scripts\install-excel-mcp.ps1 -WorkspacePath "D:\MCP" -PagingCellsLimit "2000"
```

---

## 6. File `mcp_config.json` Rusak atau Tidak Valid JSON

**Solusi:** Jalankan:

```powershell
.\configure-mcp.ps1 -WorkspacePath "D:\MCP"
```

Script akan mem-backup file lama yang rusak ke `<Workspace>\logs\backups\` lalu membangun ulang konfigurasi JSON yang valid tanpa BOM (UTF-8 No-BOM).

Jika Anda ingin memulihkan backup secara manual, cari file terbaru di `<Workspace>\logs\backups\mcp_config-*.json` dan salin kembali ke `%USERPROFILE%\.gemini\config\mcp_config.json`.

---

## 7. `uv` Tidak Ditemukan Setelah Instalasi Baru

**Penyebab:** Terminal PowerShell yang sedang terbuka belum memuat ulang variabel `PATH` yang baru.

**Solusi:** Tutup dan buka ulang jendela PowerShell baru, lalu jalankan `uv --version` dan `.\configure-mcp.ps1` agar path absolut `uv.exe` terdeteksi dan tercatat di `mcp_config.json`.
