# Panduan Instalasi MalasKerja

Panduan ini menjelaskan langkah lengkap memasang **MalasKerja** pada komputer Windows 10 atau Windows 11 64-bit baru untuk digunakan bersama **Antigravity CLI (`agy`)**.

## 1. Persyaratan Lingkungan

| Komponen | Kebutuhan Minimum | Wajib / Opsional |
| :--- | :--- | :--- |
| **Sistem Operasi** | Windows 10 atau Windows 11 64-bit (x64) | Wajib |
| **PowerShell** | Windows PowerShell 5.1 atau PowerShell 7+ | Wajib |
| **Antigravity CLI** | `agy` terpasang dan sudah login | Wajib |
| **Node.js & npm** | Node.js LTS 20+ **x64** (beserta `npm` & `npx`) | Wajib untuk Excel, PowerPoint, Filesystem MCP |
| **Git** | Git for Windows | Wajib untuk QGIS MCP |
| **uv** | Astral `uv` | Wajib untuk QGIS MCP |
| **QGIS Desktop** | QGIS 3.x / LTR Desktop | Wajib jika memakai QGIS MCP |
| **Microsoft Excel Desktop** | Excel 2016+ / Microsoft 365 Desktop | Disarankan (wajib untuk Live Editing & Screen Capture) |
| **Microsoft PowerPoint Desktop** | PowerPoint 2016+ / Microsoft 365 Desktop | Wajib jika memakai PowerPoint MCP |

> **Catatan Hak Akses:** Jalankan installer menggunakan akun Windows biasa yang sehari-hari digunakan untuk menjalankan Antigravity CLI dan QGIS Desktop. Jangan jalankan sebagai Administrator kecuali saat winget memintanya untuk pemasangan aplikasi sistem.

---

## 2. Mengunduh & Memeriksa Script Sebelum Dijalankan

Demi keamanan, selalu periksa isi script sebelum menjalankannya:

```powershell
git clone https://github.com/<USERNAME_GITHUB>/malaskerja.git
cd malaskerja

# Periksa daftar file dan isi script sebelum eksekusi
Get-ChildItem -Recurse
Get-Content .\install.ps1 | Select-Object -First 60
```

---

## 3. Simulasi Aman (Mode Dry-Run)

Sebelum melakukan perubahan apa pun pada komputer Anda, uji terlebih dahulu dengan mode `-DryRun`:

```powershell
.\install.ps1 -DryRun
```

Pada mode `-DryRun`, installer akan menampilkan seluruh rencana pembuatan folder, unduhan, dan pratinjau JSON tanpa menulis file apa pun ke sistem maupun mengubah `%USERPROFILE%\.gemini\config\mcp_config.json`.

---

## 4. Instalasi Interaktif

Jalankan installer utama:

```powershell
.\install.ps1
```

Jika PowerShell menampilkan kebijakan eksekusi (*ExecutionPolicy*), jalankan khusus untuk proses saat ini saja:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

### Langkah-langkah di Dalam Installer

1. **Pilih Lokasi Workspace:** Default adalah `D:\MCP`. Anda dapat menggantinya ke folder lain (mis. `C:\Users\<NamaAnda>\MCP`), selama bukan root drive (`C:\`, `D:\`) atau folder sistem Windows.
2. **Pilih Menu:**
   - Pilih `[1] Instal Semua MCP` untuk memasang seluruh paket (QGIS, Excel, PowerPoint, Filesystem) sekaligus memeriksa dependensi.
   - Atau pilih `[2]`–`[5]` untuk memasang MCP tertentu saja.
3. **Persetujuan Pengguna:** Setiap pemasangan dan penulisan konfigurasi meminta konfirmasi terlebih dahulu.
4. **Backup Otomatis:** File `%USERPROFILE%\.gemini\config\mcp_config.json` lama (jika ada) di-backup otomatis ke `<Workspace>\logs\backups\` sebelum digabungkan. Seluruh MCP lain milik Anda tetap dipertahankan.

---

## 5. Instalasi Non-Interaktif (Otomatisasi)

Anda juga dapat memanggil script secara langsung dengan parameter:

```powershell
# Instal semua MCP dengan workspace kustom
.\install.ps1 -WorkspacePath "E:\WorkMCP" -Action All

# Jalankan diagnostik saja
.\check-mcp.ps1 -WorkspacePath "D:\MCP"

# Perbaiki atau regenerasi mcp_config.json saja
.\configure-mcp.ps1 -WorkspacePath "D:\MCP"
```

---

## 6. Verifikasi Setelah Instalasi

1. Jalankan alat diagnostik MalasKerja:
   ```powershell
   .\check-mcp.ps1
   ```
2. Jika menggunakan QGIS MCP, aktifkan plugin di QGIS Desktop dan klik **Start Server** (lihat [docs/QGIS.md](QGIS.md)).
3. Buka Antigravity CLI:
   ```powershell
   agy
   ```
4. Di dalam sesi `agy`, jalankan perintah:
   ```text
   /mcp
   ```
   Pastikan server `qgis`, `excel`, `powerpoint`, `excel-files`, dan `powerpoint-files` tampil dan terhubung.
