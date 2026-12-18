# Setup withkai untuk perangkat lain

Dokumen ini merangkum konfigurasi withkai yang ditemukan pada perangkat sumber. Simpan di repo agar pengaturan dapat diterapkan secara konsisten di perangkat lain. **File Markdown ini adalah panduan, bukan file konfigurasi yang dimuat otomatis oleh withkai.**

## Prasyarat

1. Instal withkai sesuai petunjuk di <https://withkai.im/cli> dan masuk dengan akun masing-masing.
2. Konfigurasi berikut bersifat global untuk pengguna perangkat, bukan otomatis berlaku hanya karena repo di-clone.
3. Jangan masukkan token, API key, kredensial OAuth, atau file sesi ke repo.

## Server MCP

Perangkat sumber memiliki dua server MCP berikut. Tambahkan di perangkat baru:

```sh
withkai mcp add cloudflare --global --url 'https://mcp.cloudflare.com/mcp'
withkai mcp add supabase --global --url 'https://mcp.supabase.com/mcp?project_ref=pmcvcymtexbenufozqys&features=docs%2Caccount%2Cdatabase%2Cdebugging%2Cdevelopment%2Cfunctions%2Cbranching%2Cfeedback%2Cnotebooks'
withkai mcp list
```

Jika perlu autentikasi, jalankan `/mcps` di withkai, pilih server, lalu masuk. Setiap pengguna harus memiliki akses yang sesuai; URL Supabase di atas menunjuk ke proyek yang sama dengan perangkat sumber. Ganti `project_ref` jika ingin memakai proyek lain. Pada saat dokumen ini dibuat, kedua server berstatus terhubung pada perangkat sumber.

Alternatif: konfigurasi server saat ini berada di `~/.config/withkai/withkai.json` (atau `$XDG_CONFIG_HOME/withkai/withkai.json`). CLI di atas lebih aman untuk mempertahankan pengaturan yang sudah ada.

## Preferensi terminal

Pengaturan terminal perangkat sumber berada di `~/.config/withkai/cli.json` (atau `$XDG_CONFIG_HOME/withkai/cli.json`). Untuk perangkat baru, gabungkan properti berikut dengan konfigurasi yang sudah ada; jangan menimpa pengaturan lain yang masih dibutuhkan.

```json
{
  "$schema": "https://withkai.im/cli/schema/cli.json",
  "session": {
    "sidebar": "auto",
    "scrollbar": true,
    "markdown": "rendered",
    "grouping": "auto",
    "permissions": "prompt"
  },
  "theme": { "name": "github", "mode": "dark" },
  "animations": true,
  "tabs": { "mode": "on", "layout": "vertical", "scope": "cwd", "indicators": "status" },
  "diffs": { "view": "auto" },
  "attention": { "notifications": true, "sound": true },
  "debug": { "devtools": true, "turn_tokens": true, "timing": true },
  "experimental": { "new-designs": false, "client-mcp": false }
}
```

Preferensi ini disalin dari perangkat sumber; dukungan tiap opsi dapat bergantung pada versi withkai. Pengaturan CLI bersifat global, terpisah dari konfigurasi proyek.

## Skill

Dalam sesi sumber tersedia skill bawaan berikut:

- `find-skills`
- `report`
- `supabase`
- `supabase-postgres-best-practices`
- `supabase-server`
- `withkai`

Daftar ini adalah inventaris skill yang tersedia dalam sesi, **bukan salinan isi atau jaminan ketersediaan** di instalasi/perangkat lain. Tidak ditemukan file `SKILL.md` pada lokasi global yang diperiksa (`~/.config/withkai` dan `~/.withkai`), maupun `.withkai` di folder Projects. Skill khusus di lokasi lain belum diaudit. Untuk menggunakan skill yang tidak tersedia pada perangkat baru, pasang atau sediakan sumber skill tersebut secara terpisah; dokumen ini tidak menginstalnya.

## Verifikasi

- Jalankan `withkai mcp list` dan pastikan kedua server berstatus terhubung setelah autentikasi.
- Buka withkai dan periksa tampilan serta preferensi terminal.
- Pastikan skill yang dibutuhkan tersedia dalam instalasi baru. Perubahan konfigurasi dimuat ulang otomatis; gunakan `/reload` bila perlu.
