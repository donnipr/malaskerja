# Panduan Excel MCP

Dokumen ini menjelaskan konfigurasi, persyaratan, dan penggunaan **Excel MCP** (`@negokaz/excel-mcp-server`) bersama Filesystem MCP (`excel-files`) pada **MalasKerja**.

## 1. Spesifikasi Paket & Konfigurasi

- **Paket npm:** `@negokaz/excel-mcp-server`
- **Command:** `cmd`
- **Arguments:** `/c npx --yes @negokaz/excel-mcp-server`
- **Environment:** `EXCEL_MCP_PAGING_CELLS_LIMIT=4000`
- **Server Filesystem Pendamping:** `excel-files` (akses terbatas hanya pada `<Workspace>\EXCEL`)

Contoh konfigurasi yang dihasilkan di `%USERPROFILE%\.gemini\config\mcp_config.json`:

```json
{
  "mcpServers": {
    "excel": {
      "command": "cmd",
      "args": ["/c", "npx", "--yes", "@negokaz/excel-mcp-server"],
      "env": {
        "EXCEL_MCP_PAGING_CELLS_LIMIT": "4000"
      }
    },
    "excel-files": {
      "command": "cmd",
      "args": [
        "/c",
        "npx",
        "--yes",
        "@modelcontextprotocol/server-filesystem",
        "D:\\MCP\\EXCEL"
      ]
    }
  }
}
```

---

## 2. Persyaratan

- **Node.js:** Versi 20.x atau lebih baru (disarankan Node.js LTS x64).
- **npm / npx:** Tersedia bersama instalasi Node.js.
- **Microsoft Excel Desktop (Windows):**
  - Operasi dasar membaca/menulis nilai, rumus, dan membuat sheet pada `.xlsx`, `.xlsm`, `.xltx`, `.xltm` dapat berjalan tanpa Excel terbuka.
  - Fitur khusus Windows seperti **Live Editing** (via OLE Automation) dan **Screen Capture** sheet memerlukan **Microsoft Excel Desktop**.

---

## 3. Struktur Folder Kerja Excel

Default di `D:\MCP\EXCEL\`:

```text
D:\MCP\EXCEL\
├── input\     # Letakkan file Excel mentah/sumber di sini
├── output\    # Hasil pengolahan atau file baru dari MCP
├── backup\    # Salinan cadangan workbook sebelum diedit
└── reports\   # Laporan ringkasan atau hasil analisis
```

Demi keamanan, server `excel-files` hanya diizinkan mengakses folder `<Workspace>\EXCEL` dan subfoldernya, bukan seluruh drive.

---

## 4. Menyesuaikan `EXCEL_MCP_PAGING_CELLS_LIMIT`

Variabel `EXCEL_MCP_PAGING_CELLS_LIMIT` membatasi jumlah sel maksimal yang dibaca dalam satu operasi paging agar tidak membebani konteks AI. Default MalasKerja adalah `4000`. Jika bekerja dengan workbook sangat besar dan mengalami timeout, turunkan nilainya:

```powershell
.\scripts\install-excel-mcp.ps1 -WorkspacePath "D:\MCP" -PagingCellsLimit "2000"
```
