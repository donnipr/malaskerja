# Panduan Kontribusi MalasKerja

Terima kasih atas minat Anda untuk berkontribusi pada **MalasKerja**!

## Cara Berkontribusi

1. **Fork** repository ini dan buat branch baru dari `main`:
   ```powershell
   git checkout -b feat/nama-fitur-anda
   ```
2. **Ikuti Standar Kode PowerShell MalasKerja:**
   - Wajib kompatibel dengan **Windows PowerShell 5.1** dan **PowerShell 7+** (hindari operator khusus PS 7 seperti `??`, `?.`, `&&`, `||`, atau `Join-Path` dengan lebih dari 2 argumen).
   - Aktifkan `Set-StrictMode -Version Latest`.
   - Gunakan helper `Write-Utf8NoBomFile` untuk menulis file JSON agar bebas dari UTF-8 BOM.
   - Setiap operasi perubahan wajib mendukung `-DryRun`, membuat backup, dan meminta konfirmasi pengguna.
   - Jangan pernah menambahkan hardcode username, path spesifik mesin, kredensial, atau akses root drive.
3. **Uji Perubahan Anda Sebelum Pull Request:**
   - Pastikan validasi sintaks PowerShell (AST parser) lolos tanpa error pada semua file `.ps1`.
   - Pastikan `config/mcp-template.json` valid JSON.
   - Jalankan simulasi pada direktori sementara (jangan menguji langsung ke `%USERPROFILE%\.gemini\config\mcp_config.json` produksi).
4. **Kirim Pull Request** dengan penjelasan singkat mengenai perubahan, alasan, dan hasil pengujian yang telah dilakukan.

## Pelaporan Bug & Permintaan Fitur

Saat membuka Issue baru, sertakan:
- Versi Windows & arsitektur (contoh: Windows 11 24H2 x64).
- Versi PowerShell (`$PSVersionTable.PSVersion`).
- Output dari `.\check-mcp.ps1` (pastikan tidak ada informasi sensitif).
- Langkah reproduksi yang jelas.
