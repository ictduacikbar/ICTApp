# ICTApp — Dokumentasi Infrastruktur, Kondisi Database, dan Arsitektur

> **Jenis dokumen:** Technical baseline / as-built snapshot  
> **Tanggal audit:** 2 Desember 2026 (WIB)  
> **Sumber utama:** Supabase Management API dan inspeksi katalog PostgreSQL melalui koneksi Supabase ChatGPT  
> **Project:** `ICTApp Project`  
> **Project ref:** `pmcvcymtexbenufozqys`  
> **Status project saat audit:** `ACTIVE_HEALTHY`

---

## 1. Ringkasan Eksekutif

ICTApp saat ini menggunakan Supabase sebagai backend terkelola. Database aktif berada di region Singapore dan menjalankan PostgreSQL 17.11. Infrastruktur database mencakup Supabase Auth, PostgreSQL, Storage, Realtime, Vault, serta schema aplikasi dan schema backup.

Fitur/domain aplikasi yang terlihat dari struktur database dan RPC meliputi:

- Manajemen anggota dan profil pengguna.
- Autentikasi, pengelolaan perangkat, dan pembatasan perangkat per akun.
- Divisi/kelompok ICT Club.
- Absensi dan sesi kegiatan.
- Kas/tagihan dan transaksi pembayaran.
- Event/kegiatan dan keanggotaan event.
- E-Learning: course, pertemuan, materi, tugas, pengumpulan, penilaian, dan progres.
- Notifikasi.
- Pendaftaran anggota baru.

**Catatan penting:** status `ACTIVE_HEALTHY` hanya menyatakan status operasional project saat pemeriksaan. Status ini bukan jaminan bahwa seluruh fungsi aplikasi, kebijakan keamanan, integrasi domain, atau deployment frontend berjalan benar.

### Temuan yang perlu diprioritaskan

1. Seluruh 17 tabel pada schema `public` terdeteksi mengaktifkan RLS, tetapi Supabase Security Advisor melaporkan tabel-tabel aplikasi dengan RLS aktif tanpa policy. Ini perlu ditinjau segera. Akses melalui RPC `SECURITY DEFINER` mungkin memang menjadi pola desain, tetapi harus diverifikasi satu per satu.
2. Security Advisor melaporkan 58 fungsi `SECURITY DEFINER` dapat dipanggil role `authenticated`, dan 2 fungsi dapat dipanggil `anon`.
3. Empat fungsi pada schema `private` terdeteksi memiliki `search_path` yang mutable/tidak ditetapkan.
4. Proteksi pemeriksaan password bocor (Leaked Password Protection) dinyatakan nonaktif.
5. Ada 15 foreign key yang dilaporkan belum memiliki index pendukung.
6. Tidak ada Supabase Edge Function yang terdaftar pada project saat audit.
7. Tidak ada development branch Supabase yang terdaftar.
8. Riwayat migration yang terdaftar berisi lima migration, dengan migration terakhir `20261028220317`.

Tidak ada perubahan data, schema, policy, function, maupun konfigurasi yang dilakukan dalam audit ini. Operasi yang dilakukan bersifat inspeksi/read-only.

---

## 2. Identitas dan Infrastruktur Supabase

| Komponen | Kondisi saat audit |
|---|---|
| Nama project | ICTApp Project |
| Project ref | `pmcvcymtexbenufozqys` |
| Project URL | `https://pmcvcymtexbenufozqys.supabase.co` |
| Region | `ap-southeast-1` (Singapore) |
| Database host | `db.pmcvcymtexbenufozqys.supabase.co` |
| PostgreSQL engine | 17 |
| PostgreSQL build | 17.11.0.003 |
| Release channel | GA |
| Status | `ACTIVE_HEALTHY` |
| Tanggal dibuat | 23 Oktober 2026 |
| Development branches | Tidak ada |
| Supabase Edge Functions | Tidak ada yang terdaftar |

### Layanan Supabase yang teridentifikasi

- **Database:** PostgreSQL 17.
- **Auth:** schema `auth`, termasuk user, identity, session, refresh token, MFA dan audit log.
- **Storage:** schema `storage`, termasuk bucket dan object metadata.
- **Realtime:** schema `realtime`.
- **Vault:** schema `vault`, extension `supabase_vault` terpasang.
- **GraphQL:** schema `graphql` dan `graphql_public` tersedia.
- **Extensions:** antara lain `pgcrypto`, `uuid-ossp`, `pg_stat_statements`, `vector`, `pg_net`, `pg_cron`, `pg_graphql`, PostGIS dan extension pendukung lainnya.

Daftar extension yang dikembalikan oleh API memuat katalog extension yang tersedia dan extension yang benar-benar terpasang. Extension yang memiliki `installed_version` tidak null pada hasil audit:
- `supabase_vault` 0.3.1
- `uuid-ossp` 1.1
- `pgcrypto` 1.3
- `plpgsql` 1.0
- `pg_stat_statements` 1.11

Extension lain yang hanya memiliki `default_version` pada hasil API tidak boleh dianggap sudah aktif/terpasang.

---

## 3. Arsitektur Sistem (As-Is)

Diagram berikut menggambarkan komponen yang **terverifikasi** dari inspeksi Supabase dan konteks implementasi ICTApp. Komponen frontend, Cloudflare Worker, DNS, dan deployment hosting belum diverifikasi langsung pada audit ini.

```mermaid
flowchart TB
    U[Pengguna: Anggota / Pengurus / Pelatih]
    FE[ICTApp Web Client<br/>Belum diaudit pada sesi ini]
    CF[Cloudflare / Worker<br/>Konfigurasi belum diaudit]
    API[Supabase API Gateway]
    AUTH[Supabase Auth]
    DB[(PostgreSQL 17<br/>ICTApp Project)]
    RPC[Public RPC Functions<br/>58 fungsi public terdaftar]
    PRIV[Private helper functions<br/>14 fungsi private terdaftar]
    ST[Supabase Storage]
    RT[Supabase Realtime]
    VAULT[Supabase Vault]

    U --> FE
    FE --> CF
    CF --> API
    API --> AUTH
    API --> RPC
    RPC --> DB
    RPC --> PRIV
    API --> ST
    API --> RT
    DB --> VAULT
```

### Pola backend yang teramati

- Schema `public` menjadi schema utama aplikasi dan memiliki 17 tabel.
- Schema `private` menampung helper logic, termasuk helper otorisasi/validasi dan fungsi internal.
- Banyak RPC pada schema `public` menggunakan `SECURITY DEFINER` dan menerima parameter `p_device`.
- Tabel `public.devices` menghubungkan `user_id` dengan `device_id`; unique index pada `user_id` mengindikasikan satu baris perangkat terikat per user.
- `public.profiles.id` berelasi ke `auth.users.id`, sehingga identitas aplikasi terhubung dengan identitas Supabase Auth.
- Schema `backup_v2_4_3` dan `backup_v2_5_1` menyimpan tabel snapshot/backup struktur aplikasi dari versi terdahulu.

### Hal yang belum dapat dipastikan

- Framework dan versi frontend, struktur source code, build pipeline, dan hosting.
- Apakah request aplikasi melewati Cloudflare Worker atau langsung ke Supabase.
- Konfigurasi DNS, custom domain, SSL/TLS, cache, WAF, dan aturan Cloudflare.
- Environment variable frontend dan Worker.
- Konfigurasi provider login, SMTP/email, redirect URL, session lifetime, MFA, dan rate limits Auth secara menyeluruh.
- Bucket Storage aktif, visibility bucket, dan policy object.
- Publication/channel Realtime yang dipakai aplikasi.
- Jadwal `pg_cron` atau job eksternal yang berjalan.
- Integrasi pihak ketiga di luar Supabase.

---

## 4. Schema Database

Schema non-sistem yang terdeteksi:

| Schema | Peran |
|---|---|
| `public` | Tabel dan RPC utama aplikasi ICTApp |
| `private` | Helper function dan tabel internal |
| `backup_v2_4_3` | Snapshot tabel versi 2.4.3 |
| `backup_v2_5_1` | Snapshot tabel versi 2.5.1 |
| `auth` | Supabase Authentication |
| `storage` | Supabase Storage |
| `realtime` | Supabase Realtime |
| `vault` | Secret Vault |
| `extensions` | Extension PostgreSQL |
| `graphql` | Infrastruktur GraphQL |
| `graphql_public` | Endpoint/schema GraphQL publik |
| `supabase_migrations` | Metadata migration Supabase |

### 4.1 Tabel aplikasi — schema `public`

Total terdeteksi: **17 tabel**.

| Tabel | Fungsi berdasarkan nama dan struktur |
|---|---|
| `profiles` | Profil anggota/pengguna aplikasi; PK `id` UUID, NIK unik, nama, role, status aktif, flag ganti password, divisi |
| `devices` | Binding perangkat per pengguna; PK/unique `user_id`, `device_id`, `bound_at` |
| `divisions` | Master divisi |
| `registrations` | Pengajuan pendaftaran anggota, status review dan aktivasi |
| `sessions` | Sesi/pertemuan kegiatan, tanggal, judul, nominal, gate pengurus/peserta |
| `attendance` | Catatan kehadiran berdasarkan sesi dan pengguna |
| `cash_bills` | Tagihan kas anggota per sesi |
| `transactions` | Pembayaran/transaksi terhadap tagihan |
| `events` | Data kegiatan/event, jadwal, lokasi, status dan approval |
| `event_members` | Keikutsertaan anggota dalam event, peran dan tugas |
| `courses` | Kelas/materi E-Learning, dapat dikaitkan ke divisi |
| `course_meetings` | Pertemuan/modul dalam course, status review |
| `course_items` | Konten pertemuan; jenis, judul, isi, URL dan urutan |
| `assignments` | Tugas pada pertemuan E-Learning |
| `submissions` | Pengumpulan tugas, link, nilai, feedback dan penilai |
| `meeting_progress` | Progres penyelesaian pertemuan per pengguna |
| `notifications` | Notifikasi pengguna, target, waktu dibuat dan waktu dibaca |

### 4.2 Struktur kolom inti

#### `profiles`
- `id UUID` — primary key dan foreign key ke `auth.users.id`.
- `nik TEXT` — unique.
- `nama TEXT`.
- `role TEXT`.
- `active BOOLEAN` — default `true`.
- `must_change BOOLEAN` — default `true`.
- `last_login TIMESTAMPTZ`.
- `created_at TIMESTAMPTZ`.
- `divisi_id BIGINT` — foreign key ke `divisions.id`.

#### `devices`
- `user_id UUID` — primary key dan foreign key ke `profiles.id`.
- `device_id TEXT`.
- `bound_at TIMESTAMPTZ` — default `now()`.

#### `divisions`
- `id BIGINT` — primary key, sequence.
- `nama TEXT` — unique.

#### `registrations`
- `id BIGINT` — primary key, sequence.
- `nama`, `hp`, `divisi_id`, `catatan`.
- `status` — default `MENUNGGU`.
- `angkatan`, `alasan`, `reviewed_by`, `reviewed_at`.
- `activated_by`, `activated_at`, `nik`, `created_at`.

#### `sessions`, `attendance`, `cash_bills`, `transactions`
- `sessions`: `id`, `tanggal`, `judul`, `nominal`, `gate_pengurus`, `gate_peserta`, metadata pembukaan gate.
- `attendance`: `id`, `session_id`, `user_id`, `tanggal`, `waktu`, `device_id`.
- `cash_bills`: `id`, `session_id`, `tanggal`, `user_id`, `tagihan`, `dibayar`, `status`.
- `transactions`: `id`, `bill_id`, `user_id`, `jumlah`, `metode`, `catatan`, `oleh`, `created_at`.

#### `events`, `event_members`
- `events`: `id`, `judul`, `deskripsi`, `lokasi`, `mulai`, `selesai`, `status`, alasan dan metadata approval.
- `event_members`: `event_id`, `user_id`, `peran`, `tugas`, `status`, `ditambah_oleh`, `updated_at`.

#### Modul E-Learning
- `courses`: `id`, `judul`, `deskripsi`, `divisi_id`, status, pembuat, reviewer dan timestamp.
- `course_meetings`: `id`, `course_id`, `nomor`, `judul`, `deskripsi`, status, alasan, pembuat dan reviewer.
- `course_items`: `id`, `meeting_id`, `urut`, `jenis`, `judul`, `isi`, `url`.
- `assignments`: `id`, `meeting_id`, `judul`, `instruksi`, `tenggat`.
- `submissions`: `id`, `assignment_id`, `user_id`, `link`, `catatan`, `dikumpulkan_at`, `nilai`, `feedback`, `dinilai_oleh`, `dinilai_at`.
- `meeting_progress`: `meeting_id`, `user_id`, `done_at`.

#### `notifications`
- `id`, `user_id`, `tipe`, `judul`, `isi`, `target_jenis`, `target_id`, `created_at`, `read_at`.

> Daftar di atas merangkum kolom inti yang berhasil diperoleh dari katalog. Untuk detail lengkap termasuk seluruh tipe, nullability, default, constraint, dan komentar, gunakan `information_schema.columns`, `pg_constraint`, dan `pg_description` pada saat membuat schema dump final.

### 4.3 Schema backup

`backup_v2_4_3` memiliki 10 tabel:
- `function_defs`
- `row_counts`
- `t_assignments`
- `t_course_meetings`
- `t_courses`
- `t_event_members`
- `t_events`
- `t_profiles`
- `t_registrations`
- `t_submissions`

`backup_v2_5_1` memiliki 2 tabel:
- `function_defs`
- `role_settings`

Nama tabel menunjukkan snapshot versi sebelumnya. Jangan menghapus atau mengubah schema backup sebelum memastikan fungsi pemulihan, isi snapshot, dan ketergantungan aplikasi.

### 4.4 Schema `private`

- `rate_events` — tabel internal terkait rate limiting; terdeteksi tanpa primary key dan dengan RLS aktif tanpa policy menurut Security Advisor.
- Helper function terdeteksi: `can_course_`, `can_edit_`, `client_ip_`, `create_user_`, `hadir_`, `jkt_today`, `me_`, `next_nik_`, `notify_`, serta helper internal lainnya.
- Terdapat 14 function pada schema `private`.

---

## 5. Relasi Data dan ERD Konseptual

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "id"
    PROFILES ||--o| DEVICES : "user_id"
    DIVISIONS ||--o{ PROFILES : "divisi_id"
    DIVISIONS ||--o{ COURSES : "divisi_id"
    DIVISIONS ||--o{ REGISTRATIONS : "divisi_id"

    SESSIONS ||--o{ ATTENDANCE : "session_id"
    PROFILES ||--o{ ATTENDANCE : "user_id"
    SESSIONS ||--o{ CASH_BILLS : "session_id"
    PROFILES ||--o{ CASH_BILLS : "user_id"
    CASH_BILLS ||--o{ TRANSACTIONS : "bill_id"
    PROFILES ||--o{ TRANSACTIONS : "user_id"

    EVENTS ||--o{ EVENT_MEMBERS : "event_id"
    PROFILES ||--o{ EVENT_MEMBERS : "user_id"

    COURSES ||--o{ COURSE_MEETINGS : "course_id"
    COURSE_MEETINGS ||--o{ COURSE_ITEMS : "meeting_id"
    COURSE_MEETINGS ||--o{ ASSIGNMENTS : "meeting_id"
    ASSIGNMENTS ||--o{ SUBMISSIONS : "assignment_id"
    PROFILES ||--o{ SUBMISSIONS : "user_id"
    COURSE_MEETINGS ||--o{ MEETING_PROGRESS : "meeting_id"
    PROFILES ||--o{ MEETING_PROGRESS : "user_id"
    PROFILES ||--o{ NOTIFICATIONS : "user_id"
```

Relasi pada diagram mengikuti foreign key yang ditemukan. `AUTH_USERS` adalah tabel `auth.users`; `PROFILES` adalah `public.profiles`. Diagram tidak mencakup seluruh constraint internal Supabase.

### Unique key dan index penting yang terdeteksi

- `profiles`: PK `id`, unique `nik`.
- `divisions`: PK `id`, unique `nama`.
- `devices`: unique/PK `user_id`.
- `sessions`: PK `id`, unique `tanggal`.
- `attendance`: PK `id`, unique `(session_id, user_id)`.
- `cash_bills`: PK `id`, unique `(session_id, user_id)`.
- `registrations`: PK `id`, partial unique `hp` untuk status `MENUNGGU` atau `DISETUJUI`.
- `event_members`: composite PK `(event_id, user_id)`.
- `course_meetings`: unique `(course_id, nomor)`.
- `submissions`: unique `(assignment_id, user_id)`.
- `meeting_progress`: composite PK `(meeting_id, user_id)`.
- `notifications`: PK `id`, index `(user_id, id DESC)` dan partial index untuk notifikasi belum dibaca.

---

## 6. Database Functions / RPC

Hasil katalog menemukan:
- **58 function** pada schema `public`.
- **14 function** pada schema `private`.
- Banyak function aplikasi menggunakan PL/pgSQL dan `SECURITY DEFINER`.
- Tidak ada Edge Function Supabase yang terdaftar.

### 6.1 Kelompok fungsi aplikasi yang terlihat

**Autentikasi, profil, perangkat, dan anggota**
- `activate_registration`
- `change_password`
- `claim_device`
- `get_state`
- `live_status`
- `member_action`
- `save_member`
- `set_divisi`
- `list_members`

**Divisi dan administrasi**
- `list_divisions`
- `public_divisions`
- `save_division`
- `delete_division`
- `group_by_divisi`
- `group_games`

**Absensi dan sesi**
- `do_absen`
- `hadir_` (helper private)
- `list_attendance`
- `report_kehadiran`
- `report`
- `open_gate`
- `close_gate`

**Kas dan pembayaran**
- `list_unpaid`
- `my_bills`
- `pay_bill`

**Event**
- `list_events`
- `events_range`
- `event_candidates`
- `event_choice`
- `event_detail`
- `save_event`
- `delete_event`
- `review_event`
- `add_event_members`
- `remove_event_member`

**E-Learning**
- `list_courses`
- `course_detail`
- `save_course`
- `delete_course`
- `save_meeting`
- `meeting_detail`
- `delete_meeting`
- `review_course`
- `review_meeting`
- `save_item`
- `delete_item`
- `save_assignment`
- `delete_assignment`
- `submit_assignment`
- `list_submissions`
- `grade_submission`
- `my_grades`
- `mark_meeting_done`

**Notifikasi**
- `list_notifications`
- `mark_notifications_read`
- `delete_notifications`

**Pendaftaran**
- `submit_registration`
- `list_registrations`
- `review_registration`
- `activate_registration`

Daftar kelompok di atas merupakan inventaris nama fungsi yang tampak pada hasil katalog dan Security Advisor; beberapa nama dapat muncul dalam daftar linting karena hak eksekusi. Untuk inventaris signature lengkap, definisi SQL, return type, grant EXECUTE, dan dependency, lakukan dump `pg_proc`/`pg_get_functiondef()` secara terpisah. Tidak ada isi function atau kredensial yang disalin ke dokumen ini.

### 6.2 Catatan keamanan RPC

`SECURITY DEFINER` menjalankan function dengan privilege pemilik function, bukan privilege pemanggil biasa. Karena itu setiap function perlu memvalidasi identitas, role, kepemilikan data, dan binding perangkat secara eksplisit. Parameter `p_device` tidak otomatis membuktikan bahwa pemanggil berhak melakukan aksi.

Pola audit yang disarankan:
1. Pastikan function memverifikasi `auth.uid()` dan status akun.
2. Pastikan `p_device` dibandingkan dengan binding aktif pada `public.devices`.
3. Pastikan role/otorisasi dicek di sisi server, bukan hanya dari UI.
4. Gunakan `SET search_path` eksplisit yang aman atau referensi schema yang fully-qualified.
5. Batasi `EXECUTE` kepada role yang memang memerlukan function tersebut.
6. Hindari mempercayai `user_metadata` sebagai sumber otorisasi.
7. Uji setiap jalur RPC sebagai `anon`, user biasa, pengurus, pelatih, dan administrator sesuai model role.

---

## 7. Supabase Auth dan Pengikatan Perangkat

### Struktur yang teramati

- `auth.users` terhubung ke `public.profiles` melalui `profiles.id` → `auth.users.id`.
- `public.profiles.nik` memiliki unique constraint/index.
- `public.devices.user_id` menjadi PK/unique key dan FK ke `profiles.id`.
- `public.devices.device_id` menyimpan identitas perangkat dan `bound_at` mencatat waktu binding.
- Tabel Auth internal yang terdeteksi mencakup `users`, `identities`, `sessions`, `refresh_tokens`, MFA, audit log, dan tabel pendukung OAuth/SSO.

### Alur konseptual (perlu verifikasi dari definisi function dan frontend)

1. Pengguna login melalui Supabase Auth.
2. Aplikasi mengaitkan user Auth dengan profil ICTApp.
3. RPC menguji status akun dan perangkat.
4. Perangkat yang diizinkan disimpan pada `public.devices`.
5. Operasi aplikasi dilakukan melalui RPC dengan parameter perangkat dan validasi server-side.

Fungsi `claim_device(p_device text)` terdeteksi sebagai `SECURITY DEFINER` dan dapat dipanggil role `authenticated`. Detail algoritma reset perangkat, batas jumlah perangkat, dan prosedur recovery harus dikonfirmasi dengan membaca definisi function lengkap. Dokumen ini tidak mengasumsikan alur reset perangkat yang belum diperiksa.

### Temuan Auth

- Leaked Password Protection dinyatakan **disabled** oleh Security Advisor.
- Jumlah user Auth yang terlihat pada metadata tabel saat inspeksi: 59 baris. Ini adalah hitungan metadata tabel, bukan daftar identitas; tidak ada data personal pengguna yang dimasukkan ke dokumen.
- Konfigurasi provider, redirect URL, SMTP, masa berlaku token, dan MFA belum diaudit.

---

## 8. RLS dan Security Posture

### Status RLS tabel `public`

Semua 17 tabel `public` terdeteksi memiliki RLS aktif. Pemeriksaan katalog menunjukkan `FORCE ROW LEVEL SECURITY = false` pada tabel-tabel tersebut.

Namun, Security Advisor mengeluarkan temuan `rls_enabled_no_policy` untuk tabel aplikasi `public` dan tabel backup/internal. Pemeriksaan katalog policy yang dilakukan melalui koneksi ini juga tidak mengembalikan baris policy pada schema yang diperiksa. Temuan ini perlu dikonfirmasi ulang melalui SQL Editor/Database role yang sesuai sebelum mengambil tindakan.

**Implikasi:** RLS aktif tanpa policy umumnya menolak akses langsung melalui role API biasa, tetapi akses `SECURITY DEFINER` dapat melewati RLS bergantung pada owner/function context. Jangan menambahkan policy generik atau menonaktifkan RLS hanya untuk membuat aplikasi kembali berfungsi.

### Temuan Security Advisor yang terverifikasi

| Temuan | Jumlah terdampak | Tingkat |
|---|---:|---|
| `SECURITY DEFINER` dapat dipanggil `anon` | 2 fungsi | Warning |
| `SECURITY DEFINER` dapat dipanggil `authenticated` | 58 fungsi | Warning |
| Function `search_path` mutable | 4 fungsi private | Warning |
| Leaked Password Protection disabled | 1 konfigurasi Auth | Warning |

Fungsi `anon` yang disebut secara eksplisit:
- `public.public_divisions()`
- `public.submit_registration(p_nama text, p_hp text, p_divisi bigint, p_catatan text, p_website text)`

Empat fungsi private dengan temuan mutable search path:
- `private.can_course_`
- `private.can_edit_`
- `private.client_ip_`
- `private.jkt_today`

Temuan bukan bukti otomatis bahwa fungsi tersebut rentan dieksploitasi. Temuan menunjukkan area yang harus ditinjau berdasarkan perilaku function, grant, validasi, dan kebutuhan akses yang sah.

### Rekomendasi urutan remediasi

1. Ekspor definisi seluruh 58 RPC `SECURITY DEFINER` dan review validasi otorisasi.
2. Review dua RPC yang bisa dipanggil `anon`, khususnya anti-spam/rate-limit untuk pendaftaran publik.
3. Tambahkan `search_path` aman/eksplisit pada empat helper private setelah uji dependency.
4. Audit RLS dan policy setiap tabel satu per satu, termasuk akses yang memang sengaja melalui RPC.
5. Aktifkan Leaked Password Protection setelah menilai dampak UX dan kompatibilitas.
6. Tinjau hak `EXECUTE` dan revoke akses yang tidak diperlukan.
7. Tambahkan index untuk foreign key yang benar-benar sering digunakan setelah melihat query plan dan beban aktual.

---

## 9. Temuan Performa Database

Security/Performance Advisor mengidentifikasi **15 foreign key tanpa covering index**:

- `assignments.meeting_id`
- `attendance.user_id`
- `cash_bills.user_id`
- `course_items.meeting_id`
- `course_meetings.dibuat_oleh`
- `courses.dibuat_oleh`
- `courses.divisi_id`
- `event_members.user_id`
- `events.dibuat_oleh`
- `meeting_progress.user_id`
- `profiles.divisi_id`
- `registrations.divisi_id`
- `submissions.user_id`
- `transactions.bill_id`
- `transactions.user_id`

Advisor juga menemukan tabel tanpa primary key pada:
- `backup_v2_4_3.row_counts`
- `backup_v2_4_3.t_assignments`
- `backup_v2_4_3.t_course_meetings`
- `backup_v2_4_3.t_courses`
- `backup_v2_4_3.t_event_members`
- `backup_v2_4_3.t_events`
- `backup_v2_4_3.t_profiles`
- `backup_v2_4_3.t_registrations`
- `backup_v2_4_3.t_submissions`
- `backup_v2_5_1.function_defs`
- `backup_v2_5_1.role_settings`
- `private.rate_events`

Tabel backup dapat memang sengaja berupa snapshot tanpa PK. Jangan menambahkan PK secara massal sebelum memahami cara data backup dibuat dan digunakan.

---

## 10. Storage, Realtime, Vault, dan Edge Functions

### Storage
Schema `storage` dan tabel metadata seperti `buckets` serta `objects` tersedia. Audit ini belum memeriksa bucket aktual, visibility, ukuran file, object policy, maupun isi file.

### Realtime
Schema `realtime` tersedia dan memiliki tabel internal `messages`, `subscription`, serta function internal Realtime. Belum diverifikasi tabel aplikasi mana yang masuk publication dan apakah frontend menggunakan channel Realtime.

### Vault
Extension `supabase_vault` versi 0.3.1 terpasang dan schema `vault` tersedia. Jangan pernah memasukkan isi secret, API key, password, JWT, atau service role key ke dokumen arsitektur yang dibagikan.

### Edge Functions
API Supabase mengembalikan daftar Edge Functions kosong. Jika ada backend Cloudflare Worker, Worker tersebut berada di luar inventaris Edge Functions Supabase dan perlu diperiksa dari akun Cloudflare/repository.

---

## 11. Riwayat Migration

Lima migration tercatat:

| Version | Nama |
|---|---|
| `20261026215633` | `backup_v2_4_3_before_v2_5` |
| `20261026215731` | `v2_5_notifications_and_event_tugas` |
| `20261026215811` | `fix_submit_assignment_regex_limit` |
| `20261026223632` | `v2_5_1_delete_notifications_and_live_status` |
| `20261028220317` | `v2_5_1_security_registration_rate_limit` |

Tidak ada development branch yang terdaftar pada saat audit.

Migration history tidak selalu sama dengan seluruh perubahan manual yang pernah dilakukan langsung di SQL Editor. Untuk memastikan tidak ada schema drift, bandingkan migration repository dengan schema live menggunakan Supabase CLI atau schema dump.

---

## 12. Infrastruktur Aplikasi di Luar Supabase

Berdasarkan konteks proyek yang sebelumnya diberikan pemilik, komponen berikut merupakan bagian dari rencana/arsitektur ICTApp yang perlu dipertahankan dan diverifikasi:

| Komponen | Informasi yang tersedia | Status verifikasi audit ini |
|---|---|---|
| GitHub repository | `https://github.com/askhacking/ICTApp.git` | Belum diinspeksi pada sesi ini |
| Cloudflare | Digunakan dalam infrastruktur ICTApp | Akun/konfigurasi belum diperiksa |
| Cloudflare Worker | Disebut sebagai bagian backend/deployment | Source dan deployment belum diperiksa |
| Domain aplikasi | Pernah dibahas migrasi/perubahan domain | DNS dan domain aktif belum diperiksa |
| Frontend | ICTApp web client | Framework, versi, build, dan hosting belum diperiksa |
| Supabase | Project `pmcvcymtexbenufozqys` | Terverifikasi |

**Prinsip perubahan:** jangan mengganti arsitektur yang sudah berjalan tanpa audit repository, Worker, database, dan konfigurasi domain. Pertahankan authentication, absensi, kas, serta RPC yang masih digunakan sampai dependency map selesai dibuat.

---

## 13. Checklist Audit Lanjutan

### Prioritas kritis — keamanan dan akses
- [ ] Ambil definisi lengkap seluruh RPC `public` dan `private`.
- [ ] Review `claim_device`, alur reset perangkat, dan validasi binding.
- [ ] Review semua `SECURITY DEFINER` dan grant `EXECUTE`.
- [ ] Validasi RLS dan policy per tabel melalui koneksi database yang tepat.
- [ ] Review fungsi pendaftaran publik dan mekanisme rate limit.
- [ ] Review role matrix: anggota, pengurus, pelatih, admin/root.
- [ ] Periksa Auth redirect URL, provider, password policy, dan leaked password protection.

### Prioritas tinggi — kesinambungan sistem
- [ ] Audit repository GitHub dan cocokkan dengan schema live.
- [ ] Audit Cloudflare Worker, environment binding, route, dan deployment.
- [ ] Audit DNS, custom domain, SSL/TLS, dan redirect.
- [ ] Petakan seluruh endpoint frontend ke RPC yang dipanggil.
- [ ] Verifikasi bucket Storage, policy, dan object.
- [ ] Verifikasi Realtime publication dan subscription.

### Prioritas menengah — performa dan operasional
- [ ] Evaluasi 15 foreign key yang belum ter-index.
- [ ] Review query lambat dan penggunaan `pg_stat_statements`.
- [ ] Verifikasi backup otomatis, PITR/retention, dan prosedur restore.
- [ ] Review log Auth, Postgres, API, dan Worker.
- [ ] Review migration drift dan prosedur release/rollback.
- [ ] Dokumentasikan jadwal job dan integrasi eksternal.

---

## 14. Backup dan Pemulihan

Dokumen ini **bukan backup database** dan tidak dapat digunakan untuk restore data.

Untuk backup yang dapat dipulihkan, simpan secara terpisah:
1. Schema dump SQL lengkap (DDL, constraint, index, trigger, function, policy, grants).
2. Data dump sesuai kebutuhan dan klasifikasi data.
3. Storage object backup bila ada file yang harus dipertahankan.
4. Konfigurasi Auth yang relevan (tanpa secret).
5. Source code frontend dan Worker.
6. Migration files dari repository.
7. Prosedur restore dan hasil uji restore berkala.

Gunakan `pg_dump`/Supabase CLI atau mekanisme backup resmi. DBeaver dapat digunakan untuk export, tetapi pastikan function, trigger, policy, grant, sequence, dan schema non-public ikut tercakup. Simpan secret dan credential di secret manager, bukan di repository atau dokumen ini.

---

## 15. Batasan dan Akurasi Dokumen

Dokumen ini adalah **snapshot hasil inspeksi pada 2 Desember 2026**, bukan jaminan kondisi real-time setelah tanggal tersebut.

Yang telah diperiksa:
- Status dan metadata project Supabase.
- Database engine dan region.
- Inventaris schema dan tabel.
- Kolom inti schema `public`.
- Foreign key dan index aplikasi.
- Inventaris function schema `public`/`private` secara katalog.
- Status Edge Functions, migration, branch, dan extension.
- Hasil Security/Performance Advisor.

Yang belum diperiksa:
- Source code dan deployment GitHub.
- Akun Cloudflare dan Worker.
- DNS/domain dan hosting.
- Definisi SQL lengkap semua function.
- Seluruh isi policy/grant melalui jalur akses alternatif.
- Konfigurasi Auth lengkap.
- Bucket dan object Storage.
- Realtime publication.
- Data bisnis rinci dan validitas data.
- Backup/PITR dan hasil uji restore.

Tidak ada password, service role key, secret, JWT, data pribadi anggota, atau isi tabel bisnis yang dicantumkan.

---

## 16. Referensi Teknis

- Supabase Dashboard: `https://supabase.com/dashboard/project/pmcvcymtexbenufozqys`
- Supabase Project API URL: `https://pmcvcymtexbenufozqys.supabase.co`
- Repository ICTApp (diberikan pemilik): `https://github.com/askhacking/ICTApp.git`
- Supabase Database Linter: `https://supabase.com/docs/guides/database/database-linter`
- Supabase API Security: `https://supabase.com/docs/guides/api/securing-your-api`
- Supabase Password Security: `https://supabase.com/docs/guides/auth/password-security`

---

**Akhir dokumen — ICTApp Technical Baseline**
