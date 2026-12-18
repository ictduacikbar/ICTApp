# Progres Website Dinamis — ICTApp

Dokumen ini mencatat progres dan riwayat pekerjaan berdasarkan konfirmasi dalam percakapan. Status infrastruktur belum diverifikasi langsung oleh asisten; perbarui dokumen ini setiap kali ada perubahan atau pengujian baru.

## Konteks

Fitur yang direncanakan adalah pengelolaan struktur organisasi dan galeri website melalui ICTApp, dengan metadata di Supabase dan media di Cloudflare R2. Lihat `HANDOFF-WEBSITE-DINAMIS.md` dan `rancangan-website-dinamis.md` untuk konteks, batasan, dan rencana lengkap. Handoff harus dijadikan acuan saat ada perbedaan dengan rancangan lama.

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

**Status: berlangsung; migration tabel terpasang di produksi, RPC belum diterapkan.** Hasil produksi di bawah bersumber dari laporan verifikasi pengguna; tidak ada staging yang dikonfirmasi.

### Selesai

- [x] Kontrak data awal dan keputusan pengguna didokumentasikan di `KONTRAK-DATA-WEBSITE-DINAMIS.md`.
- [x] Migration tabel 001 dijalankan di produksi; verifikasi read-only melaporkan tiga tabel, empat kategori awal, constraint, index, RLS, dan grant yang sesuai dalam cakupan pemeriksaan.
- [x] Draft RPC publik/admin dan rollback 002 disiapkan; inventaris prasyarat read-only diperiksa. Tidak ditemukan konflik fungsi `website_*` pada cakupan query.
- [x] Draft RPC diberi guard awal terhadap asumsi owner tabel dan status RLS. Ini belum membuktikan keamanan atau kompatibilitas runtime.

### Langkah selanjutnya

1. [ ] Review revisi draft RPC: pagination ditambahkan, update dan delete memerlukan expected_updated_at, tetapi save tetap full replacement dengan semua field wajib. Pastikan kontrak tersebut disetujui, validasi input memadai, dan penanganan konflik berlaku sesuai kebutuhan. Revisi delete belum diuji.
2. [ ] Review owner dan privilege efektif fungsi, helper `private.me_`, jalur JWT, `search_path`, grant dan exposure Data API. Siapkan rollback khusus RPC dan verifikasi hasilnya.
3. [ ] Uji kompilasi serta seluruh operasi RPC di lingkungan PostgreSQL/Supabase terisolasi yang menyerupai produksi; uji anon, peserta, pengurus, pelatih, akun nonaktif, token dan perangkat salah, draft/published, constraint, batas data dan akses langsung.
4. [ ] Pastikan backup produksi yang dapat dipulihkan tersedia dan rencanakan deployment serta rollback. Tanpa staging terkonfirmasi, jangan anggap draft siap diterapkan di produksi.
5. [ ] Setelah review dan persetujuan, terapkan RPC, verifikasi grant dan fungsi di produksi, lalu isi data awal setelah aset diverifikasi.

Migration RPC `sql/website_dinamis_002_rpc.sql` dan rollback-nya **belum dijalankan maupun diuji**. Rollback tabel 001 menghapus metadata; jangan menjalankannya tanpa backup dan review.

## Tahapan berikutnya

- [x] Inventarisasi awal checkout ICTApp, halaman website modern yang tersedia, rancangan, dan backup fungsi SQL.
- [x] Pemeriksaan read-only awal schema, helper, RLS dan grant Supabase live selesai berdasarkan laporan pengguna `laporan-audit-readonly-supabase-ictapp.md`; cakupan terbatas sesuai laporan.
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

## Konfirmasi pengguna lanjutan

- Pengguna memilih memakai produksi karena tidak memiliki lingkungan dev, meminta skrip rollback untuk setiap perubahan, dan menyetujui full replacement, pagination, proteksi versi melalui draft trigger 003, serta operasi yang sudah lolos otorisasi dapat selesai saat akses dicabut.
- Pengguna menyatakan backup yang pernah diuji pemulihannya belum tersedia dan menyetujui pemeriksaan produksi read-only serta smoke test baca menggunakan MCP Supabase. Pilihan memakai produksi tidak membuktikan pengujian terisolasi atau pemulihan backup; rollback skema tidak memulihkan data yang berubah.
- Pemeriksaan read-only MCP menemukan tiga tabel website dan tidak menemukan fungsi `website_*` di schema public/private; tidak ada branch Supabase yang terdaftar. Riwayat migration Supabase tidak mencatat 001, walaupun tabel ada; asal penerapan tidak disimpulkan. Tidak ada migrasi baru yang diterapkan pada pemeriksaan ini.

## Riwayat

- **Sampai 5 Desember 2026:** Persiapan R2, domain media, CORS, dan binding produksi dikonfirmasi pengguna. ICTApp dites setelah penambahan binding. Pengujian Worker sementara berhasil menulis, membaca, dan menghapus file tes di R2. Pembersihan resource tes, pemantauan biaya, dan verifikasi binding produksi masih belum dikonfirmasi.
- **5 Desember 2026:** Pengujian GET CORS terhadap `test.txt` berhasil untuk origin ICTApp dan GitHub Pages; keduanya mengembalikan HTTP 200 dan header origin yang sesuai.
- **5 Desember 2026:** Pengguna mengonfirmasi Worker dan file tes telah dihapus serta billing alert diatur sebesar US$0,01. Cakupan alert dan pemeriksaan objek tes lain belum diverifikasi.
