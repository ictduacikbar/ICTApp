# Rancangan Implementasi Website Dinamis ICT Club
## Konten Profil & Galeri dengan R2 + Supabase

> **Status:** Rancangan lengkap siap implementasi  
> **Tanggal:** 2 Desember 2026  
> **Target:** Website profil (`index-modern.html`) dan galeri (`galeri-modern.html`) mengambil data dari backend, dengan panel admin di ICTApp untuk mengelola konten.

---

## Keputusan Teknis yang Sudah Dikunci

| Aspek | Keputusan |
|---|---|
| **Storage foto** | Cloudflare R2 (public bucket + custom domain) |
| **Custom domain** | `media.ictclubsmkn2cikbar.web.id` (belum dibuat) |
| **Akses baca foto** | Public via custom domain, upload hanya lewat Worker |
| **Metadata** | Supabase (tabel `website_members`, `website_gallery`) |
| **API** | RPC Supabase, diakses dari Worker via direct fetch |
| **Hak kelola** | Pengurus dan pelatih (validasi `private.staff_`) |
| **Konversi gambar** | Di browser sebelum upload (browser-image-compression) |
| **Target ukuran** | Foto penuh max 1600px, thumbnail 600px, format WebP quality 80% |
| **Migrasi aset lama** | Pindah ke R2, salinan lama tetap di repo sebagai fallback |
| **Worker source** | Tidak ada di repo, deployed manual dari dashboard |
| **Migration** | Campuran CLI dan SQL Editor dashboard |

---

## Arsitektur Alur Data

```
┌─────────────────────────────────────────────────────────────────┐
│  FRONTEND WEBSITE (GitHub Pages)                                │
│  - index-modern.html (profil & struktur organisasi)             │
│  - galeri-modern.html (galeri kegiatan)                         │
└───────────────┬─────────────────────────────────────────────────┘
                │
                │ GET /api/public/members
                │ GET /api/public/gallery
                ▼
┌─────────────────────────────────────────────────────────────────┐
│  CLOUDFLARE WORKER                                              │
│  - Route publik: forward ke Supabase RPC                        │
│  - Route admin: auth + upload R2 + CRUD via RPC                 │
└───────┬────────────────────────────────┬────────────────────────┘
        │                                │
        │ RPC via HTTP                   │ R2 Binding
        ▼                                ▼
┌──────────────────┐          ┌──────────────────────────────┐
│  SUPABASE        │          │  CLOUDFLARE R2               │
│  - RPC functions │          │  Bucket: ictclub-website-... │
│  - website_      │          │  - members/{uuid}-{slug}.webp│
│    members       │          │  - gallery/full/...          │
│  - website_      │          │  - gallery/thumb/...         │
│    gallery       │          │                              │
└──────────────────┘          └──────────────────────────────┘
        ▲                                ▲
        │                                │
        │ POST /api/admin/...            │
        │ (auth + p_device)              │
        │                                │
┌───────┴────────────────────────────────┴────────────────────────┐
│  ICTApp (PWA)                                                   │
│  Menu baru: "Konten Website"                                    │
│  - Tab: Struktur & Anggota                                      │
│  - Tab: Galeri                                                  │
│  Upload form → compress di browser → Worker → R2 + Supabase     │
└─────────────────────────────────────────────────────────────────┘
```

---

## Pembagian Fase Implementasi

### Legend
- ✅ **BISA DIKERJAKAN OLEH AI (saya)**: membuat/edit file code, SQL, konfigurasi
- ⚙️ **MANUAL (Anda)**: setup infrastruktur, deploy, konfigurasi dashboard
- 🔄 **KOLABORASI**: saya buat draft, Anda review/deploy
- 🧪 **TESTING (Anda)**: verifikasi hasil implementasi

---

## FASE 0 — Persiapan Infrastruktur

**Target:** Setup bucket R2, subdomain, dan binding Worker.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 0.1 | Buat bucket R2 `ictclub-website-media` | ⚙️ Manual | Di Cloudflare Dashboard → R2 → Create Bucket |
| 0.2 | Set bucket menjadi **public** | ⚙️ Manual | Settings → Public Access → Allow |
| 0.3 | Buat subdomain `media.ictclubsmkn2cikbar.web.id` | ⚙️ Manual | Cloudflare DNS → Add CNAME record → target bucket |
| 0.4 | Connect custom domain ke bucket | ⚙️ Manual | R2 bucket settings → Custom Domains → Add domain |
| 0.5 | Set CORS policy bucket | ⚙️ Manual | Allowed origins: `https://ictduacikbar.github.io`, `https://app.ictclubsmkn2cikbar.web.id`, Methods: GET, HEAD |
| 0.6 | Tambahkan R2 binding di Worker | ⚙️ Manual | Worker settings → Variables → R2 Bucket Bindings → Name: `MEDIA`, Bucket: `ictclub-website-media` |
| 0.7 | Set billing alert R2 | ⚙️ Manual | Cloudflare Billing → Notifications → R2 usage alert di 80% dari 10 GB |
| 0.8 | Test akses bucket dari Worker | ⚙️ Manual | Buat script test sederhana: `await env.MEDIA.put('test.txt', 'hello')`, lalu akses `https://media.ictclubsmkn2cikbar.web.id/test.txt` |

**Output Fase 0:**
- Bucket R2 aktif dan public
- Custom domain `media.ictclubsmkn2cikbar.web.id` resolves ke bucket
- Worker dapat menulis ke bucket via binding `env.MEDIA`

---

## FASE 1 — Database Schema & Migration

**Target:** Tambahkan tabel dan RPC di Supabase untuk konten website.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 1.1 | Buat migration file tabel | ✅ AI | File: `migration_website_tables.sql` berisi DDL `website_members` dan `website_gallery` + index + RLS |
| 1.2 | Buat file RPC publik | ✅ AI | File: `rpc_website_public.sql` berisi `website_members_public()` dan `website_gallery_public()` |
| 1.3 | Buat file RPC admin | ✅ AI | File: `rpc_website_admin.sql` berisi `website_member_list/save/delete` dan `website_gallery_list/save/delete` |
| 1.4 | Review migration files | 🔄 Kolaborasi | Anda review SQL sebelum run |
| 1.5 | Run migration tabel | ⚙️ Manual | Copy-paste `migration_website_tables.sql` ke Supabase SQL Editor → Run |
| 1.6 | Run migration RPC publik | ⚙️ Manual | Copy-paste `rpc_website_public.sql` ke SQL Editor → Run |
| 1.7 | Run migration RPC admin | ⚙️ Manual | Copy-paste `rpc_website_admin.sql` ke SQL Editor → Run |
| 1.8 | Test RPC publik | 🧪 Testing | Supabase SQL Editor: `SELECT * FROM website_members_public()` → harus return kosong tanpa error |
| 1.9 | Test RPC admin | 🧪 Testing | Dari ICTApp/Postman: panggil `website_member_list` dengan `p_device` valid → harus berhasil |

**Output Fase 1:**
- Tabel `public.website_members` dan `public.website_gallery` ada di database
- 6 RPC baru terdaftar dan berfungsi
- RPC publik dapat dipanggil tanpa auth
- RPC admin memvalidasi `private.staff_(p_device)`

**File yang dibuat (AI):**
- `sql/migration_website_tables.sql`
- `sql/rpc_website_public.sql`
- `sql/rpc_website_admin.sql`

---

## FASE 2 — Endpoint Worker

**Target:** Tambahkan route API di Worker untuk membaca konten dan upload media.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 2.1 | Buat helper Supabase RPC di Worker | ✅ AI | Function `callSupabaseRPC(env, functionName, params)` untuk direct HTTP fetch |
| 2.2 | Buat handler `GET /api/public/members` | ✅ AI | Forward ke RPC `website_members_public()`, return JSON dengan cache 5 menit |
| 2.3 | Buat handler `GET /api/public/gallery` | ✅ AI | Forward ke RPC `website_gallery_public()`, return JSON dengan cache 5 menit |
| 2.4 | Buat helper autentikasi admin | ✅ AI | Function `verifyAuth(request)` untuk validasi Bearer token Supabase |
| 2.5 | Buat handler `POST /api/admin/media/upload` | ✅ AI | Parse multipart, validasi file, kompresi (browser sudah compress), simpan ke R2, return path |
| 2.6 | Buat handler `DELETE /api/admin/media/:path` | ✅ AI | Validasi auth, hapus object dari R2 via `env.MEDIA.delete()` |
| 2.7 | Buat route mapping | ✅ AI | Tambahkan route di Worker routing logic |
| 2.8 | Review kode Worker | 🔄 Kolaborasi | Anda review sebelum deploy |
| 2.9 | Deploy Worker | ⚙️ Manual | Copy kode baru ke Cloudflare Workers dashboard → Save and Deploy |
| 2.10 | Test endpoint publik | 🧪 Testing | `curl https://api.ictclubsmkn2cikbar.web.id/api/public/members` → return `[]` |
| 2.11 | Test endpoint upload | 🧪 Testing | Postman/curl POST upload dengan auth → return `{ photo_path, photo_url }` |

**Output Fase 2:**
- Worker memiliki 4 endpoint baru:
  - `GET /api/public/members` ✅
  - `GET /api/public/gallery` ✅
  - `POST /api/admin/media/upload` ✅
  - `DELETE /api/admin/media/:path` ✅
- Upload file ke R2 berfungsi
- File dapat diakses via `https://media.ictclubsmkn2cikbar.web.id/...`

**File yang dibuat (AI):**
- `worker-code-additions.js` (kode baru untuk di-copy ke Worker)
- `worker-deployment-guide.md` (instruksi deploy)

---

## FASE 3 — Panel Admin di ICTApp

**Target:** Tambahkan menu "Konten Website" di ICTApp untuk CRUD anggota dan galeri.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 3.1 | Update konstanta menu | ✅ AI | Tambah `web: 'Konten Website'` di `M`, tambah `'web'` di `ROLEMENU.pelatih` dan `.pengurus` |
| 3.2 | Buat function `viewWeb()` | ✅ AI | Render tab "Struktur & Anggota" dan "Galeri" |
| 3.3 | Buat function `loadWebMembers()` | ✅ AI | Panggil RPC `website_member_list`, render daftar anggota |
| 3.4 | Buat function `editWebMember()` | ✅ AI | Modal form input data anggota + upload foto |
| 3.5 | Buat function `saveWebMember()` | ✅ AI | Upload foto ke Worker, simpan metadata via RPC `website_member_save` |
| 3.6 | Buat function `deleteWebMember()` | ✅ AI | Konfirmasi, panggil RPC `website_member_delete`, hapus foto via Worker |
| 3.7 | Buat function `loadWebGallery()` | ✅ AI | Panggil RPC `website_gallery_list`, render grid galeri |
| 3.8 | Buat function `editWebGallery()` | ✅ AI | Modal form input galeri + upload foto |
| 3.9 | Buat function `saveWebGallery()` | ✅ AI | Upload foto (kompresi 2x: full + thumb), simpan via RPC `website_gallery_save` |
| 3.10 | Buat function `deleteWebGallery()` | ✅ AI | Hapus metadata + foto full + thumb |
| 3.11 | Tambahkan library browser-image-compression | ✅ AI | Load via CDN: `https://cdn.jsdelivr.net/npm/browser-image-compression@2/dist/browser-image-compression.js` |
| 3.12 | Buat helper kompresi gambar | ✅ AI | Function `compressImage(file, maxWidth, quality)` |
| 3.13 | Update routing di `go()` | ✅ AI | Tambahkan case `'web'` → `viewWeb()` |
| 3.14 | Review perubahan ICTApp | 🔄 Kolaborasi | Anda review sebelum commit |
| 3.15 | Commit ke repo ICTApp | ⚙️ Manual | Git add, commit, push ke GitHub |
| 3.16 | Test di ICTApp lokal | 🧪 Testing | Buka ICTApp, login sebagai pengurus, menu "Konten Website" muncul |
| 3.17 | Test upload anggota | 🧪 Testing | Upload foto anggota, cek muncul di daftar dan tersimpan di R2 |
| 3.18 | Test upload galeri | 🧪 Testing | Upload foto galeri, cek ada thumbnail dan full image di R2 |

**Output Fase 3:**
- Menu "Konten Website" muncul untuk pengurus dan pelatih
- Tab "Struktur & Anggota" berfungsi: list, add, edit, delete, upload foto
- Tab "Galeri" berfungsi: list, add, edit, delete, upload foto (full + thumb)
- Foto langsung muncul di `media.ictclubsmkn2cikbar.web.id`

**File yang diubah (AI):**
- `index.html` → tambahan ~300-400 baris kode untuk modul Konten Website

---

## FASE 4 — Integrasi Frontend Website Profil

**Target:** `index-modern.html` membaca data anggota dari API, bukan hardcoded.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 4.1 | Buat function `loadMembers()` | ✅ AI | Fetch `GET /api/public/members`, render ke DOM |
| 4.2 | Buat function `renderMemberCard(member)` | ✅ AI | Generate HTML button dengan semua atribut `data-*` untuk lightbox |
| 4.3 | Update container struktur organisasi | ✅ AI | Ganti isi `<div class="structure">` dengan placeholder, panggil `loadMembers()` on DOMContentLoaded |
| 4.4 | Tambahkan fallback ke data statis | ✅ AI | Jika fetch gagal, tampilkan HTML hardcoded yang sekarang |
| 4.5 | Tambahkan empty state | ✅ AI | Jika API return `[]`, tampilkan "Belum ada data anggota" |
| 4.6 | Review perubahan | 🔄 Kolaborasi | Anda review sebelum commit |
| 4.7 | Commit ke repo website | ⚙️ Manual | Git add, commit, push `index-modern.html` ke `ictduacikbar.github.io` |
| 4.8 | Test di browser | 🧪 Testing | Buka `https://ictduacikbar.github.io/index-modern.html`, cek anggota muncul |
| 4.9 | Test lightbox popup | 🧪 Testing | Klik anggota → popup muncul dengan foto, nama, jabatan, kutipan, moto |
| 4.10 | Test navigasi prev/next | 🧪 Testing | Di lightbox, tombol prev/next berfungsi |
| 4.11 | Test filter role | 🧪 Testing | Filter "Pengurus Inti" / "Ketua Divisi" berfungsi |
| 4.12 | Test fallback offline | 🧪 Testing | Matikan API → website tetap tampil dengan data statis |

**Output Fase 4:**
- Website profil menampilkan anggota secara dinamis
- Lightbox popup tetap berfungsi seperti sebelumnya
- Filter role berfungsi
- Fallback ke data statis jika API gagal

**File yang diubah (AI):**
- `index-modern.html` → tambahan ~100 baris JavaScript

---

## FASE 5 — Integrasi Frontend Galeri

**Target:** `galeri-modern.html` membaca data galeri dari API, bukan hardcoded.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 5.1 | Buat function `loadGallery()` | ✅ AI | Fetch `GET /api/public/gallery`, render ke grid |
| 5.2 | Buat function `renderGalleryCard(item)` | ✅ AI | Generate HTML button dengan `data-*`, thumbnail di grid |
| 5.3 | Update container galeri | ✅ AI | Ganti isi `#gallery-grid` dengan render dinamis |
| 5.4 | Tambahkan fallback ke data statis | ✅ AI | Jika fetch gagal, tampilkan HTML hardcoded |
| 5.5 | Tambahkan empty state | ✅ AI | Jika API return `[]`, tampilkan "Belum ada galeri" |
| 5.6 | Pastikan lightbox pakai foto full | ✅ AI | Lightbox pakai `data-photo` (full image URL), bukan thumb |
| 5.7 | Review perubahan | 🔄 Kolaborasi | Anda review sebelum commit |
| 5.8 | Commit ke repo website | ⚙️ Manual | Git add, commit, push `galeri-modern.html` |
| 5.9 | Test di browser | 🧪 Testing | Buka galeri, thumbnail muncul di grid |
| 5.10 | Test lightbox | 🧪 Testing | Klik foto → popup muncul dengan foto full size + judul + deskripsi |
| 5.11 | Test filter kategori | 🧪 Testing | Filter "Kegiatan", "Programming", dll berfungsi |
| 5.12 | Test pencarian | 🧪 Testing | Search box filter judul dan deskripsi |
| 5.13 | Test view grid/list | 🧪 Testing | Toggle grid/list berfungsi |
| 5.14 | Test counter dan dots | 🧪 Testing | Lightbox counter "1 / 6" dan dots navigation berfungsi |

**Output Fase 5:**
- Galeri menampilkan data dinamis dari API
- Thumbnail muncul di grid (hemat bandwidth)
- Lightbox menampilkan foto full size
- Filter, pencarian, dan view toggle berfungsi
- Fallback ke data statis jika API gagal

**File yang diubah (AI):**
- `galeri-modern.html` → tambahan ~100 baris JavaScript

---

## FASE 6 — Migrasi Konten Awal

**Target:** Pindahkan 7 foto anggota dan 6 foto galeri yang sekarang hardcoded ke R2.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 6.1 | Buat script migrasi foto anggota | ✅ AI | Bash/Node script untuk upload foto via API |
| 6.2 | Buat data seed anggota | ✅ AI | JSON/SQL berisi 7 anggota dengan member_key, name, position, quote, motto, sort_order |
| 6.3 | Buat data seed galeri | ✅ AI | JSON/SQL berisi 6 item galeri dengan title, description, category, event_date |
| 6.4 | Review script migrasi | 🔄 Kolaborasi | Anda review sebelum run |
| 6.5 | Run upload foto anggota | ⚙️ Manual | Execute script upload dengan auth token Anda |
| 6.6 | Insert metadata anggota ke Supabase | ⚙️ Manual | Via SQL Editor atau panel ICTApp setelah foto terupload |
| 6.7 | Run upload foto galeri | ⚙️ Manual | Execute script upload galeri |
| 6.8 | Insert metadata galeri ke Supabase | ⚙️ Manual | Via SQL Editor atau panel ICTApp |
| 6.9 | Verifikasi file di R2 | 🧪 Testing | Akses `https://media.ictclubsmkn2cikbar.web.id/members/` dan `/gallery/` manual |
| 6.10 | Test RPC publik | 🧪 Testing | Panggil `website_members_public()` → return 7 rows |
| 6.11 | Test website profil | 🧪 Testing | Buka website → 7 anggota muncul dengan foto dari R2 |
| 6.12 | Test website galeri | 🧪 Testing | Buka galeri → 6 foto muncul dari R2 |

**Output Fase 6:**
- 7 foto anggota + metadata tersimpan di R2 dan Supabase
- 6 foto galeri (full + thumb) + metadata tersimpan
- Website profil dan galeri menampilkan konten nyata
- File lama di `assets/team/` dan `assets/gallery/` tetap ada sebagai backup

**File yang dibuat (AI):**
- `migration/upload-members.sh` atau `.js`
- `migration/seed-members.sql`
- `migration/seed-gallery.sql`
- `migration/README.md` (panduan manual run)

---

## FASE 7 — Testing Menyeluruh

**Target:** Verifikasi semua fitur berfungsi end-to-end.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 7.1 | Test akses publik tanpa auth | 🧪 Testing | Anon dapat membaca API publik dan melihat website |
| 7.2 | Test akses admin tanpa auth | 🧪 Testing | Request ke endpoint admin tanpa token → HTTP 401 |
| 7.3 | Test akses admin dengan token peserta | 🧪 Testing | Peserta tidak bisa akses menu "Konten Website" |
| 7.4 | Test upload file non-gambar | 🧪 Testing | Upload .txt atau .pdf → ditolak |
| 7.5 | Test upload file terlalu besar | 🧪 Testing | Upload gambar > 5 MB → ditolak |
| 7.6 | Test upload berhasil | 🧪 Testing | Upload gambar valid → dapat path dan URL, file ada di R2 |
| 7.7 | Test edit konten | 🧪 Testing | Edit nama/jabatan anggota → perubahan muncul di website |
| 7.8 | Test ganti foto | 🧪 Testing | Ganti foto anggota → foto lama terhapus dari R2, foto baru muncul |
| 7.9 | Test hapus konten | 🧪 Testing | Hapus anggota → metadata dan foto terhapus |
| 7.10 | Test status publikasi | 🧪 Testing | Draft tidak muncul di website, published muncul |
| 7.11 | Test urutan tampilan | 🧪 Testing | Ubah `sort_order` → urutan di website berubah |
| 7.12 | Test filter dan pencarian | 🧪 Testing | Semua filter/search di galeri berfungsi |
| 7.13 | Test responsive mobile | 🧪 Testing | Buka website dan ICTApp di HP, semua fitur berfungsi |
| 7.14 | Test performa | 🧪 Testing | Website load dalam < 3 detik, foto load dengan lazy loading |
| 7.15 | Test CORS | 🧪 Testing | API hanya bisa diakses dari domain yang diizinkan |

**Output Fase 7:**
- Semua fitur berfungsi sesuai spesifikasi
- Autentikasi dan otorisasi berfungsi
- Validasi file berfungsi
- Tidak ada file yatim di R2
- Responsive di mobile

**Checklist Testing:**
```
[ ] Anon dapat melihat website profil dan galeri
[ ] Anon tidak dapat upload atau edit
[ ] Peserta tidak dapat akses menu Konten Website
[ ] Pengurus/pelatih dapat CRUD konten
[ ] Upload non-gambar ditolak
[ ] Upload > 5 MB ditolak
[ ] Upload berhasil → file ada di R2
[ ] Edit konten → perubahan muncul real-time di website
[ ] Ganti foto → foto lama terhapus
[ ] Hapus konten → foto dan metadata terhapus
[ ] Draft tidak muncul di website publik
[ ] Published muncul di website publik
[ ] Sort order berfungsi
[ ] Filter kategori galeri berfungsi
[ ] Pencarian galeri berfungsi
[ ] Lightbox profil berfungsi (foto, prev/next, data lengkap)
[ ] Lightbox galeri berfungsi (foto full, thumbnail grid, counter, dots)
[ ] Responsive mobile OK
[ ] Load time < 3s
[ ] Lazy loading gambar berfungsi
[ ] Fallback ke data statis jika API down
[ ] CORS hanya domain yang diizinkan
```

---

## FASE 8 — Dokumentasi & Monitoring

**Target:** Update dokumentasi dan setup monitoring production.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 8.1 | Update arsitektur di `ICTApp_Infrastructure_...md` | ✅ AI | Tambahkan R2, endpoint baru, tabel baru |
| 8.2 | Update `SUPABASE-FUNCTIONS.md` | ✅ AI | Tambahkan 6 RPC baru + contoh pemanggilan |
| 8.3 | Buat ERD konten website | ✅ AI | Diagram relasi `website_members` dan `website_gallery` |
| 8.4 | Buat panduan admin ICTApp | ✅ AI | Markdown: cara mengelola konten website dari ICTApp |
| 8.5 | Update README ICTApp | ✅ AI | Tambahkan changelog v2.7.0: fitur konten website |
| 8.6 | Buat dokumentasi API endpoint | ✅ AI | OpenAPI/Swagger spec untuk 4 endpoint baru |
| 8.7 | Setup Cloudflare R2 analytics | ⚙️ Manual | Monitor storage usage, Class A/B operations |
| 8.8 | Setup Worker analytics | ⚙️ Manual | Monitor request count, error rate, latency endpoint baru |
| 8.9 | Setup Supabase query monitoring | ⚙️ Manual | Monitor RPC calls, slow query |
| 8.10 | Set billing alert Worker | ⚙️ Manual | Alert jika request > threshold free tier |
| 8.11 | Buat runbook troubleshooting | ✅ AI | Panduan fix masalah umum: upload gagal, foto tidak muncul, dll |
| 8.12 | Review semua dokumentasi | 🔄 Kolaborasi | Anda review sebelum finalisasi |

**Output Fase 8:**
- Dokumentasi lengkap dan up-to-date
- Monitoring dashboard aktif
- Alert billing aktif
- Runbook troubleshooting tersedia

**File yang dibuat/diubah (AI):**
- `ICTApp_Infrastructure_Architecture_Documentation.md` (update)
- `SUPABASE-FUNCTIONS.md` (update)
- `docs/website-content-admin-guide.md` (baru)
- `docs/api-endpoints-website.md` (baru)
- `docs/troubleshooting-website.md` (baru)
- `README.md` (update changelog)
- `docs/ERD-website-content.mmd` (diagram Mermaid)

---

## FASE 9 — Deployment Production & Rollout

**Target:** Deploy semua komponen ke production dan monitoring awal.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 9.1 | Backup database sebelum deploy | ⚙️ Manual | Export schema + data Supabase |
| 9.2 | Backup konfigurasi Worker | ⚙️ Manual | Copy kode Worker saat ini |
| 9.3 | Deploy Worker production | ⚙️ Manual | Copy kode baru ke dashboard → Deploy |
| 9.4 | Deploy ICTApp | ⚙️ Manual | Git push ke `main` → GitHub Pages auto-deploy |
| 9.5 | Deploy website profil | ⚙️ Manual | Git push `index-modern.html` → GitHub Pages |
| 9.6 | Deploy website galeri | ⚙️ Manual | Git push `galeri-modern.html` → GitHub Pages |
| 9.7 | Smoke test production | 🧪 Testing | Test satu kali upload, edit, delete di production |
| 9.8 | Monitor 24 jam pertama | 🧪 Testing | Pantau error rate, latency, storage usage |
| 9.9 | Komunikasi ke pengurus | ⚙️ Manual | Beritahu pengurus/pelatih tentang fitur baru |
| 9.10 | Siapkan rollback plan | ⚙️ Manual | Jika ada masalah: revert Worker, hide menu di ICTApp, website pakai data statis |

**Output Fase 9:**
- Semua komponen live di production
- Monitoring berjalan
- Pengurus/pelatih tahu cara pakai fitur baru
- Rollback plan siap jika diperlukan

---

## FASE 10 — Post-Launch & Iterasi

**Target:** Perbaikan berdasarkan feedback dan optimasi performa.

| No | Task | Tipe | Keterangan |
|----|------|------|------------|
| 10.1 | Kumpulkan feedback pengurus | ⚙️ Manual | Tanya pengalaman pakai panel admin |
| 10.2 | Kumpulkan feedback pengunjung | ⚙️ Manual | Monitor apakah website lebih lambat atau tetap cepat |
| 10.3 | Review R2 usage setelah 1 minggu | ⚙️ Manual | Cek storage usage, apakah masih jauh dari 10 GB |
| 10.4 | Review Worker usage | ⚙️ Manual | Cek request count, apakah masih dalam free tier |
| 10.5 | Optimasi ukuran gambar jika perlu | 🔄 Kolaborasi | Jika storage terlalu besar, turunkan quality WebP |
| 10.6 | Implementasi cache CDN jika perlu | ⚙️ Manual | Aktifkan Cloudflare Cache untuk API publik |
| 10.7 | Tambahkan fitur jika diminta | 🔄 Kolaborasi | Misal: bulk upload, crop foto, watermark |
| 10.8 | Update dokumentasi berdasarkan feedback | ✅ AI | Perbaiki panduan admin jika ada langkah yang kurang jelas |

**Output Fase 10:**
- Sistem stabil dan dipakai rutin
- Performa optimal
- Biaya tetap dalam free tier
- Dokumentasi akurat berdasarkan penggunaan nyata

---

## Ringkasan Pembagian Tugas

### Yang Bisa Dikerjakan AI (Saya) ✅

**Total: 42 task**

1. **SQL & Migration** (3 files)
   - Migration tabel
   - RPC publik
   - RPC admin

2. **Worker Code** (7 functions)
   - Helper Supabase RPC
   - Handler endpoint publik (2)
   - Handler endpoint admin (2)
   - Helper autentikasi
   - Route mapping

3. **ICTApp Frontend** (13 functions)
   - Update menu
   - View web
   - Load/edit/save/delete members (4)
   - Load/edit/save/delete gallery (4)
   - Helper kompresi gambar
   - Routing

4. **Website Frontend** (4 functions)
   - Load/render members (2)
   - Load/render gallery (2)

5. **Migration & Seed Data** (3 files)
   - Script upload
   - Seed members
   - Seed gallery

6. **Dokumentasi** (8 files)
   - Update arsitektur
   - Update SUPABASE-FUNCTIONS
   - Panduan admin
   - API spec
   - Troubleshooting
   - ERD
   - README changelog
   - Deployment guide

### Yang Harus Manual (Anda) ⚙️

**Total: 32 task**

1. **Infrastruktur** (8)
   - Setup R2 bucket
   - Setup custom domain
   - Konfigurasi CORS
   - R2 binding Worker
   - Billing alert
   - Test akses bucket

2. **Database** (3)
   - Run migration SQL di dashboard
   - Test RPC

3. **Worker Deployment** (2)
   - Review kode
   - Deploy ke production

4. **Frontend Deployment** (3)
   - Commit ICTApp
   - Commit website profil
   - Commit galeri

5. **Migrasi Konten** (4)
   - Run script upload
   - Insert seed data
   - Verifikasi

6. **Testing** (15)
   - Semua testing di checklist Fase 7

7. **Monitoring & Post-Launch** (11)
   - Setup monitoring
   - Backup
   - Deploy production
   - Smoke test
   - Komunikasi
   - Review usage
   - Feedback

### Kolaborasi (Review) 🔄

**Total: 6 task**

- Review SQL migration
- Review Worker code
- Review ICTApp changes
- Review website changes
- Review script migrasi
- Review dokumentasi

---

## Timeline Estimasi

| Fase | Durasi | Ketergantungan |
|------|--------|----------------|
| Fase 0 | 1-2 jam | — |
| Fase 1 | 2-3 jam | Fase 0 selesai |
| Fase 2 | 3-4 jam | Fase 1 selesai |
| Fase 3 | 4-5 jam | Fase 2 selesai |
| Fase 4 | 2 jam | Fase 1, 2 selesai |
| Fase 5 | 2 jam | Fase 1, 2 selesai |
| Fase 6 | 2-3 jam | Fase 2, 3 selesai |
| Fase 7 | 3-4 jam | Semua fase implementasi selesai |
| Fase 8 | 2 jam | Fase 7 selesai |
| Fase 9 | 2 jam | Semua fase selesai |
| Fase 10 | Berkelanjutan | Setelah production |

**Total estimasi:** 23-30 jam kerja, bisa diselesaikan dalam 3-5 hari kalender tergantung alokasi waktu.

---

## Checklist Kesiapan Mulai Implementasi

Sebelum mulai Fase 1, pastikan:

- [ ] Bucket R2 sudah dibuat dan public
- [ ] Custom domain `media.ictclubsmkn2cikbar.web.id` sudah resolves
- [ ] R2 binding di Worker sudah ditambahkan
- [ ] Test upload sederhana ke bucket berhasil
- [ ] Akses Supabase SQL Editor tersedia
- [ ] Token autentikasi Supabase pengurus/pelatih siap untuk testing
- [ ] Git repo ICTApp dan ictduacikbar.github.io siap di-commit
- [ ] Backup database dan Worker code sudah dilakukan

**Jika semua checklist ✅, siap mulai implementasi.**

---

## Kontak & Dukungan

Jika ada pertanyaan atau kendala selama implementasi:

1. **Fase mana yang sedang dikerjakan?**
2. **Task nomor berapa yang error?**
3. **Screenshot atau log error (redact credential dulu)**

Dengan info itu, troubleshooting bisa lebih cepat dan tepat.

---

**Akhir Rancangan — Siap Implementasi 🚀**
