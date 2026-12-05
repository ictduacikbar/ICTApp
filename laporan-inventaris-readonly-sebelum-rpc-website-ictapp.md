# Laporan Inventaris Read-only Sebelum Migration RPC Website --- ICTApp

**Project:** ICTApp Project\
**Project Ref:** `pmcvcymtexbenufozqys`\
**Tanggal pemeriksaan:** 5 Desember 2026\
**Database:** `postgres` --- PostgreSQL 17.11\
**Metode:** Eksekusi langsung melalui koneksi Supabase\
**Cakupan:** 5 query SELECT terhadap katalog PostgreSQL dan metadata
kolom

------------------------------------------------------------------------

## 1. Ringkasan eksekutif

Seluruh **5 query berhasil dijalankan**.

Temuan utama:

1.  Belum ada fungsi bernama `website_*` di schema `public` maupun
    `private`; tidak ditemukan konflik nama atau overload berdasarkan
    pola tersebut.
2.  Dua helper autentikasi tersedia di schema `private`:
    `me_(p_device text)` dan `staff_(p_device text)`. Keduanya dimiliki
    `postgres` dan menggunakan `SECURITY DEFINER`.
3.  Kedua helper menetapkan `search_path` ke `public`; ACL eksplisit
    fungsi (`proacl`) bernilai NULL.
4.  Role `anon`, `authenticated`, dan `service_role` memiliki USAGE pada
    schema `public`, tetapi tidak memiliki CREATE.
5.  Metadata kolom untuk `profiles` dan tiga tabel website berhasil
    diinventarisasi.
6.  Ketiga tabel website dimiliki `postgres`, RLS aktif, dan FORCE RLS
    tidak aktif.

**Kesimpulan:** belum ada RPC website dengan prefix `website_` yang
berpotensi bentrok. Helper autentikasi yang ada dapat menjadi dependensi
untuk RPC baru, tetapi karena keduanya `SECURITY DEFINER`, desain RPC
harus mempertahankan validasi identitas/role dan membatasi privilege
secara eksplisit.

------------------------------------------------------------------------

## 2. Fungsi website yang sudah ada

**Hasil: 0 baris.**

Tidak ditemukan fungsi dengan nama `website_*` pada schema: - `public` -
`private`

Artinya, berdasarkan pencarian nama tersebut, tidak ada fungsi website
yang sudah ada dan tidak ada overload yang perlu dipertimbangkan untuk
prefix `website_`.

Catatan: query ini tidak mencari fungsi dengan nama lain yang mungkin
memiliki fungsi bisnis serupa.

------------------------------------------------------------------------

## 3. Helper autentikasi yang tersedia

Dua fungsi ditemukan:

  ----------------------------------------------------------------------------------
  Schema      Fungsi      Argumen           Return       Owner              SECURITY
                                                                             DEFINER
  ----------- ----------- ----------------- ------------ ------------ --------------
  `private`   `me_`       `p_device text`   `profiles`   `postgres`               Ya

  `private`   `staff_`    `p_device text`   `profiles`   `postgres`               Ya
  ----------------------------------------------------------------------------------

### Perilaku `private.me_(p_device text)`

Secara ringkas: - Mengambil profil berdasarkan `auth.uid()`. - Menolak
jika profil tidak ditemukan atau tidak aktif. - Memeriksa kecocokan
`p_device` dengan perangkat yang terikat pada user. - Mengembalikan
record profil jika pemeriksaan lolos.

### Perilaku `private.staff_(p_device text)`

-   Memanggil `private.me_(p_device)`.
-   Menolak role `peserta`.
-   Mengembalikan profil untuk role yang lolos pemeriksaan.

### Konfigurasi fungsi

  Fungsi             `proconfig`            `proacl`
  ------------------ ---------------------- ----------
  `private.me_`      `search_path=public`   NULL
  `private.staff_`   `search_path=public`   NULL

Definisi fungsi diperiksa untuk memahami dependensi, tetapi tidak
disalin mentah ke laporan. Tidak ditemukan kredensial atau secret yang
perlu dicantumkan.

**Catatan keamanan penting:** - `SECURITY DEFINER` membuat fungsi
berjalan dengan hak pemiliknya. Validasi dalam body fungsi menjadi
bagian penting dari batas keamanan. - `search_path` sudah ditetapkan,
tetapi untuk RPC baru tetap disarankan memakai schema-qualified
reference pada objek sensitif dan menetapkan `search_path` yang aman
secara eksplisit. - `proacl = NULL` berarti tidak ada ACL eksplisit yang
tercatat pada fungsi; privilege default/bawaan perlu dipahami dan
diverifikasi sebelum RPC diekspos. - Jangan membuka schema `private` ke
Data API hanya agar helper dapat dipanggil langsung dari browser. -
Jangan menganggap helper `staff_` otomatis cocok untuk semua RPC website
tanpa memeriksa kebutuhan role dan device-binding masing-masing operasi.

------------------------------------------------------------------------

## 4. Hak akses schema `public`

  Role                USAGE   CREATE
  ----------------- ------- --------
  `anon`                 Ya    Tidak
  `authenticated`        Ya    Tidak
  `service_role`         Ya    Tidak

Interpretasi: - Ketiga role dapat menggunakan objek dalam schema
`public` jika privilege objek dan RLS mengizinkan. - Ketiganya tidak
dapat membuat objek baru di schema `public`. - Hasil ini tidak
menghalangi migration yang dijalankan oleh role pemilik/administrator
seperti `postgres`. - Tidak perlu memberikan CREATE ke role aplikasi
untuk membuat RPC website.

------------------------------------------------------------------------

## 5. Inventaris kolom

Query mengembalikan metadata kolom dari empat tabel. Tidak ada isi baris
tabel yang dibaca.

### 5.1 `public.profiles`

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

Kolom `nik` dan `nama` hanya dicatat sebagai metadata skema. Nilai
aktualnya tidak dibaca.

### 5.2 `public.website_gallery_categories`

    Posisi Kolom          Tipe          Nullable   Default
  -------- -------------- ------------- ---------- ---------
         1 `id`           bigint        Tidak      ---
         2 `key`          text          Tidak      ---
         3 `name`         text          Tidak      ---
         4 `created_at`   timestamptz   Tidak      `now()`
         5 `updated_at`   timestamptz   Tidak      `now()`

### 5.3 `public.website_gallery_items`

    Posisi Kolom                  Tipe          Nullable   Default
  -------- ---------------------- ------------- ---------- ---------
         1 `id`                   bigint        Tidak      ---
         2 `gallery_date`         date          Tidak      ---
         3 `category_id`          bigint        Tidak      ---
         4 `period_text`          text          Ya         ---
         5 `card_title`           text          Tidak      ---
         6 `card_description`     text          Ya         ---
         7 `detail_title`         text          Tidak      ---
         8 `detail_description`   text          Ya         ---
         9 `image_key`            text          Ya         ---
        10 `thumbnail_key`        text          Ya         ---
        11 `image_alt`            text          Ya         ---
        12 `fallback_icon`        text          Ya         ---
        13 `is_published`         boolean       Tidak      `false`
        14 `created_at`           timestamptz   Tidak      `now()`
        15 `updated_at`           timestamptz   Tidak      `now()`

### 5.4 `public.website_organization_positions`

    Posisi Kolom             Tipe          Nullable   Default
  -------- ----------------- ------------- ---------- ---------
         1 `id`              bigint        Tidak      ---
         2 `key`             text          Tidak      ---
         3 `group`           text          Tidak      ---
         4 `position_type`   text          Tidak      ---
         5 `names`           ARRAY         Tidak      ---
         6 `card_title`      text          Tidak      ---
         7 `detail_title`    text          Tidak      ---
         8 `badge`           text          Ya         ---
         9 `quote`           text          Ya         ---
        10 `motto`           text          Ya         ---
        11 `image_key`       text          Ya         ---
        12 `image_alt`       text          Ya         ---
        13 `fallback_icon`   text          Ya         ---
        14 `division_key`    text          Ya         ---
        15 `is_published`    boolean       Tidak      `false`
        16 `created_at`      timestamptz   Tidak      `now()`
        17 `updated_at`      timestamptz   Tidak      `now()`

------------------------------------------------------------------------

## 6. Status RLS dan owner tabel website

  ----------------------------------------------------------------------------------------------
  Schema       Tabel                              Owner               RLS aktif        FORCE RLS
  ------------ ---------------------------------- ------------ ---------------- ----------------
  `public`     `website_gallery_categories`       `postgres`                 Ya            Tidak

  `public`     `website_gallery_items`            `postgres`                 Ya            Tidak

  `public`     `website_organization_positions`   `postgres`                 Ya            Tidak
  ----------------------------------------------------------------------------------------------

Ketiga tabel tetap berada dalam kondisi RLS aktif. Query ini tidak
memeriksa ulang policy; hasil pemeriksaan policy sebelumnya menunjukkan
belum ada policy untuk ketiga tabel tersebut.

------------------------------------------------------------------------

## 7. Implikasi untuk rancangan RPC website

### 7.1 Nama dan signature

-   Prefix `website_` belum digunakan oleh fungsi yang terdeteksi di
    `public` maupun `private`.
-   Nama RPC baru dapat dirancang dengan prefix tersebut tanpa konflik
    nama berdasarkan inventaris ini.
-   Tetap periksa signature final sebelum migration diterapkan agar
    tidak membuat overload yang tidak disengaja.

### 7.2 Pisahkan RPC baca publik dan operasi admin

Rancangan yang disarankan: - RPC baca publik hanya mengembalikan baris
`is_published = true`. - RPC pengelolaan konten mensyaratkan autentikasi
dan validasi role staf. - Operasi tulis tidak boleh mempercayai
`user_id`, `role`, atau status publikasi yang dikirim client tanpa
validasi server-side. - Jangan mengembalikan kolom profil yang tidak
diperlukan oleh website.

### 7.3 Validasi helper

Sebelum menggunakan `private.me_` atau `private.staff_` dari RPC baru: -
Pastikan setiap operasi memang memerlukan device binding. - Pastikan
pemanggil tidak dapat memanipulasi identitas/role melalui parameter. -
Pastikan role yang diizinkan sesuai kebutuhan fitur. - Batasi EXECUTE
pada role yang diperlukan. - Gunakan schema-qualified references dan
konfigurasi `search_path` yang aman.

### 7.4 Hak schema

Tidak perlu memberikan privilege CREATE kepada `anon`, `authenticated`,
atau `service_role`. Pembuatan fungsi sebaiknya dilakukan oleh proses
migration dengan role administrator yang sesuai.

------------------------------------------------------------------------

## 8. Batasan pemeriksaan

-   Seluruh 5 query berhasil dijalankan.
-   Query hanya membaca katalog PostgreSQL dan metadata kolom.
-   Tidak ada isi baris `profiles` atau data aplikasi yang dibaca.
-   Definisi helper diperiksa, tetapi hanya perilakunya yang diringkas
    dalam laporan.
-   Tidak ada INSERT, UPDATE, DELETE, DDL, perubahan grant, atau
    perubahan konfigurasi.
-   Tidak dilakukan pengujian pemanggilan RPC melalui REST API/JWT.
-   Tidak dilakukan pengujian Storage.

**Status akhir: inventaris read-only selesai. Database tidak mengalami
perubahan.**
