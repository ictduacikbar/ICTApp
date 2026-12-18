# Laporan Verifikasi Read-only Migration 001 --- ICTApp

**Project:** ICTApp Project\
**Project Ref:** `pmcvcymtexbenufozqys`\
**Tanggal:** 5 Desember 2026\
**Metode:** Eksekusi langsung melalui koneksi Supabase\
**Cakupan:** 7 query verifikasi

## 1. Ringkasan eksekutif

**Status: ketiga tabel ditemukan dan struktur yang diperiksa tersedia.**

Seluruh 7 query berhasil dijalankan. Temuan utama: - Ketiga tabel target
ditemukan di schema `public`. - RLS aktif pada seluruh tabel; FORCE RLS
tidak aktif. - Owner seluruh tabel adalah `postgres`. - Empat kategori
awal ditemukan: DKV, Fotografi, Kegiatan, Programming. - Constraint dan
delapan index terdeteksi. - Tidak ditemukan policy RLS pada ketiga
tabel. - `anon` dan `authenticated` memiliki USAGE schema `public`,
tetapi tidak memiliki privilege tabel atau sequence yang diperiksa. -
`service_role` memiliki privilege penuh pada tabel dan sequence.

**Kesimpulan:** migration telah membentuk tabel, constraint, index, dan
kategori awal yang diperiksa. Namun tabel belum dapat diakses langsung
oleh role `anon` atau `authenticated`. Jalur baca publik dan pengelolaan
konten perlu dirancang melalui policy/grant yang eksplisit sebelum
frontend dihubungkan.

## 2. Keberadaan tabel, RLS, dan owner

  Schema   Tabel                              RLS aktif   FORCE RLS Owner
  -------- -------------------------------- ----------- ----------- ----------
  public   website_gallery_categories                Ya       Tidak postgres
  public   website_gallery_items                     Ya       Tidak postgres
  public   website_organization_positions            Ya       Tidak postgres

Ketiga tabel target ditemukan.

## 3. Kategori awal

    ID Key             Nama
  ---- --------------- -------------
     3 `dkv`           DKV
     4 `fotografi`     Fotografi
     1 `kegiatan`      Kegiatan
     2 `programming`   Programming

Empat baris kategori awal berhasil dikembalikan. Ini merupakan data seed
kategori, bukan data pribadi.

## 4. Constraint dan relasi

### `website_gallery_categories`

-   Primary key pada `id`.
-   `key` unik, pola slug huruf kecil/angka dengan tanda hubung,
    maksimum 80 karakter.
-   `name` wajib 1--100 karakter setelah trim.

### `website_gallery_items`

-   Primary key pada `id`.
-   Foreign key `category_id` → `website_gallery_categories(id)`, dengan
    `ON UPDATE RESTRICT` dan `ON DELETE RESTRICT`.
-   `thumbnail_key` hanya boleh terisi jika `image_key` terisi.
-   `image_key` dan `thumbnail_key` maksimum 512 karakter dan dibatasi
    pola path `website/organization/...` atau `website/gallery/...`.
-   `card_title` wajib 1--200 karakter; `card_description` opsional
    maksimum 2.000.
-   `detail_title` wajib 1--200 karakter; `detail_description` opsional
    maksimum 5.000.
-   `image_alt` opsional maksimum 300; `period_text` opsional maksimum
    200.
-   `fallback_icon` dibatasi ke `user`, `users`, `image`, `camera`.
-   `gallery_date` harus finite.

### `website_organization_positions`

-   Primary key pada `id`; `key` dan `division_key` unik.
-   `key` dan `division_key` menggunakan pola slug dan maksimum 80
    karakter.
-   `group` dibatasi ke `inti` atau `divisi`.
-   `position_type` dibatasi ke `ketua`, `wakil`, `bendahara`,
    `sekretaris`, `ketua_divisi`.
-   Constraint memastikan `group = 'divisi'` tepat ketika
    `position_type = 'ketua_divisi'`.
-   `division_key` hanya boleh diisi untuk `ketua_divisi`.
-   `names` wajib berisi 1--10 elemen, satu dimensi, indeks awal 1,
    tanpa NULL, total panjang gabungan 1--1.000 karakter.
-   `card_title` dan `detail_title` wajib 1--200 karakter.
-   `badge` opsional maksimum 100; `motto` dan `quote` opsional maksimum
    2.000.
-   `image_alt` opsional maksimum 300.
-   `image_key` maksimum 512 karakter dan dibatasi pola path
    `website/organization/...` atau `website/gallery/...`.
-   `fallback_icon` dibatasi ke `user`, `users`, `image`, `camera`.

## 5. Index

Delapan index ditemukan:

  -------------------------------------------------------------------------------------------------------------------------------------
  Tabel                            Index                                             Definisi ringkas
  -------------------------------- ------------------------------------------------- --------------------------------------------------
  website_gallery_categories       website_gallery_categories_pkey                   Unique btree (`id`)

  website_gallery_categories       website_gallery_categories_key_key                Unique btree (`key`)

  website_gallery_items            website_gallery_items_pkey                        Unique btree (`id`)

  website_gallery_items            website_gallery_items_category_id_idx             Btree (`category_id`)

  website_gallery_items            website_gallery_items_public_order_idx            Btree
                                                                                     (`gallery_date DESC, created_at DESC, id DESC`),
                                                                                     partial `WHERE is_published`

  website_organization_positions   website_organization_positions_pkey               Unique btree (`id`)

  website_organization_positions   website_organization_positions_key_key            Unique btree (`key`)

  website_organization_positions   website_organization_positions_division_key_key   Unique btree (`division_key`)
  -------------------------------------------------------------------------------------------------------------------------------------

Index public order disiapkan untuk pengurutan item yang dipublikasikan.
Efektivitasnya perlu diuji dengan query aplikasi dan `EXPLAIN` setelah
tersedia data yang representatif.

## 6. Policy RLS

**Hasil: 0 policy ditemukan** untuk ketiga tabel.

RLS tetap aktif. Tanpa policy yang cocok, role aplikasi tidak memperoleh
akses baris melalui RLS. Hasil ini sejalan dengan tidak adanya privilege
tabel langsung untuk `anon` dan `authenticated`.

Jangan menganggap tabel siap dibaca frontend hanya karena tabel dan seed
kategori sudah ada.

## 7. Hak akses tabel efektif

  -------------------------------------------------------------------------------------------------------
  Tabel                            Role                Schema     SELECT     INSERT     UPDATE     DELETE
                                                        USAGE                                  
  -------------------------------- --------------- ---------- ---------- ---------- ---------- ----------
  website_gallery_categories       anon                    Ya      Tidak      Tidak      Tidak      Tidak

  website_gallery_categories       authenticated           Ya      Tidak      Tidak      Tidak      Tidak

  website_gallery_categories       service_role            Ya         Ya         Ya         Ya         Ya

  website_gallery_items            anon                    Ya      Tidak      Tidak      Tidak      Tidak

  website_gallery_items            authenticated           Ya      Tidak      Tidak      Tidak      Tidak

  website_gallery_items            service_role            Ya         Ya         Ya         Ya         Ya

  website_organization_positions   anon                    Ya      Tidak      Tidak      Tidak      Tidak

  website_organization_positions   authenticated           Ya      Tidak      Tidak      Tidak      Tidak

  website_organization_positions   service_role            Ya         Ya         Ya         Ya         Ya
  -------------------------------------------------------------------------------------------------------

Privilege tabel tidak menggantikan pemeriksaan RLS. `service_role`
merupakan role backend istimewa; secret/service-role key tidak boleh
ditempatkan di browser.

## 8. Hak akses sequence identity

  -------------------------------------------------------------------------------------------------------
  Sequence                                Role                      USAGE          SELECT          UPDATE
  --------------------------------------- --------------- --------------- --------------- ---------------
  website_gallery_categories_id_seq       anon                      Tidak           Tidak           Tidak

  website_gallery_categories_id_seq       authenticated             Tidak           Tidak           Tidak

  website_gallery_categories_id_seq       service_role                 Ya              Ya              Ya

  website_gallery_items_id_seq            anon                      Tidak           Tidak           Tidak

  website_gallery_items_id_seq            authenticated             Tidak           Tidak           Tidak

  website_gallery_items_id_seq            service_role                 Ya              Ya              Ya

  website_organization_positions_id_seq   anon                      Tidak           Tidak           Tidak

  website_organization_positions_id_seq   authenticated             Tidak           Tidak           Tidak

  website_organization_positions_id_seq   service_role                 Ya              Ya              Ya
  -------------------------------------------------------------------------------------------------------

Dengan konfigurasi saat ini, `anon` dan `authenticated` tidak dapat
menggunakan sequence tersebut secara langsung.

## 9. Penilaian kesiapan

  -----------------------------------------------------------------------
  Area                    Hasil                   Penilaian
  ----------------------- ----------------------- -----------------------
  Tiga tabel target       Ditemukan               Sesuai

  RLS                     Aktif semua tabel       Default tertutup

  Owner                   postgres                Sesuai

  Seed kategori           4 baris                 Terdeteksi

  Constraint              Terpasang               Tervalidasi secara
                                                  katalog

  Index                   8 ditemukan             Tersedia

  Policy                  Tidak ada               Perlu dirancang

  Hak tabel               Tidak ada               Belum dapat akses
  anon/authenticated                              langsung

  Hak sequence            Tidak ada               Tidak dapat insert
  anon/authenticated                              langsung

  Hak service_role        Tabel dan sequence      Jalur backend tersedia
                          penuh                   
  -----------------------------------------------------------------------

Pemeriksaan ini memvalidasi keadaan katalog yang terlihat, bukan
membuktikan bahwa seluruh isi migration file identik dengan database.
Endpoint Data API dan Storage juga belum diuji.

## 10. Rekomendasi tindak lanjut

1.  Tentukan pola akses konten publik. Jika website publik perlu membaca
    konten, buat policy SELECT yang hanya mengizinkan baris
    terpublikasi.
2.  Pisahkan akses baca publik dan operasi pengelolaan konten.
3.  Validasi role staf di sisi server/database; jangan mempercayai role
    dari browser.
4.  Audit Storage secara terpisah: bucket, path, MIME type, ukuran file,
    dan policy upload/download.
5.  Uji akses positif dan negatif untuk anon, authenticated, dan
    backend.
6.  Verifikasi schema exposure dan Data API grants sebelum integrasi
    frontend.

## 11. Batasan dan dampak pemeriksaan

-   Seluruh tujuh query berhasil dijalankan.
-   Query memeriksa metadata katalog/privilege dan membaca empat baris
    kategori awal sesuai permintaan.
-   Tidak ada INSERT, UPDATE, DELETE, DDL, atau perubahan konfigurasi.
-   Tidak ada data profil atau data pribadi yang dibaca.
-   Tidak ada pengujian HTTP REST API, Storage, upload, atau download.

**Status akhir: verifikasi read-only selesai; tidak ada perubahan
database.**
