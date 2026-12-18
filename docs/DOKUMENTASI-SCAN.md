# 📋 Dokumentasi Scan Proyek — ICTApp

> Hasil pemindaian proyek per **2 Desember 2026**.
> Lokasi: `/root/android/Projects/ICTApp` · Repo: `github.com/ictduacikbar/ICTApp` · Branch: `main`

---

## 1. Ringkasan Umum

| Aspek | Keterangan |
|---|---|
| Nama proyek | **ICTApp – ICT Club Management System** |
| Deskripsi | Aplikasi manajemen absensi, kas, event, dan kursus untuk ekskul ICT Club SMKN 2 Cikarang Barat |
| Versi aktif | **2.6.6** (`<meta name="app-version">` di `index.html` baris 18) |
| Jenis aplikasi | Web app / PWA satu file (bukan aplikasi Android native) |
| Bahasa antarmuka | Indonesia |
| Tema warna | Navy `#103b68`, latar `#dcecff` |
| Lisensi | Tidak ada file LICENSE |

---

## 2. Struktur Direktori

```
ICTApp/
├── index.html            ← SELURUH aplikasi (1.864 baris: CSS + HTML + JS)
├── manifest.webmanifest  ← Manifest PWA (display: standalone, portrait)
├── CNAME                 → app.ictclubsmkn2cikbar.web.id (custom domain GitHub Pages)
├── README.md             ← Deskripsi singkat + changelog (hanya tercatat 2.6.6)
├── assets/               ← Ikon & logo (435 KB)
│   ├── app-icons/        ← favicon-32, icon-192, apple-touch-icon, logo badge
│   └── logos/            ← logo.png, logo_.png, logo__.png (3 varian)
├── sql/
│   └── bu_supa.sql       ← Backup fungsi Supabase (1.514 baris, 72 fungsi, dump 29 Nov 2026)
├── V2.6.0/               ← ⚠️ Snapshot versi lama (6,9 MB, ikut ter-commit ke repo)
│   ├── index.html        ← versi 2.6.5 (1.781 baris)
│   ├── index copy.html   ← salinan manual versi 2.6.4 (1.841 baris)
│   ├── manifest.webmanifest
│   └── assets/           ← duplikat ikon & logo
└── .git/                 ← 6,3 MB
```

**Statistik file utama:**

| File | Baris | Ukuran |
|---|---:|---:|
| `index.html` | 1.864 | aktif |
| `V2.6.0/index.html` | 1.781 | snapshot 2.6.5 |
| `V2.6.0/index copy.html` | 1.841 | salinan 2.6.4 |
| `sql/bu_supa.sql` | 1.514 | dump fungsi DB |

---

## 3. Teknologi (Stack)

| Komponen | Teknologi | Sumber |
|---|---|---|
| Frontend | Vanilla JavaScript (tanpa framework, tanpa build tools) | — |
| CSS/UI | Bootstrap 5.3.3 + Bootstrap Icons 1.11.3 | CDN jsDelivr |
| Font | Poppins (400, 600, 700) | Google Fonts |
| Backend | Supabase (Postgres + Auth + RPC) | `https://api.ictclubsmkn2cikbar.web.id` (proxy Worker) |
| Client DB | supabase-js 2.45.4 (UMD) | CDN jsDelivr |
| Deployment | GitHub Pages + custom domain via CNAME | — |
| Build tools | **Tidak ada** (tidak ada `package.json`, bundler, atau test) | — |

**Pola arsitektur:** satu file `index.html` memuat semuanya —

- Baris 1–1268: `<head>` + stylesheet gabungan (14 bagian, terdokumentasi di komentar CSS: variabel warna, dasar & latar, override Bootstrap, login & pendaftaran, shell/header/drawer, profil & band, sheet & kartu, dashboard, komponen halaman, overlay/loader, desktop ≥992px, layar kecil ≤575px, reduced motion, cetak).
- Baris 1270–1285: shell HTML (`#page-loader`, `#app`, `#toast`).
- Baris 1287–1864: satu blok `<script>` berisi seluruh logika (state global, render view per tab, panggilan RPC).

---

## 4. Autentikasi & Manajemen Sesi

- **Login:** NIK + password (Supabase Auth); pendaftaran anggota baru (`viewDaftar` → `submit_registration`).
- **Perangkat tunggal:** setiap sesi terikat `dev` (UUID di `localStorage`); semua RPC mengirim `p_device`. Ada `claim_device` untuk klaim ulang perangkat.
- **Password:** wajib ganti password sementara saat login pertama (`mustChange` → modal `doForce` → RPC `change_password`).
- **Pengingat sesi idle (2.6.6):** setelah **10 menit** tanpa aktivitas muncul modal pilihan "lanjutkan / keluar" dengan hitung mundur **60 detik** sebelum logout otomatis (`SESS_WARN = 600000`, `SESS_CD_MAX = 60`).
- **Aktivitas dilacak** lewat event `pointerdown`, `keydown`, `touchstart`, `scroll` (passive).

## 5. Polling & Realtime

- `live_status` dipolling setiap **60 detik** (sebelumnya 10 detik — diubah di 2.6.6 untuk mengurangi beban API).
- Backoff eksponensial saat gagal: jeda `min(60s × n_kegagalan, 5 menit)` (`LFAIL`, `LHOLD`).
- Polling dihentikan sementara jika idle > 30 menit.
- Notifikasi/badge diperbarui via `get_state` + `applyBadges()` (badge `reg`, `evt`, `ntf`, titik merah pada lonceng).

---

## 6. Fitur Berdasarkan Role

Menu dinamis dari konstanta `ROLEMENU` (baris 1367). Role: **pelatih**, **pengurus**, **peserta**.

| Menu | Kunci | Pelatih | Pengurus | Peserta | Fungsi utama |
|---|---|:-:|:-:|:-:|---|
| Beranda | `home` | ✅ | ✅ | ✅ | Gate (buka/tutup), absen harian (`do_absen`), menu cepat, kalender event |
| Notifikasi | `ntf` | ✅ | ✅ | ✅ | Daftar notifikasi, tandai dibaca, hapus |
| Event | `evt` | ✅ | ✅ | ✅ | Kalender event, ajukan event, persetujuan (`review_event`), panitia & peserta, pilihan jabatan |
| Kursus | `krs` | ✅ | ✅ | ✅ | Daftar kursus per divisi, detail, materi/pertemuan/item |
| Hadir & Kas | `hadir` | ✅ | ✅ | ❌ | Rekap kehadiran per tanggal, tagihan & catat pembayaran (`pay_bill`) |
| Kelompok | `grp` | ✅ | ✅ | ❌ | Pembagian kelompok per divisi (`group_by_divisi`) atau acak (`group_games`) |
| Laporan Kas | `lap` | ✅ | ✅ | ❌ | Laporan tagihan/terbayar per periode + ekspor CSV |
| Laporan Hadir | `rh` | ✅ | ✅ | ❌ | Rekap kehadiran per anggota (% hadir) + ekspor CSV |
| Anggota | `usr` | ✅ | ✅ | ❌ | Daftar anggota, kelola divisi (`save_division`, `delete_division`, `set_divisi`), aksi member |
| Pendaftaran | `reg` | ✅ | ✅ | ❌ | Setujui/tolak pendaftaran, isi angkatan 2 digit, aktifkan akun |
| Nilai | `nil` | ❌ | ✅ | ✅ | Nilai tugas (`my_grades`, `grade_submission`, `list_submissions`) |
| Kas Saya | `kas` | ❌ | ✅ | ✅ | Total tunggakan + riwayat tagihan (`my_bills`) |
| Akun | `akun` | ✅ | ✅ | ✅ | Profil, ganti password, klaim perangkat |

> Pelatih tidak melihat `nil` & `kas` (penilaian/keuangan didelegasikan ke pengurus); peserta hanya melihat `home, ntf, evt, krs, nil, kas, akun`.

---

## 7. Backend — Supabase (`sql/bu_supa.sql`)

Backup "Supabase Function Backup" tertanggal **29 Nov 2026**, berisi **72 fungsi** (14 private + 58 public). Tidak ada definisi tabel/skema di dump ini — hanya fungsi.

### 7.1 Fungsi helper `private.*` (14)

| Fungsi | Perkiraan peran |
|---|---|
| `can_course_(u, c)` | Cek akses kursus (peserta hanya kursus berstatus DISETUJUI & sesuai divisi) |
| `can_edit_(u, p_status, p_by)` | Aturan edit: pelatih boleh semua; pengurus hanya data sendiri yang belum DISETUJUI |
| `client_ip_()` | Ambil IP klien dari header request |
| `create_user_` | Buat akun auth + profil |
| `hadir_(p_pengurus)` | Helper rekap kehadiran |
| `jkt_today()` | Tanggal hari ini zona WIB (Asia/Jakarta) |
| `me_(p_device)` | Validasi sesi per perangkat |
| `next_nik_(p_angkatan)` | Generate NIK berikutnya dari angkatan |
| `notify_` / `notify_course_` / `notify_role_` | Insert notifikasi (per user / per kursus / per role) |
| `rate_limit_` | Rate limit percobaan ("Terlalu banyak percobaan...") |
| `staff_(p_device)` | Validasi perangkat milik pengurus/pelatih |
| `state_(u)` | Susun objek state lengkap untuk klien |

### 7.2 RPC publik `public.*` (58)

**Sesi & akun:** `claim_device`, `change_password`, `get_state`, `activate_registration`, `submit_registration`, `review_registration`, `public_divisions`

**Absensi & gate:** `do_absen`, `open_gate`, `close_gate`, `list_attendance`, `live_status`, `report_kehadiran`

**Kas:** `my_bills`, `list_unpaid`, `pay_bill`, `report`

**Event:** `list_events`, `events_range`, `event_detail`, `event_candidates`, `event_choice`, `add_event_members`, `remove_event_member`, `save_event`, `review_event`, `delete_event`

**Kursus & tugas:** `list_courses`, `course_detail`, `save_course`, `review_course`, `delete_course`, `save_item`, `delete_item`, `save_meeting`, `meeting_detail`, `mark_meeting_done`, `review_meeting`, `delete_meeting`, `save_assignment`, `submit_assignment`, `list_submissions`, `grade_submission`, `my_grades`, `delete_assignment`

**Organisasi:** `list_members`, `save_member`, `member_action`, `list_divisions`, `save_division`, `delete_division`, `set_divisi`, `group_by_divisi`, `group_games`

**Notifikasi:** `list_notifications`, `mark_notifications_read`, `delete_notifications`

### 7.3 Pemetaan pemanggilan dari frontend

Frontend (`index.html`) memanggil **52 nama RPC secara literal** + 2 dinamis (`open_gate`/`close_gate` lewat `gate(fn, t)`). Yang paling sering: `get_state` (4×), `list_notifications`, `list_events`, `list_divisions`, `delete_notifications`, `mark_notifications_read` (masing-masing 2×).

> Hampir semua RPC publik dipakai; hanya `list_unpaid`, `review_course`, `review_meeting`, `public_divisions` (sebagian) yang pemanggilnya tidak tampak literal — kemungkinan dipakai via payload dinamis atau sisa fungsi lama.

### 7.4 Pola keamanan backend

- Semua RPC menerima `p_device` dan memvalidasi lewat `me_`/`staff_` → sesi terikat satu perangkat.
- Otorisasi terpusat di SQL (`can_edit_`, `can_course_`), bukan di klien.
- `rate_limit_` + `client_ip_` untuk menahan brute force/spam.
- Helper di schema `private.*` (tidak terekspos langsung), API di `public.*`.

---

## 8. PWA & Branding

- `manifest.webmanifest`: id `./`, `start_url: "."`, `display: standalone`, orientasi portrait, lang `id`.
- Ikon: 192×192 (`icon-192.png`) dan 512×512 (`ict-logo-badge.png`).
- Meta PWA: `mobile-web-app-capable`, `apple-mobile-web-app-capable`, `apple-touch-icon` 180×180, favicon 32.
- Domain produksi: `app.ictclubsmkn2cikbar.web.id` (CNAME), API di `api.ictclubsmkn2cikbar.web.id`.

---

## 9. Git & Deployment

| Aspek | Keterangan |
|---|---|
| Remote | `https://github.com/ictduacikbar/ICTApp.git` (origin) |
| Branch | `main`, **sinkron dengan origin/main**, working tree bersih |
| Total commit | 9 |
| Riwayat | `init file` → `cfg api` → Create/Delete CNAME (3 pasang) → `Create CNAME` → `fixing header` → `fixing gap` |
| Hosting | GitHub Pages + custom domain `app.ictclubsmkn2cikbar.web.id` |

---

## 10. Changelog (dari README)

### 2.6.6 (versi aktif)
- Interval polling status langsung diubah dari 10 detik → **60 detik** (hemat request API).
- Pengingat sesi setelah **10 menit** idle: pilihan lanjutkan sesi atau keluar, hitung mundur **60 detik** sebelum logout otomatis.

*(README tidak mencatat changelog versi sebelumnya.)*

---

## 11. Temuan & Catatan (Observasi)

### ⚠️ Perlu perhatian

1. **Folder `V2.6.0/` ikut ter-commit** (10 file, ±6,9 MB duplikat versi 2.6.5/2.6.4 + aset). Menambah bobot repo & berisiko kebingungan mana versi aktif. Saran: hapus dari repo (simpan di branch/tag rilis atau GitHub Releases).
2. **`index copy.html`** di dalam `V2.6.0/` adalah salinan manual — pola yang rawan tertukar dengan file aktif.
3. **README changelog hanya 1 versi** (2.6.6); riwayat versi sebelumnya tidak terdokumentasi.
4. **Tidak ada test, linter, maupun CI** — semua perubahan diverifikasi manual.
5. **Satu file 1.864 baris** untuk seluruh aplikasi: sulit dirawat seiring bertambahnya fitur (meski ini pilihan desain yang disengaja dan konsisten).

### ✅ Praktik yang baik

1. **Kunci anon asli tidak di frontend** — klien memakai `'public-anon-key-placeholder'`; kunci asli hanya di Worker (`api.ictclubsmkn2cikbar.web.id`), mengurangi risiko penyalahgunaan API langsung.
2. **Otorisasi di sisi database** (fungsi RPC + helper `private.*`), bukan di JavaScript klien — klien tidak bisa melewati aturan role.
3. **Sesi terikat perangkat** (`p_device` di semua RPC + `claim_device`).
4. **Rate limiting** dan pencatatan IP di backend.
5. **PWA lengkap** (manifest, ikon, meta iOS/Android, standalone).
6. **Zona waktu konsisten** lewat `jkt_today()` (WIB) di sisi server.
7. CSS terdokumentasi dengan daftar isi bagian (14 seksi) + dukungan `prefers-reduced-motion` dan gaya cetak.

---

## 12. Lampiran — Peta Kode `index.html`

| Baris (±) | Isi |
|---:|---|
| 1–30 | Head: meta PWA, ikon, CDN CSS |
| 31–1268 | Stylesheet gabungan (14 bagian) |
| 1270–1285 | Shell HTML: `#page-loader`, `#app`, `#toast` |
| 1286–1302 | Muat supabase-js, konstanta `API_URL`, init klien + `dev` UUID |
| 1303–1342 | Utilitas: `busy`, `toast`, `rpc`, `modal`, `esc`, `rp`, `pc` |
| 1343–1368 | Auth: `viewLogin`, `viewDaftar`, `doLogin`, `doLogout`, `start`, `doForce` |
| 1366–1367 | Konstanta `M` (label menu) & `ROLEMENU` |
| 1369–1401 | `shell`, `go`, header/drawer, badge |
| 1402–1445 | Kalender event (`calHTML`, `loadCE`, `applyBadges`, `refreshNotif`) |
| 1446–1467 | Pendaftaran (`vReg`, `drawReg`, `regOk/No/Save/Act`) |
| 1468–1493 | Beranda, gate, absen, kehadiran, pembayaran |
| 1494–1525 | Laporan kas & kehadiran + ekspor CSV |
| 1526–1580 | Anggota & divisi |
| 1581–1660 | Event (detail, anggota, ajukan, hapus) |
| 1661–1700 | Polling `live_status`, deteksi idle, pengingat sesi |
| 1701–1864 | Kursus, tugas, nilai, akun, inisialisasi aplikasi |

---

*Dokumentasi ini dihasilkan dari pemindaian statis (struktur file, git, isi kode) pada 2 Desember 2026.*
