# Kebijakan Keamanan MalasKerja (Security Policy)

Keamanan dan integritas data pengguna adalah prioritas utama **MalasKerja**.

## Prinsip Keamanan yang Diterapkan

1. **Tidak Menyimpan Kredensial:** MalasKerja tidak pernah meminta, menyimpan, atau mencatat API key, token autentikasi, maupun kata sandi pengguna.
2. **Tanpa Telemetri / Pengiriman Data Eksternal:** Tidak ada data konfigurasi, path file, atau berkas kerja pengguna yang dikirim ke server eksternal mana pun.
3. **Pembatasan Ketat Filesystem MCP:**
   - Server `excel-files` hanya diberi akses ke `<Workspace>\EXCEL`.
   - Server `powerpoint-files` hanya diberi akses ke `<Workspace>\POWERPOINT`.
   - Validator `Test-SafeWorkspacePath` secara eksplisit menolak root drive (mis. `C:\`, `D:\`), path traversal (`..`), path UNC, dan folder sistem Windows (`Windows`, `Program Files`, root profil pengguna).
4. **Hanya HTTPS & Validasi Paket:**
   - Sumber QGIS MCP divalidasi hanya melalui `https://github.com/jjsantos01/qgis_mcp.git`.
   - Paket npm divalidasi formatnya terhadap spesifikasi resmi sebelum diproses.
5. **Mode Simulasi (`-DryRun`) & Konfirmasi Eksplisit:**
   - Seluruh script instalasi, konfigurasi, update, dan uninstall mendukung `-DryRun`.
   - Tidak ada perubahan yang diterapkan tanpa persetujuan pengguna (kecuali flag `-Force` sengaja diberikan oleh pengguna sendiri).
6. **Backup Otomatis & Rollback:**
   - Sebelum memodifikasi `mcp_config.json` atau plugin QGIS lama, backup bertimestamp selalu dibuat di `<Workspace>\logs\backups\`.
   - Jika validasi JSON pasca-penulisan gagal, file konfigurasi otomatis dikembalikan dari backup.
7. **Perlindungan Konfigurasi & File Pengguna:**
   - Merge JSON dilakukan lewat parser PowerShell, bukan manipulasi teks biasa, sehingga MCP lain milik pengguna tetap utuh.
   - `uninstall.ps1` hanya menghapus entri milik MalasKerja (`qgis`, `excel`, `powerpoint`, `excel-files`, `powerpoint-files`) dan tidak pernah menghapus file kerja maupun aplikasi desktop.

## Verifikasi Script Sebelum Menjalankan

Sebelum menjalankan script dari GitHub:
1. Unduh repository dengan `git clone` dan tinjau file `.ps1` secara langsung (hindari menjalankan script remote langsung via `irm | iex` tanpa meninjau isinya).
2. Jalankan `.\install.ps1 -DryRun` terlebih dahulu untuk memverifikasi seluruh aksi yang akan dilakukan.

## Melaporkan Kerentanan Keamanan

Jika Anda menemukan celah keamanan pada script atau konfigurasi MalasKerja:
1. Jangan mempublikasikan detail eksploitasi secara terbuka di issue publik.
2. Laporkan melalui fitur **GitHub Security Advisories** (tab **Security** -> **Report a vulnerability**) pada repository ini.
3. Sertakan versi MalasKerja, versi Windows & PowerShell, langkah reproduksi, serta dampak yang ditemukan.
