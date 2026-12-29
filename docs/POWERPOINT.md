# Panduan PowerPoint MCP

Dokumen ini menjelaskan persyaratan, konfigurasi, kebijakan versi terpin, dan penggunaan **PowerPoint MCP** (`@sbroenne/mcp-server-powerpoint@0.3.5`) bersama Filesystem MCP (`powerpoint-files`) pada **MalasKerja**.

## 1. Spesifikasi Paket & Konfigurasi

- **Paket npm:** `@sbroenne/mcp-server-powerpoint@0.3.5` (versi dipin demi stabilitas)
- **Command:** `cmd`
- **Arguments:** `/c npx --yes @sbroenne/mcp-server-powerpoint@0.3.5`
- **Server Filesystem Pendamping:** `powerpoint-files` (akses terbatas hanya pada `<Workspace>\POWERPOINT`)

Contoh konfigurasi yang dihasilkan di `%USERPROFILE%\.gemini\config\mcp_config.json`:

```json
{
  "mcpServers": {
    "powerpoint": {
      "command": "cmd",
      "args": ["/c", "npx", "--yes", "@sbroenne/mcp-server-powerpoint@0.3.5"]
    },
    "powerpoint-files": {
      "command": "cmd",
      "args": [
        "/c",
        "npx",
        "--yes",
        "@modelcontextprotocol/server-filesystem",
        "D:\\MCP\\POWERPOINT"
      ]
    }
  }
}
```

---

## 2. Persyaratan Wajib

1. **Windows 10 atau Windows 11 64-bit (x64)** dengan sesi desktop interaktif.
2. **Node.js x64** (bukan 32-bit `ia32`). Verifikasi dengan `node -p "process.arch"` harus menghasilkan `x64`.
3. **Microsoft PowerPoint Desktop** (2016 atau lebih baru / Microsoft 365). Server ini mengendalikan instance Microsoft PowerPoint secara langsung melalui **Windows COM Automation**.
4. **Tidak memerlukan instalasi .NET SDK terpisah:** Jalur npm `@sbroenne/mcp-server-powerpoint@0.3.5` sudah menyertakan runtime native wrapper untuk Windows x64.

---

## 3. Struktur Folder Kerja PowerPoint

Default di `D:\MCP\POWERPOINT\`:

```text
D:\MCP\POWERPOINT\
├── input\     # Template (.pptx/.potx), bahan teks, atau aset gambar
├── output\    # Presentasi hasil generate/edit dari MCP
├── backup\    # Salinan cadangan presentasi sebelum diubah
└── reports\   # Ekspor gambar slide (PNG/PDF) untuk verifikasi tata letak
```

---

## 4. Kebijakan Update Versi PowerPoint MCP

`update.ps1` **tidak akan pernah memperbarui versi `@sbroenne/mcp-server-powerpoint` secara otomatis** dari `0.3.5`. Script hanya melaporkan jika ada versi baru di npm registry.

Alasan: perubahan major/minor pada wrapper COM Automation dapat memengaruhi kompatibilitas argumen atau perilaku PowerPoint Desktop. Uji versi baru secara terpisah sebelum mengubah versi terpin secara manual.

---

## 5. Kemampuan Utama

Melalui PowerPoint MCP, Antigravity CLI dapat membantu:
- Membuat, membuka, menerapkan template, dan menyimpan presentasi `.pptx`.
- Mengelola slide, layout, latar belakang, shape, text frame, tabel, grafik (chart), SmartArt, gambar, catatan pembicara, dan transisi.
- Mengekspor slide ke PNG/PDF untuk verifikasi visual tata letak.
