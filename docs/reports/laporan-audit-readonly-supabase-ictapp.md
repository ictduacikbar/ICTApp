# Laporan Pemeriksaan Read-only Supabase

**Project:** ICTApp Project\
**Project Ref:** `pmcvcymtexbenufozqys`\
**Tanggal pemeriksaan:** 5 Desember 2026\
**Metode:** Supabase SQL execution melalui koneksi project\
**Cakupan:** 11 query SELECT/katalog sistem sesuai skrip yang diberikan\
**Dampak:** Tidak ada perubahan skema atau data. Tidak ada baris data
aplikasi yang dibaca.

------------------------------------------------------------------------

## 1. Ringkasan eksekutif

Koneksi ke database berhasil. Semua 11 query pemeriksaan berhasil
dieksekusi dan menghasilkan result set (termasuk result set kosong).

Temuan utama:

1.  Database berjalan pada PostgreSQL **17.11**, database `postgres`,
    role pemeriksa `postgres`.
2.  Belum ditemukan objek database dengan nama yang mengandung
    `website`, `gallery`, atau `galeri` di schema `public` maupun
    `private`.
3.  Tabel `profiles` dan `devices` tersedia dan memiliki RLS aktif.
4.  Tidak ditemukan policy RLS pada `profiles`, `devices`, maupun tabel
    bernama website.
5.  Role `anon` dan `authenticated` tidak memiliki hak
    SELECT/INSERT/UPDATE/DELETE langsung pada `profiles` dan `devices`;
    `service_role` memiliki seluruh hak tersebut.
6.  Ditemukan dua helper function pada schema `private`:
    `me_(p_device text)` dan `staff_(p_device text)`. Keduanya
    `SECURITY DEFINER`.
7.  `has_function_privilege` melaporkan EXECUTE efektif `true` untuk
    ketiga role pada kedua helper, tetapi
    `has_schema_privilege(..., 'USAGE')` bernilai `false` untuk
    ketiganya. Karena itu, nilai EXECUTE tersebut **tidak berarti fungsi
    dapat dipanggil melalui jalur biasa** tanpa akses schema.
8.  Tipe `role` pada `profiles` adalah `text`, bukan enum. Nilai yang
    diperbolehkan dibatasi oleh CHECK constraint: `pelatih`, `pengurus`,
    `peserta`.
9.  Tabel metadata migrasi `supabase_migrations.schema_migrations`
    ditemukan.

**Kesimpulan awal:** database saat ini tampak berfokus pada
autentikasi/profil/perangkat aplikasi. Belum ada objek website/gallery
yang terdeteksi berdasarkan pola nama dalam query. Fondasi autentikasi
yang ada dapat menjadi acuan integrasi, tetapi desain website dinamis
belum dapat ditetapkan hanya dari pemeriksaan ini.

------------------------------------------------------------------------

## 2. Identitas database

  Parameter        Hasil
  ---------------- ------------
  Database         `postgres`
  Current role     `postgres`
  PostgreSQL       `17.11`
  Status koneksi   Berhasil

------------------------------------------------------------------------

## 3. Objek website / gallery

Query katalog objek pada schema `public` dan `private` mencari relasi
dengan nama mengandung `website`, `gallery`, atau `galeri`.

**Hasil: 0 baris.**

Tidak ditemukan tabel, partitioned table, view, materialized view, atau
foreign table yang cocok dengan pola tersebut.

Catatan: hasil ini hanya membuktikan tidak ada objek dengan pola nama
yang dicari pada dua schema tersebut. Ini tidak membuktikan bahwa tidak
ada konten website di schema lain atau dengan nama yang berbeda.

------------------------------------------------------------------------

## 4. Struktur tabel acuan

### 4.1 `public.devices`

    Posisi Kolom         Tipe          Nullable   Default
  -------- ------------- ------------- ---------- ---------
         1 `user_id`     uuid          Tidak      ---
         2 `device_id`   text          Tidak      ---
         3 `bound_at`    timestamptz   Ya         `now()`

### 4.2 `public.profiles`

    Posisi Kolom           Tipe          Nullable   Default
  -------- --------------- ------------- ---------- ---------
         1 `id`            uuid          Tidak      ---
         2 `nik`           text          Tidak      ---
         3 `nama`          text          Tidak      ---
         4 `role`          text          Tidak      ---
         5 `active`        boolean       Tidak      `true`
         6 `must_change`   boolean       Tidak      `true`
         7 `last_login`    timestamptz   Ya         ---
         8 `created_at`    timestamptz   Ya         `now()`
         9 `divisi_id`     bigint        Ya         ---

Tidak ada baris data profil atau perangkat yang dibaca. Nama kolom `nik`
dan `nama` dicatat hanya sebagai metadata struktur.

### 4.3 Constraint yang ditemukan

  -----------------------------------------------------------------------------------------
  Tabel             Constraint                  Jenis             Definisi
  ----------------- --------------------------- ----------------- -------------------------
  `devices`         `devices_pkey`              Primary key       `PRIMARY KEY (user_id)`

  `devices`         `devices_user_id_fkey`      Foreign key       `user_id` →
                                                                  `profiles(id)`,
                                                                  `ON DELETE CASCADE`

  `profiles`        `profiles_divisi_id_fkey`   Foreign key       `divisi_id` →
                                                                  `divisions(id)`,
                                                                  `ON DELETE SET NULL`

  `profiles`        `profiles_id_fkey`          Foreign key       `id` → `auth.users(id)`,
                                                                  `ON DELETE CASCADE`

  `profiles`        `profiles_nik_key`          Unique            `UNIQUE (nik)`

  `profiles`        `profiles_pkey`             Primary key       `PRIMARY KEY (id)`

  `profiles`        `profiles_role_check`       Check             `role` hanya boleh
                                                                  `pelatih`, `pengurus`,
                                                                  atau `peserta`
  -----------------------------------------------------------------------------------------

Implikasi desain: - Satu baris `devices` per `user_id` dijamin oleh
primary key. - Profil terhubung langsung ke `auth.users`. - Penghapusan
user Auth akan menghapus profil melalui cascade; penghapusan profil juga
menghapus baris perangkat terkait melalui cascade. - `divisi_id` boleh
kosong dan akan di-set NULL bila divisi terkait dihapus.

------------------------------------------------------------------------

## 5. Fungsi website dan helper autentikasi

Tidak ditemukan fungsi `public.website_*`. Dua fungsi helper ditemukan
pada schema `private`.

  Fungsi             Argumen           Return       Owner        SECURITY DEFINER
  ------------------ ----------------- ------------ ------------ ------------------
  `private.me_`      `p_device text`   `profiles`   `postgres`   Ya
  `private.staff_`   `p_device text`   `profiles`   `postgres`   Ya

### Ringkasan perilaku fungsi

-   `private.me_(p_device)` mengambil profil berdasarkan `auth.uid()`,
    menolak bila profil tidak ditemukan atau tidak aktif, lalu memeriksa
    apakah `p_device` cocok dengan perangkat yang terikat pada user
    tersebut.
-   `private.staff_(p_device)` memanggil `private.me_(p_device)` lalu
    menolak role `peserta`. Dengan demikian helper ini ditujukan untuk
    akses staf/pengurus/pelatih.
-   Keduanya menetapkan `search_path` ke `public`.
-   ACL eksplisit (`proacl`) bernilai NULL pada hasil katalog; ini
    berarti ACL fungsi menggunakan default/privilege bawaan, bukan
    daftar ACL eksplisit yang tersimpan pada objek.

Definisi fungsi lengkap tidak disalin ke laporan untuk mengurangi
penyebaran detail implementasi internal. Tidak ada secret atau
kredensial yang disertakan.

**Catatan keamanan:** `SECURITY DEFINER` berjalan dengan hak pemilik
fungsi. Fungsi seperti ini perlu ditinjau ketat sebelum dijadikan
fondasi API website. Validasi identitas, validasi perangkat, pembatasan
role, `search_path`, dan hak EXECUTE perlu dipastikan sesuai model akses
yang diinginkan.

------------------------------------------------------------------------

## 6. Hak EXECUTE dan akses schema untuk helper

Hasil pemeriksaan privilege efektif:

  Fungsi             Role                Schema USAGE   Function EXECUTE
  ------------------ ----------------- -------------- ------------------
  `private.me_`      `anon`                     Tidak                 Ya
  `private.me_`      `authenticated`            Tidak                 Ya
  `private.me_`      `service_role`             Tidak                 Ya
  `private.staff_`   `anon`                     Tidak                 Ya
  `private.staff_`   `authenticated`            Tidak                 Ya
  `private.staff_`   `service_role`             Tidak                 Ya

Interpretasi penting:

-   Pemeriksaan EXECUTE dapat bernilai true karena privilege fungsi
    diwarisi, misalnya dari `PUBLIC`.
-   Pemanggilan fungsi tetap memerlukan `USAGE` pada schema.
-   Karena USAGE schema `private` bernilai false untuk ketiga role
    tersebut, hasil ini **bukan bukti bahwa anon/authenticated dapat
    memanggil helper lewat API**.
-   Sebelum migrasi, sebaiknya audit juga konfigurasi schema yang
    diekspos di Data API dan grant pada schema. Jangan membuka schema
    `private` hanya untuk membuat fungsi dapat dipanggil browser.

------------------------------------------------------------------------

## 7. Enum role

**Hasil: 0 baris.**

Tidak ditemukan enum pada schema `public` atau `private` yang cocok
dengan pola `%role%`, maupun enum yang digunakan oleh kolom
`profiles.role`.

Kolom `profiles.role` bertipe `text`; validitas nilainya dijaga oleh
CHECK constraint `profiles_role_check`.

Nilai role yang terdeteksi: - `pelatih` - `pengurus` - `peserta`

------------------------------------------------------------------------

## 8. RLS dan policy

### 8.1 Status RLS

  Tabel                 RLS aktif   FORCE RLS Owner
  ------------------- ----------- ----------- ------------
  `public.devices`             Ya       Tidak `postgres`
  `public.profiles`            Ya       Tidak `postgres`

Tidak ditemukan tabel `website_*` pada cakupan query.

### 8.2 Policy

**Hasil query `pg_policies`: 0 baris.**

Tidak ada policy yang terdaftar untuk `profiles`, `devices`, atau tabel
bernama website pada schema `public`.

Implikasi: - RLS aktif tanpa policy berarti role biasa tidak mendapatkan
akses baris melalui policy yang cocok. - Hal ini konsisten dengan hasil
privilege tabel: `anon` dan `authenticated` juga tidak memiliki grant
tabel langsung. - `service_role` memiliki hak tabel penuh dan secara
umum melewati RLS; jangan gunakan service-role key di browser atau
aplikasi publik. - Owner tabel memiliki perilaku khusus terhadap RLS
kecuali FORCE RLS diaktifkan.

Jangan menambahkan policy generik sebelum alur akses website, identitas
user, dan kepemilikan konten ditentukan.

------------------------------------------------------------------------

## 9. Hak akses tabel efektif

  Tabel        Role                SELECT   INSERT   UPDATE   DELETE
  ------------ ----------------- -------- -------- -------- --------
  `devices`    `anon`               Tidak    Tidak    Tidak    Tidak
  `devices`    `authenticated`      Tidak    Tidak    Tidak    Tidak
  `devices`    `service_role`          Ya       Ya       Ya       Ya
  `profiles`   `anon`               Tidak    Tidak    Tidak    Tidak
  `profiles`   `authenticated`      Tidak    Tidak    Tidak    Tidak
  `profiles`   `service_role`          Ya       Ya       Ya       Ya

Hak akses di atas merupakan hasil pemeriksaan privilege efektif pada
tabel, bukan pembuktian bahwa request aplikasi tertentu berhasil.
Perilaku API juga dipengaruhi schema exposure, RLS, JWT, dan konfigurasi
Data API.

------------------------------------------------------------------------

## 10. Riwayat migrasi

Ditemukan objek berikut:

  Schema                  Objek                 Jenis
  ----------------------- --------------------- -------
  `supabase_migrations`   `schema_migrations`   Tabel

Query hanya memeriksa keberadaan tabel metadata. Isi tabel migrasi tidak
dibaca, sehingga jumlah, urutan, dan status migrasi belum diverifikasi.

------------------------------------------------------------------------

## 11. Rekomendasi sebelum merancang website dinamis

### Prioritas 1 --- Tentukan model akses publik dan admin

Pisahkan kebutuhan website menjadi: - Konten publik yang boleh dibaca
tanpa login. - Konten yang hanya dapat dikelola admin/pengurus. - Konten
privat yang terikat pada user tertentu, bila memang diperlukan.

Jangan memberikan akses browser ke `service_role`.

### Prioritas 2 --- Rancang schema konten secara terpisah

Objek website belum terdeteksi. Pertimbangkan schema/tabel khusus untuk
kebutuhan seperti: - halaman dan section website; - berita/pengumuman; -
galeri media; - kategori/tag; - metadata SEO; - status publikasi dan
jadwal tayang; - audit perubahan konten.

Nama tabel dan relasi final harus mengikuti kebutuhan konten yang telah
disepakati, bukan dibuat hanya berdasarkan asumsi.

### Prioritas 3 --- Tetapkan otorisasi

-   Gunakan role aplikasi yang sudah ada hanya jika maknanya memang
    sesuai.
-   Buat policy RLS spesifik untuk operasi dan tabel.
-   Untuk konten publik, batasi SELECT hanya pada konten yang sudah
    dipublikasikan.
-   Untuk pengelolaan konten, validasi role staf di sisi
    database/server; jangan mengandalkan role yang dikirim dari client.
-   Tinjau ulang penggunaan `SECURITY DEFINER` dan privilege helper
    sebelum dipakai oleh fitur baru.

### Prioritas 4 --- Verifikasi integrasi dan deployment

Sebelum implementasi: 1. Periksa daftar schema yang diekspos oleh Data
API. 2. Periksa grant schema dan fungsi yang benar-benar diperlukan. 3.
Tinjau migration history tanpa mengubahnya. 4. Siapkan migration di
lingkungan pengembangan/branch terlebih dahulu. 5. Uji anon,
authenticated, dan admin dengan skenario akses positif maupun negatif.

------------------------------------------------------------------------

## 12. Batasan pemeriksaan

-   Semua query yang dijalankan adalah SELECT terhadap metadata/katalog
    sistem.
-   Tidak ada INSERT, UPDATE, DELETE, DDL, atau perubahan konfigurasi.
-   Tidak ada isi tabel aplikasi yang dibaca.
-   Isi tabel `supabase_migrations.schema_migrations` tidak dibaca.
-   Definisi helper diringkas; detail internal tidak disebarkan dalam
    laporan.
-   Pemeriksaan ini bukan audit keamanan menyeluruh dan tidak memeriksa
    seluruh schema, seluruh fungsi, seluruh policy, storage bucket, atau
    konfigurasi frontend.

**Status akhir:** Pemeriksaan read-only selesai. Seluruh 11 query
berhasil. Tidak ada perubahan database.
