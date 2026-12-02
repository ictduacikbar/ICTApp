# 🔌 Dokumentasi Fungsi Supabase yang Digunakan — ICTApp

> Hasil scan kode per **2 Desember 2026**.
> Sumber data: `index.html` (frontend) dan `sql/bu_supa.sql` (definisi fungsi database).
> Versi aplikasi: **2.6.6**

---

## 1. Ringkasan Eksekutif

| Kategori | Jumlah | Status |
|---|---:|---|
| Fungsi RPC di database (`public.*`) | **58** | ✅ **Semua dipanggil** dari frontend |
| Fungsi helper internal (`private.*`) | **14** | 🔒 Hanya dipakai di dalam SQL (tidak bisa dipanggil browser) |
| **Total fungsi database** | **72** | — |
| Metode Supabase Auth yang dipakai | **3** | `signInWithPassword`, `signOut`, `getSession` |
| Fungsi publik yang **tidak** dipakai | **0** | — |
| Pemanggilan ke fungsi yang tidak ada di DB | **0** | — |

**Kesimpulan:** seluruh 58 RPC publik terpakai, tidak ada dead function di sisi database. Frontend memanggil RPC lewat satu wrapper (`rpc()`), kecuali 2 panggilan langsung (`live_status`, `public_divisions`) dan beberapa panggilan dinamis (lihat bagian 6).

---

## 2. Metode Scan

1. Ekstraksi nama fungsi dari `sql/bu_supa.sql`:
   `grep -oE "FUNCTION (public|private)\.[a-z_]+"`
2. Ekstraksi seluruh pemanggilan di `index.html`:
   - literal: `rpc('nama_fungsi'`, `sb.rpc('nama_fungsi'`
   - dinamis: argumen variabel `rpc(fn, ...)` dan ternary `rpc(un ? 'a' : 'b', ...)`
3. Pencocokan dua arah (fungsi DB ↔ nama yang muncul di frontend).
4. Verifikasi konteks setiap baris agar string yang hanya kebetulan mirip nama fungsi (mis. `'report'` sebagai nama tab di baris 1710) tidak ikut dihitung.

---

## 3. Arsitektur Pemanggilan

```js
// index.html baris 1319–1328 — satu-satunya jalur RPC
async function rpc(fn, args, msg) {
  ...
  const { data, error } = await sb.rpc(fn, { p_device: dev, ...(args || {}) });
  ...
}
```

- **`p_device` otomatis** disisipkan ke *setiap* RPC dari UUID perangkat di `localStorage` (`dev`, dibuat di baris 1300). Server memvalidasi sesi per perangkat lewat `private.me_` / `private.staff_`.
- Klien Supabase dibuat dengan `public-anon-key-placeholder`; **kunci asli hanya ada di Worker** (`https://api.ictclubsmkn2cikbar.web.id`).
- Error & pesan sukses ditangani terpusat di wrapper (`busy`, `toast`), plus penanganan khusus HTTP 429 di `doLogin` (baris 1356).

---

## 4. Fungsi RPC Terpakai — Dikelompokkan per Fitur

Kolom **Baris** merujuk ke nomor baris di `index.html`.

### 4.1 Autentikasi, Sesi & State (8 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `public_divisions` | 1345 | 1 | — (isi dropdown divisi saat daftar) |
| `submit_registration` | 1350 | 1 | `p_nama, p_hp, p_divisi, p_catatan, p_website` (honeypot) |
| `claim_device` | 1358 | 1 | — (ikat sesi ke perangkat setelah login) |
| `change_password` | 1363, 1818 | 2 | `p_old, p_new` (paksa ganti + menu akun) |
| `get_state` | 1442, 1473, 1603, 1847 | 4 | — (refresh badge, beranda, pasca-review event, init) |
| `list_registrations` | 1446 | 1 | — (daftar pendaftar) |
| `review_registration` | 1457 | 1 | `p_id, p_aksi, p_angkatan, p_alasan` |
| `activate_registration` | 1460 | 1 | `p_id` |

### 4.2 Absensi, Gate & Kehadiran (7 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `open_gate` | 1476, 1477 | 2 | `p_target, p_judul, p_nominal` (via `gate()`) |
| `close_gate` | 1476, 1477 | 2 | `p_target` (via `gate()`) |
| `do_absen` | 1482 | 1 | — (tombol absen hari ini) |
| `list_attendance` | 1487 | 1 | `p_tanggal` |
| `list_unpaid` | 1487 | 1 | — (mode "semua tunggakan") |
| `report_kehadiran` | 1511 | 1 | `p_from, p_to` (laporan per anggota + CSV) |
| `live_status` | 1662 | 1 | `p_device` — **panggilan langsung `sb.rpc`**, polling 60 detik |

### 4.3 Kas & Pembayaran (3 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `pay_bill` | 1491 | 1 | `p_bill, p_jumlah, p_metode, p_catatan` |
| `my_bills` | 1494 | 1 | — (halaman Kas Saya) |
| `report` | 1499 | 1 | `p_from, p_to` (laporan kas + ekspor CSV) |

> Catatan: string `'report'` juga muncul di baris 1710 sebagai **nama tab** (`EVV = 'report'`), bukan panggilan RPC.

### 4.4 Anggota, Divisi & Kelompok (9 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `list_members` | 1527 | 1 | — |
| `list_divisions` | 1527, 1763 | 2 | — (halaman anggota & pilihan divisi kursus) |
| `save_division` | 1537 | 1 | `p_nama, p_id` (tambah/ubah) |
| `delete_division` | 1538 | 1 | `p_id` |
| `set_divisi` | 1540 | 1 | `p_nik, p_divisi` |
| `member_action` | 1542 | 1 | `p_nik, p_act` |
| `save_member` | 1547 | 1 | `p_nama, p_role, p_angkatan, p_password, p_divisi, p_nik` |
| `group_games` | 1556 | 1 | `p_jumlah, p_pengurus` (kelompok acak) |
| `group_by_divisi` | 1560 | 1 | `p_mode, p_n, p_pengurus` |

### 4.5 Event (10 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `events_range` | 1414 | 1 | `p_from, p_to` (titik di kalender bulanan) |
| `list_events` | 1571, 1595 | 2 | — |
| `event_detail` | 1581 | 1 | `p_id` |
| `event_choice` | 1596 | 1 | `p_id, p_pilihan, p_tugas` |
| `review_event` | 1603 | 1 | `p_id, p_aksi, p_alasan` |
| `delete_event` | 1605 | 1 | `p_id` |
| `remove_event_member` | 1606 | 1 | `p_id, p_nik` |
| `save_event` | 1612 | 1 | `p_judul, p_mulai, p_selesai, p_lokasi, p_deskripsi, p_id` |
| `event_candidates` | 1616 | 1 | — (kandidat anggota) |
| `add_event_members` | 1627 | 1 | `p_id, p_niks[], p_peran, p_tugas` |

### 4.6 Notifikasi (3 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `list_notifications` | 1635, 1647 | 2 | `p_limit, p_before` (pagination) |
| `delete_notifications` | 1644, 1645 | 2 | `p_ids[]` (satu / semua) |
| `mark_notifications_read` | 1646, 1651 | 2 | `p_ids[]` (semua / satu) |

### 4.7 Kursus, Pertemuan, Tugas & Nilai (18 fungsi)

| Fungsi | Baris | Titik panggil | Parameter kunci |
|---|---|---:|---|
| `list_courses` | 1742 | 1 | — |
| `course_detail` | 1750 | 1 | `p_id` |
| `delete_course` | 1761 | 1 | `p_id` |
| `save_course` | 1766 | 1 | `p_judul, p_deskripsi, p_divisi, p_id` |
| `review_course` | 1760 | 1 | `p_id, p_aksi, p_alasan` (via `reviewCall()`) |
| `meeting_detail` | 1769 | 1 | `p_id` |
| `mark_meeting_done` | 1788 | 1 | `p_id, p_done` |
| `delete_meeting` | 1790 | 1 | `p_id` |
| `save_meeting` | 1792 | 1 | `p_course, p_judul, p_nomor, p_deskripsi, p_id` |
| `review_meeting` | 1789 | 1 | `p_id, p_aksi, p_alasan` (via `reviewCall()`) |
| `save_item` | 1794 | 1 | `p_meeting, p_jenis, p_judul, p_isi, p_url, p_id` |
| `delete_item` | 1795 | 1 | `p_id` |
| `save_assignment` | 1797 | 1 | `p_meeting, p_judul, p_instruksi, p_tenggat, p_id` |
| `delete_assignment` | 1798 | 1 | `p_id` |
| `submit_assignment` | 1801 | 1 | `p_id, p_link, p_catatan` |
| `list_submissions` | 1803 | 1 | `p_assignment` |
| `grade_submission` | 1807 | 1 | `p_id, p_nilai, p_feedback` |
| `my_grades` | 1811 | 1 | — |

---

## 5. Statistik Frekuensi Panggilan

| Fungsi | Titik panggil |
|---|---:|
| `get_state` | 4 |
| `change_password`, `list_divisions`, `list_events`, `list_notifications`, `delete_notifications`, `mark_notifications_read`, `open_gate`, `close_gate` | 2 |
| 49 fungsi lainnya | 1 |

---

## 6. Pemanggilan Dinamis (penting saat refactor)

Nama fungsi berikut **tidak** tertulis langsung di `sb.rpc(...)`, melainkan dikirim sebagai variabel ekspresi:

| Pola | Lokasi | Fungsi yang mungkin |
|---|---|---|
| `gate(fn, t)` → `rpc(fn, a)` | 1481; dipanggil di 1476–1477 | `open_gate`, `close_gate` |
| `reviewCall(fn, id, a, ok, no)` → `rpc(fn, ...)` | 1739; dipanggil di 1760 & 1789 | `review_course`, `review_meeting` |
| Ternary di `loadH` | 1487 | `list_unpaid` / `list_attendance` |

> Jika fungsi ini di-rename di database, rename juga string di call-site — grep sederhana `rpc('...')` tidak akan menemukannya.

---

## 7. Supabase Auth API yang Dipakai (client JS)

| Metode | Baris | Kegunaan |
|---|---|---|
| `sb.auth.signInWithPassword` | 1355 | Login: NIK dipetakan ke email sintetis `nik@kas.local` |
| `sb.auth.signOut` | 1323, 1358, 1361 | Logout normal, batal login bila `claim_device` gagal, dan cleanup internal `rpc()` saat sesi error |
| `sb.auth.getSession` | 1829 | Restore sesi saat aplikasi dibuka |

Tidak dipakai: `signUp` (pendaftaran lewat RPC + aktivasi pengurus), `onAuthStateChange`, Realtime/`channel`, dan `storage`/`from` (akses tabel langsung — semua lewat RPC).

---

## 8. Fungsi Helper Internal `private.*` (14 fungsi)

Tidak pernah dipanggil dari browser; hanya dipakai di dalam fungsi publik pada `sql/bu_supa.sql`.

| Helper | Dipanggil di SQL | Peran |
|---|---:|---|
| `me_` | 26× | Validasi sesi perangkat (`p_device`) → profil |
| `staff_` | 30× | Validasi perangkat pengurus/pelatih |
| `jkt_today` | 13× | Tanggal hari ini WIB |
| `notify_role_` | 11× | Notifikasi ke semua user dengan role tertentu |
| `can_edit_` | 10× | Aturan edit (pelatih vs pengurus) |
| `notify_` | 9× | Insert notifikasi per user |
| `can_course_` | 5× | Cek akses kursus per role/divisi |
| `state_` | 5× | Susun objek state klien |
| `hadir_` | 4× | Helper rekap kehadiran |
| `notify_course_` | 4× | Notifikasi ke peserta kursus |
| `rate_limit_` | 3× | Throttle percobaan |
| `client_ip_` | 2× | Ambil IP klien dari header |
| `create_user_` | 2× | Buat akun auth + profil |
| `next_nik_` | 1× | Generate NIK dari angkatan |

---

## 9. Kesimpulan & Rekomendasi

✅ **Konsisten:** 58/58 RPC publik terpakai; tidak ada panggilan ke fungsi yang tidak ada di database; helper internal tidak bocor ke frontend.

⚠️ **Saat mengubah backend:**
1. Rename pada **3 pola dinamis** (bagian 6) harus dilakukan di call-site — tidak terdeteksi oleh pencarian `rpc('...')`.
2. `change_password` dipakai di 2 alur berbeda (paksa ganti password & menu akun) — ubah signature berarti cek dua tempat.
3. `get_state` adalah fungsi terpanas (4 titik + dipanggil rutin untuk badge) — perubahan payload berdampak luas; pertimbangkan kontrak versi jika menambah field.
4. `live_status` dipolling tiap 60 detik per klien aktif — kandidat pertama untuk migrasi ke Supabase Realtime bila beban API naik.

🛠️ **Saran kecil:**
- Tambahkan komentar di `index.html` dekat `gate()` dan `reviewCall()` yang menyebut nama RPC dinamisnya.
- Simpan `sql/bu_supa.sql` sebagai baseline; regenerate dump setiap kali fungsi DB berubah agar dokumentasi ini tetap akurat.

---

*Dokumentasi ini dihasilkan dari scan statis (grep + verifikasi konteks baris) pada 2 Desember 2026.*
