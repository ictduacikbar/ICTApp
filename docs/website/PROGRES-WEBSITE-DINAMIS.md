# Progres Website Dinamis — ICTApp

Dokumen ini mencatat progres dan riwayat pekerjaan berdasarkan konfirmasi dalam percakapan. Status infrastruktur belum diverifikasi langsung oleh asisten; perbarui dokumen ini setiap kali ada perubahan atau pengujian baru.

## Konteks

Fitur yang direncanakan adalah pengelolaan struktur organisasi dan galeri website melalui ICTApp, dengan metadata di Supabase dan media di Cloudflare R2. Lihat `HANDOFF-WEBSITE-DINAMIS.md` di folder yang sama dan `rancangan-website-dinamis.md` untuk konteks, batasan, dan rencana lengkap. Handoff harus dijadikan acuan saat ada perbedaan dengan rancangan lama.

## Fase 0 — Persiapan infrastruktur

### Selesai

- [x] Meninjau dokumentasi proyek dan dokumentasi Cloudflare untuk persiapan R2.
- [x] Membuat bucket R2 `ictclub-website-media` — dikonfirmasi pengguna.
- [x] Menghubungkan `media.ictclubsmkn2cikbar.web.id` dan menguji tampilan file di browser — dikonfirmasi pengguna.
- [x] Menyimpan konfigurasi CORS bucket — dikonfirmasi pengguna.
- [x] Menguji GET `test.txt` dengan Origin ICTApp dan GitHub Pages: keduanya HTTP 200 dan mengembalikan `Access-Control-Allow-Origin` yang sesuai. Metode HEAD dan perilaku origin lain belum diuji.
- [x] Menerima source Worker proxy ICTApp versi aktif dari pengguna dan meninjau alur utamanya; source tersebut belum disimpan sebagai source produksi di repo.
- [x] Menambahkan binding `MEDIA` ke Worker produksi yang mengarah ke bucket — dikonfirmasi pengguna.
- [x] Menguji ICTApp setelah perubahan binding — dikonfirmasi pengguna.
- [x] Membuat file `test-r2-worker.js` untuk Worker tes dan `test-r2-worker.sh` untuk menjalankan tes dari terminal.
- [x] Menguji operasi tulis, baca, dan hapus pada bucket dari Worker sementara `ictapp-r2-test` — pengguna melaporkan hasil berhasil.
- [x] Menghapus Worker sementara dan file tes — dikonfirmasi pengguna.
- [x] Mengatur billing alert sebesar US$0,01 — dikonfirmasi pengguna; cakupan dan cara perhitungan alert belum diverifikasi.
- [x] Menyepakati bahwa foto draft boleh disimpan di bucket publik. Status draft pada metadata tidak menjadikan file privat.

### Belum selesai / belum dikonfirmasi

- [ ] Pastikan tidak ada objek tes lain yang tertinggal di prefix `fase0-test/`, jika belum diperiksa.
- [ ] Verifikasi binding `MEDIA` pada Worker **produksi** ketika kode produksi menggunakannya. Tes Worker sementara tidak membuktikan binding produksi berfungsi.

## Fase 1 — Database dan RPC

**Status: implementasi database diterapkan; verifikasi menyeluruh belum selesai.** Migration tabel 001, trigger versi 003, dan RPC 002 telah diterapkan di produksi. Pemeriksaan katalog dan smoke test baca sebagai postgres tidak membuktikan seluruh akses JWT, concurrency, atau rollback.

### Selesai

- [x] Kontrak data awal dan keputusan pengguna didokumentasikan di `KONTRAK-DATA-WEBSITE-DINAMIS.md`.
- [x] Migration tabel 001 dijalankan di produksi; verifikasi read-only melaporkan tiga tabel, empat kategori awal, constraint, index, RLS, dan grant yang sesuai dalam cakupan pemeriksaan.
- [x] Draft RPC publik/admin dan rollback 002 disiapkan; inventaris prasyarat read-only diperiksa. Tidak ditemukan konflik fungsi `website_*` pada cakupan query.
- [x] Draft RPC diberi guard awal terhadap asumsi owner tabel dan status RLS. Ini belum membuktikan keamanan atau kompatibilitas runtime.
- [x] Backup produksi dibuat dan pemulihannya dites pengguna via DBeaver.
- [x] Revisi draft RPC: proyeksi kolom admin dibuat eksplisit sehingga kolom baru tidak otomatis terekspos.
- [x] Trigger versi 003 diterapkan di produksi (migration `website_dinamis_003_version_trigger`); trigger aktif pada ketiga tabel.
- [x] RPC 002 diterapkan di produksi (migration `website_dinamis_002_rpc`); enam fungsi `website_*` beserta dua helper `private.website_*` ditemukan dengan owner `postgres`.
- [x] Verifikasi grant: RPC publik dapat dieksekusi `anon` dan `authenticated`; RPC admin hanya `authenticated` (dan role istimewa); helper `private` tidak dieksekusi role API.
- [x] Smoke test baca RPC publik dijalankan langsung: ketiga fungsi mengembalikan `[]` sesuai kontrak karena belum ada data published.

### Catatan setelah deployment

- Pengujian yang sudah berjalan hanya pemasangan skema dan smoke test baca langsung sebagai `postgres`. Matriks ACL/JWT/perangkat, concurrency dua koneksi, dan jalur HTTP Data API belum pernah diuji; rencana uji menyimpan ekspektasi detailnya dan tetap harus dijalankan sebelum fitur dianggap tuntas pada tahap integrasi.
- Rollback tersedia di `sql/website_dinamis_002_rollback.sql` dan `sql/website_dinamis_003_version_trigger_rollback.sql`; urutan rollback adalah 002 dulu, lalu 003, sambil menghentikan jalur tulis.
- Data awal (posisi pengurus dan item galeri) belum diisi; pengisian menunggu verifikasi aset dan keputusan pengguna.

### Langkah selanjutnya

1. [x] Review revisi draft RPC: pagination, optimistic locking, proyeksi eksplisit — selesai.
2. [x] Review owner, privilege, helper, grant — diverifikasi langsung di produksi.
3. [x] Terapkan trigger versi 003 dan RPC 002 — selesai 18 Desember 2026.
4. [ ] Uji jalur HTTP dengan JWT nyata (anon, peserta, pengurus, pelatih, akun nonaktif, token/perangkat salah) dan concurrency; belum dilakukan.
5. [ ] Isi data awal posisi dan item galeri setelah aset diverifikasi.
6. [ ] Lanjut ke fase 2: perubahan Worker dan panel pengelolaan ICTApp.

RPC 002 sudah diterapkan di produksi; skrip rollback 002 belum terbukti diuji. Rollback tabel 001 menghapus metadata; jangan menjalankannya tanpa backup dan review.

## Tahapan berikutnya

- [x] Inventarisasi awal checkout ICTApp, halaman website modern yang tersedia, rancangan, dan backup fungsi SQL.
- [x] Pemeriksaan read-only awal schema, helper, RLS dan grant Supabase live selesai berdasarkan laporan pengguna `../reports/laporan-audit-readonly-supabase-ictapp.md`; cakupan terbatas sesuai laporan.
- [ ] Verifikasi repo/deployment website publik dan asetnya, konfigurasi Worker aktual, serta detail Supabase yang belum tercakup sebelum implementasi.
- [x] Susun draft kontrak data di `KONTRAK-DATA-WEBSITE-DINAMIS.md`; keputusan pengguna dan review masih diperlukan.
- [x] Migration tabel `sql/website_dinamis_001_tables.sql` sudah dijalankan di produksi; tabel, constraint, index, dan kategori awal ditemukan. Laporan verifikasi `laporan-verifikasi-migration-001-ictapp.md` tersedia.
- [x] Susun draft RPC publik/admin (`sql/website_dinamis_002_rpc.sql`), rollback, dan pemeriksaan prasyarat read-only (`sql/cek_persiapan_rpc_website.sql`). Belum dijalankan atau diuji.
- [ ] Review model owner SECURITY DEFINER dan helper live, tentukan batas/pagination, serta uji hak akses dan semua operasi sebelum deploy RPC; draft 002 belum siap produksi.
- [ ] Siapkan perubahan Worker berdasarkan source aktif, dengan tetap menjaga routing dan fungsi ICTApp yang ada.
- [ ] Implementasikan panel pengelolaan di ICTApp dan tampilan website publik.
- [ ] Uji akses, upload, perubahan dan penghapusan media, integrasi, serta rollback sebelum rollout bertahap.

## Hasil inventarisasi awal

- Menurut pengguna, `index-modern.html` dan `galeri-modern.html` di checkout ICTApp adalah rancangan final website, tetapi belum live; keduanya masih berisi konten statis. Repo website publik: https://github.com/ictduacikbar/ictduacikbar.github.io.
- Perbandingan dengan branch `main` repo website menunjukkan kedua HTML modern identik dengan checkout ICTApp pada saat pemeriksaan. Ini bukan verifikasi deployment live.
- Tujuh path foto pengurus tersedia di repo website; enam path foto galeri yang dirujuk tidak ditemukan di sana pada commit yang diperiksa. Ini bukan inventaris seluruh aset; periksa sumber foto lain sebelum migrasi.
- Saat inventarisasi awal belum ditemukan migrasi tabel atau RPC khusus website; sejak itu migration 001 dan draft RPC 002 telah dibuat. `sql/bu_supa.sql` merupakan backup fungsi, bukan schema lengkap atau bukti kondisi database live.
- Pemeriksaan read-only live yang dijalankan pengguna hanya mengembalikan `private.me_(p_device text)` dan `private.staff_(p_device text)`. Query tersebut tidak menemukan tabel/view `public.website_members` atau `public.website_gallery`, maupun fungsi `public.website_*`; definisi, grant, dan objek dengan nama lain belum diperiksa.
- Laporan audit read-only pengguna: tidak ada relasi berpola website/gallery/galeri atau fungsi `public.website_*` dalam cakupan pemeriksaan; `profiles` dan `devices` memiliki RLS aktif tanpa policy terdeteksi dan tanpa grant tabel langsung untuk anon/authenticated.
- Helper live `private.me_` dan `private.staff_` adalah SECURITY DEFINER; laporan merangkum validasi akun aktif/perangkat dan penolakan peserta. `profiles.role` dibatasi CHECK ke pelatih, pengurus, peserta. Definisi lengkap helper dan konfigurasi Data API belum ditinjau.
- Struktur organisasi mencakup posisi dengan nama gabungan; galeri menggunakan teks tanggal/keterangan yang tidak selalu berupa tanggal. Kontrak data harus mempertahankan keduanya.
- Rancangan lama menyebut enam RPC, tetapi rinciannya dua publik dan enam admin; jumlah dan signature final belum diputuskan.

## Keputusan pengguna untuk kontrak data

- Teks kartu dan popup tetap dapat berbeda seperti rancangan sekarang.
- Kategori galeri dinamis: pengurus dapat menambah, mengubah, dan menghapus kategori.
- Foto boleh kosong dan diganti placeholder.
- Urutan struktur ditetapkan template: ketua, wakil, bendahara, sekretaris, kemudian ketua divisi; urutan antar ketua divisi bebas. Pengurus tidak mengubah urutan template.
- Tombol ketua divisi tetap ada; jika belum tersedia, tampilkan penanganan bahwa ketua belum ada.
- Metadata dan deskripsi disimpan di Supabase; file foto tetap di R2.
- Penghapusan kategori yang masih digunakan item galeri ditolak sampai item dipindahkan.
- Galeri diurutkan berdasarkan tanggal kegiatan/foto yang wajib diisi, terbaru dahulu; teks periode bebas tetap terpisah.
- Kategori awal Kegiatan, Programming, DKV, Fotografi; filter publik menyembunyikan kategori tanpa item published dan mengurutkan kategori alfabetis setelah Semua.
- Satu foto utama per item galeri dan satu foto bersama per posisi; foto opsional. Pelatih dan pengurus dapat langsung mengelola publikasi.
- Jika API gagal, tampilkan pesan dan tombol coba lagi tanpa fallback data lama.
- Foto pengurus tersedia boleh dipakai sebagai data awal setelah diverifikasi; galeri memakai placeholder sampai foto diunggah.
- File R2 lama dipertahankan ketika konten dihapus atau foto diganti; cleanup terpisah setelah pengecekan referensi.

## Inventaris sebelum RPC 002

- Berdasarkan `laporan-inventaris-readonly-sebelum-rpc-website-ictapp.md`, kelima SELECT berhasil dan tidak menemukan konflik nama `website_*` dalam schema `public`/`private`. Tiga tabel dimiliki `postgres`, RLS aktif tanpa FORCE; role API yang diperiksa tidak punya CREATE pada `public`.
- Laporan mengonfirmasi signature dan merangkum perilaku helper live, tetapi tidak memuat body lengkap atau menguji JWT/REST. `proacl = NULL` bukan hasil pengujian akses efektif atau bukti helper terekspos melalui API.
- RPC 002 belum dijalankan. Model owner, batas respons, perilaku penyimpanan dan pengujian akses tetap perlu direview sebelum deploy.

## Draft migration tabel

- Tiga tabel baru: kategori galeri, posisi organisasi, dan item galeri; seed empat kategori. RLS diaktifkan dan grant langsung untuk PUBLIC/anon/authenticated dicabut. RPC dan policy belum dibuat.
- Draft mengasumsikan array nama, prefix object key `website/organization/` atau `website/gallery/`, dan daftar ikon terbatas. Urutan dan pembaruan `updated_at` harus ditangani implementasi berikutnya.
- Migration tabel telah dijalankan di produksi dan verifikasi read-only telah dilakukan. RLS aktif, tidak ada policy, dan role anon/authenticated tidak memiliki privilege tabel atau sequence langsung; service_role memiliki hak penuh. Rollback bersifat destruktif terhadap metadata dan tidak menghapus file R2. Jangan jalankan tanpa backup dan review.

## Catatan keamanan dan operasional

- Bucket yang terhubung ke domain publik memungkinkan objek diakses oleh siapa pun yang mengetahui URL, termasuk foto draft.
- Upload dan penghapusan media nantinya memerlukan validasi identitas, akun aktif, role, dan perangkat di server; CORS bukan autentikasi.
- Jangan menyimpan token, secret, atau service-role key di dokumen, repo, atau source frontend.
- Test Worker sementara hanya menguji binding Worker tersebut, bukan binding pada Worker produksi.
- Hindari perubahan Worker produksi hanya untuk tes; siapkan review dan rollback sebelum deploy integrasi.

## Review lanjutan fase 1 — 5 Desember 2026

- Pemeriksaan langsung read-only menemukan tiga tabel website, RLS aktif tanpa FORCE, owner `postgres`, tanpa policy atau trigger pengguna; role anon/authenticated tidak memiliki privilege SELECT/INSERT/UPDATE/DELETE langsung menurut pemeriksaan privilege tersebut. Empat kategori ada; posisi dan galeri masih kosong.
- Tidak ditemukan fungsi `website_*` dalam schema public/private; branch development Supabase tidak tersedia. Lingkungan lokal belum memiliki PostgreSQL, Docker, atau Supabase CLI, sehingga pengujian terisolasi belum dijalankan.
- Definisi live `private.me_(text)` memeriksa profil berdasarkan `auth.uid()`, status aktif dan pasangan perangkat, dengan SECURITY DEFINER dan `search_path = public`. Owner, ACL efektif, privilege CREATE schema dan perilaku melalui HTTP tetap memerlukan review.
- Draft 002 dan rollback direvisi agar delete memerlukan versi `updated_at` dan menolak versi stale; signature berubah, implementasi dan race belum diuji. Semua penulis tetap harus memperbarui versi. Save masih full replacement; tipe JSON, whitespace dan respons admin memerlukan review tambahan.
- Pagination publik membutuhkan kontrak klien untuk seluruh halaman; offset tidak menjamin snapshot konsisten. Tentukan juga semantik pencabutan akses selama transaksi dan perilaku klien terhadap konflik `40001`.
- Security Advisor melaporkan fungsi dengan search_path mutable dan fungsi SECURITY DEFINER yang dapat dipanggil role API. Temuan ini tidak otomatis berarti celah; audit fungsi dan akses yang dimaksud secara terpisah. Lihat https://supabase.com/docs/guides/database/database-linter?lint=0011_function_search_path_mutable dan https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable.
- **Fase 1 belum selesai:** siapkan Supabase uji terisolasi dan fixture sintetis; uji matriks ACL/JWT/device, operasi dan concurrency, rollback dan restore, lalu minta persetujuan deployment setelah backup terverifikasi. Tidak ada perubahan database produksi pada review ini.

- [x] Isi data awal: 7 posisi pengurus (nama, jabatan, quote, motto, image key `pengurus/*.jpg`) dan 6 item galeri beserta period text, dari checkout repo website; tanggal galeri berupa estimasi karena HTML hanya menyimpan teks periode, dapat dikoreksi lewat panel admin.
- [x] Migration 004 memperbarui constraint `image_key`/`thumbnail_key` agar menerima prefix R2 aktual `pengurus/` dan `galeri/`.
- Pengguna melaporkan pengujian integrasi lulus. Cakupan rinci matriks RPC/JWT/concurrency dan kesesuaian setiap foto R2 belum didokumentasikan secara terverifikasi.

## Fase 2 — Worker, panel admin, dan website dinamis

**Status: draft kode selesai di repo; belum di-deploy.** Tiga komponen dikerjakan paralel dan sudah direview silang sebagian.

### Worker (`scripts/worker-patched.js`)

- Source Worker produksi `broad-haze-5cda` diambil langsung via Cloudflare API; routing, allowlist RPC, auth, dan rate limit existing dipertahankan.
- Patch menambahkan 6 RPC website ke allowlist; 3 RPC publik dapat dipanggil tanpa login seperti `public_divisions`.
- Endpoint baru `POST /api/website/upload` dan `DELETE /api/website/media` dengan verifikasi admin di server (JWT valid + pemanggilan `website_admin_list` dengan device asli klien), validasi Content-Type dan magic bytes, object key acak pada prefix `pengurus/` atau `galeri/`, batas 2 MB, rate limit upload 20/jam per IP.
- Device dibaca dari header `x-device` (dipakai panel ICTApp) atau query `?device=` sebagai cadangan.
- Butuh binding R2 `MEDIA` di Worker produksi dan variabel opsional `MEDIA_BASE_URL`.

### Panel ICTApp (`index.html`)

- Menu baru `web` "Konten Website" untuk pelatih dan pengurus; section `#view-web` dengan tab Struktur Organisasi dan Galeri (item + kategori).
- CRUD lengkap via `website_admin_list/save/delete` dengan `p_expected_updated_at` untuk optimistic locking dan full-replacement `p_data` sesuai kontrak.
- Upload foto ke `POST /api/website/upload?prefix=pengurus|galeri` dengan header Authorization dan `x-device`.
- Kompatibilitas perlu diverifikasi: respons upload dibaca dari field `key`/`object_key`/`objectKey` — Worker mengembalikan `key`; `group` harus dipilih konsisten dengan `position_type` karena constraint tabel.

### Website modern (`index-modern.html`, `galeri-modern.html`)

- Grid posisi dan grid galeri kini dirender dinamis dari RPC publik dengan loading, empty, dan error state berisi tombol coba lagi.
- Filter, pencarian, lightbox, dan navigasi yang sudah ada dipertahankan; interaksi dimigrasikan ke event delegation/DOM live agar bekerja untuk elemen hasil render.
- Filter kategori galeri dan hero summary dibangun ulang dari `website_public_categories`; kategori tanpa item published tidak ditampilkan.
- Render DOM memakai `createElement`/`textContent`; URL media divalidasi domain `media.ictclubsmkn2cikbar.web.id`.
- Catatan lama tentang folder `assets/gallery/` dihapus dari halaman galeri.

### Belum selesai / menunggu pengguna

- [ ] Deploy Worker patch ke produksi; verifikasi binding `MEDIA` dan variabel `MEDIA_BASE_URL` di dashboard sebelum deploy.
- [x] Commit dan push ICTApp (`index.html`, dokumen, `worker-patched.js`) dilakukan. Path terbaru `scripts/worker-patched.js`. Penerapan kedua file modern ke repo website `ictduacikbar.github.io` merupakan langkah terpisah.
- [ ] Uji end-to-end setelah deploy: halaman website menampilkan data dari API, panel admin dapat list/save/delete, upload foto menghasilkan object key baru di R2 dan URL media dapat diakses publik.
- [ ] Konfirmasi aset logo `assets/logos/ICT.png` dan `SMK.png` yang dirujuk kedua halaman modern tetapi tidak ada di folder `assets/logos/` repo website.
- [ ] Pengujian upload media dan hapus media pada jalur nyata, termasuk file ditolak (tipe salah, >2MB) dan rate limit; pengujian concurrency dua klien pada RPC admin belum pernah dilakukan.

## Cleanup media — status terbaru

- Endpoint hapus Worker dinonaktifkan sementara pada versi `5f9eeeb4-8e41-429b-84d1-bb14cf658ffd`; upload dan metadata tidak dihapus. Versi Worker lama dapat mengaktifkan kembali hapus yang tidak aman.
- Cleanup manual, masa tunggu minimal 24 jam, dan pembatasan pada objek yang terbukti dikelola ICTApp disepakati. Registry, audit, proteksi race dan panel kandidat belum siap produksi. Lihat `../cleanup/RENCANA-CLEANUP-MEDIA.md` dan `../cleanup/RENCANA-UJI-CLEANUP-MEDIA.md`.
- Enam tanggal galeri diisi berdasarkan estimasi, bukan bukti tanggal kegiatan; jangan anggap sebagai tanggal terverifikasi. Tidak ada objek R2 yang dihapus untuk cleanup.

## Konfirmasi pengguna lanjutan

- Pengguna memilih memakai produksi karena tidak memiliki lingkungan dev, meminta skrip rollback untuk setiap perubahan, dan menyetujui full replacement, pagination, proteksi versi melalui draft trigger 003, serta operasi yang sudah lolos otorisasi dapat selesai saat akses dicabut.
- Pengguna menyatakan backup yang pernah diuji pemulihannya belum tersedia dan menyetujui pemeriksaan produksi read-only serta smoke test baca menggunakan MCP Supabase. Pilihan memakai produksi tidak membuktikan pengujian terisolasi atau pemulihan backup; rollback skema tidak memulihkan data yang berubah.
- Pemeriksaan read-only MCP menemukan tiga tabel website dan tidak menemukan fungsi `website_*` di schema public/private; tidak ada branch Supabase yang terdaftar. Riwayat migration Supabase tidak mencatat 001, walaupun tabel ada; asal penerapan tidak disimpulkan. Tidak ada migrasi baru yang diterapkan pada pemeriksaan ini.

## Riwayat

- **Sampai 5 Desember 2026:** Persiapan R2, domain media, CORS, dan binding produksi dikonfirmasi pengguna. ICTApp dites setelah penambahan binding. Pengujian Worker sementara berhasil menulis, membaca, dan menghapus file tes di R2. Pembersihan resource tes, pemantauan biaya, dan verifikasi binding produksi masih belum dikonfirmasi.
- **5 Desember 2026:** Pengujian GET CORS terhadap `test.txt` berhasil untuk origin ICTApp dan GitHub Pages; keduanya mengembalikan HTTP 200 dan header origin yang sesuai.
- **5 Desember 2026:** Pengguna mengonfirmasi Worker dan file tes telah dihapus serta billing alert diatur sebesar US$0,01. Cakupan alert dan pemeriksaan objek tes lain belum diverifikasi.
