# Handoff: Integrasi Konten Website Dinamis ICT Club

Dokumen ini adalah instruksi untuk melanjutkan pekerjaan dalam sesi baru. Pengguna ingin melanjutkan **besok**, bukan menjalankan implementasi saat dokumen ini dibuat. Bacalah dokumen ini saat pengguna memberikan tautan repo ICTApp dan meminta melanjutkan integrasi website dinamis.

## Tujuan

Pengurus dan pelatih mengelola foto dan konten struktur organisasi serta galeri melalui ICTApp. Website publik menampilkan konten terbaru tanpa mengubah HTML atau melakukan deployment setiap kali ada perubahan.

- **Aplikasi admin:** repo ICTApp, frontend aktif `index.html`.
- **Website publik:** repo `ictduacikbar.github.io`, khususnya `index-modern.html` dan `galeri-modern.html` (bukan versi non-modern atau `index-unslop.html`).
- **Metadata:** Supabase PostgreSQL, tabel dan RPC baru yang terpisah dari modul aplikasi yang sudah ada.
- **File gambar:** Cloudflare R2.
- **API dan akses R2:** Cloudflare Worker yang sudah digunakan ICTApp.

## Keputusan pengguna

1. Foto dibaca publik melalui R2 dengan custom domain yang direncanakan `media.ictclubsmkn2cikbar.web.id`. Upload dan perubahan harus tetap melalui jalur admin yang terotorisasi.
2. **Pengurus dan pelatih** boleh mengelola konten; peserta dan pengunjung tidak boleh.
3. Aset lama dimigrasikan ke R2 bila tersedia, tetapi salinan di repo website dipertahankan untuk rollback.
4. Pengguna menyetujui kompresi di **browser ICTApp** sebelum upload: target sisi terpanjang foto penuh maksimal 1600 px, thumbnail 600 px. WebP diusulkan, bukan syarat mutlak; deteksi dukungan browser dan sediakan fallback format yang benar bila diperlukan. Jangan menamai file `.webp` jika isinya bukan WebP. Pilihan library dan kualitas final perlu diuji, tanpa mengasumsikan layanan berbayar diperlukan.
5. Popup detail dan perilaku yang sudah ada di kedua file modern harus dipertahankan. Profil menampilkan foto, nama, jabatan, kutipan, moto, dan navigasi; galeri menampilkan foto besar, judul, keterangan, kategori, serta navigasi/counter sesuai implementasi yang ada. Thumbnail dapat digunakan di grid dan gambar penuh di popup.
6. Worker saat ini dikelola manual di Cloudflare Dashboard, **tidak tersedia di repo** menurut pengguna; komunikasi ke Supabase menggunakan HTTP/fetch. Source Worker aktual dan konfigurasi deployment harus diperiksa sebelum menyusun patch yang cocok. Minta pengguna membagikan source yang sudah disamarkan dari secret; jangan meminta token atau kredensial.
7. Migration Supabase dijalankan melalui kombinasi CLI dan SQL Editor. Siapkan migration yang dapat ditinjau dan disimpan di version control; tanyakan metode penerapan saat siap deploy.
8. Custom domain media **belum dibuat** pada saat handoff. Status bucket, binding, DNS, dan infrastruktur lainnya belum diverifikasi; tanyakan dan cek sebelum menganggapnya siap.

## Sumber konteks

Di repo ICTApp baca terlebih dahulu:

- `ICTApp_Infrastructure_Architecture_Documentation.md` — snapshot audit Supabase dan keterbatasannya.
- `SUPABASE-FUNCTIONS.md` — inventaris RPC dan pola pemanggilan frontend.
- `DOKUMENTASI-SCAN.md` — pemetaan aplikasi dan role.
- `sql/bu_supa.sql` — snapshot definisi fungsi, bukan jaminan sama dengan database live.
- `index.html` — implementasi aktual ICTApp.

Baca juga kedua file modern di repo website dan aset yang dirujuk sebelum menetapkan migrasi. Jika repo website belum tersedia ketika pengguna hanya memberikan repo ICTApp, minta URL repo website atau lokasi checkout-nya; jangan mengarang lokasinya. Dokumen-dokumen adalah snapshot: periksa kondisi terbaru, status git, perubahan pengguna, versi aplikasi dan source sebelum bekerja.

Ada rancangan rinci sebelumnya di lingkungan lama pada `/root/.withkai/plan/rancangan-website-dinamis.md`, **tetapi file itu bisa tidak tersedia di sesi atau mesin baru dan bukan sumber kebenaran**. Handoff ini memuat konteks yang diperlukan. Rancangan lama berisi contoh kode dan asumsi yang belum diaudit; jangan menyalinnya secara langsung, terutama autentikasi upload/delete dan contoh SQL.

## Arsitektur dan batasan keamanan

- ICTApp menggunakan Supabase Auth, RPC, dan pengikatan perangkat `p_device`. Dokumentasi menyebut helper `private.me_` dan `private.staff_`; periksa definisi dan tipe return aktual sebelum memakainya. Jangan menganggap semua RPC memiliki signature atau validasi yang sama.
- Verifikasi identitas dan hak akses **di server pada setiap operasi admin**, termasuk upload dan penghapusan R2: token Supabase yang valid saja tidak cukup. Pastikan akun aktif, role pengurus/pelatih, dan binding perangkat sesuai mekanisme yang telah diaudit. Role dari browser atau menyembunyikan tombol UI bukan otorisasi.
- Jangan mengekspos service-role key, token, atau kredensial R2 di frontend, log, repo, atau dokumen. Pertahankan pola RPC dan direct fetch yang sesuai implementasi Worker setelah diperiksa.
- Aktifkan RLS pada tabel baru dan tentukan grant/policy secara eksplisit sesuai rancangan akses yang dipilih. RPC publik hanya mengembalikan data published; RPC admin memvalidasi identitas dan izin. Audit `SECURITY DEFINER`, owner, `search_path`, serta revoke/grant EXECUTE secara eksplisit. Jangan menonaktifkan RLS atau mengubah tabel inti demi kemudahan.
- Bucket yang dapat dibaca publik berarti **semua objek yang diunggah di sana berpotensi dapat diakses publik**, termasuk draft dan file sementara. Status `is_published` pada metadata hanya menyembunyikan data dari API, bukan melindungi file. Jika draft harus rahasia, gunakan bucket/private staging dan publikasikan objek setelah persetujuan; minta keputusan pengguna. Jangan menjanjikan kerahasiaan draft pada bucket publik.
- Worker harus membatasi ukuran request dan jumlah upload, memeriksa jenis serta isi file dengan aman, membatasi dimensi, dan menghasilkan object key acak di prefix yang diizinkan. Batasi sumber dan kepemilikan path yang boleh disimpan atau dihapus; jangan menyediakan endpoint hapus path R2 arbitrer. Tetapkan `Content-Type` sesuai isi file. Kompresi browser tidak menggantikan validasi server.
- R2 dan Postgres bukan transaksi bersama: rancang staging/cleanup dan retry untuk upload yang gagal, penggantian foto, penghapusan, serta objek yang mungkin masih dirujuk konten lain. Jangan menghapus file lama sebelum perubahan metadata berhasil dan tidak ada referensi lain.
- CORS bukan autentikasi dan bukan penghalang request dari klien non-browser. Terapkan origin yang sesuai untuk admin dan pembacaan publik, namun keamanan tetap bergantung pada otorisasi server.
- Render data dinamis sebagai teks dan atribut DOM yang aman; jangan menyisipkan data pengguna mentah ke `innerHTML` atau handler inline. Validasi URL media dan pertahankan aksesibilitas serta perilaku filter, pencarian, dan lightbox.
- Cache publik bisa menunda perubahan atau mempertahankan objek yang sudah dihapus. Tentukan TTL dan mekanisme invalidasi; gunakan key unik saat mengganti gambar. Jangan menjanjikan pembaruan seketika bila ada cache.

## Urutan kerja yang disarankan

1. **Inventarisasi:** periksa kedua repo, source dan konfigurasi Worker yang disediakan pengguna, definisi RPC live bila akses tersedia, domain aktual, role, serta status R2. Periksa apakah foto yang dirujuk HTML benar-benar ada; beberapa kartu mungkin berupa placeholder.
2. **Rancang kontrak data:** pertahankan field dan perilaku yang digunakan kedua halaman modern, termasuk nama gabungan, kelompok/urutan, label atau periode teks galeri, status publikasi, dan path gambar penuh/thumbnail. Tentukan empty/error state dan fallback tanpa menampilkan kembali konten lama yang sengaja disembunyikan.
3. **Siapkan migration baru:** tabel metadata dan RPC publik/admin terpisah; uji izin serta kompatibilitas dengan mekanisme aplikasi. Jangan ubah backup atau modul yang sudah berjalan tanpa kebutuhan dan persetujuan.
4. **Siapkan Worker:** modifikasi berdasarkan source nyata, pertahankan routing existing, tambahkan binding R2 serta endpoint yang diperlukan. Pengguna melakukan konfigurasi/deploy dashboard bila akses tidak tersedia.
5. **Panel ICTApp:** tambahkan fitur bagi pengurus dan pelatih sesuai pola UI dan wrapper RPC aktual, termasuk kompresi, validasi, preview, CRUD, publikasi, serta penanganan kegagalan.
6. **Website modern:** integrasikan data dinamis secara aman, pertahankan filter, pencarian, popup dan navigasi. Hitung ulang jumlah, daftar elemen, serta event listener setelah render; cek juga dependensi tautan dan identitas anggota/divisi.
7. **Migrasi:** audit ketersediaan file dan kesesuaian metadata; pindahkan hanya aset yang benar-benar ada dan telah disetujui. Simpan salinan lokal. Jangan mengasumsikan semua kartu mempunyai gambar.
8. **Pengujian:** uji anon, peserta, pengurus dan pelatih termasuk token invalid/perangkat salah; draft, file invalid, oversized, kegagalan parsial dan retry; popup, filter, pencarian dan mobile; akses publik media dan cache. Gunakan staging bila memungkinkan.
9. **Rollout:** backup, review migration dan patch Worker, deploy bertahap atas persetujuan pengguna, smoke test dan siapkan rollback. Perbarui dokumentasi berdasarkan implementasi yang benar-benar diterapkan.

## Memulai sesi berikutnya

Saat pengguna memberikan link repo, buka repo dan dokumen di atas, lalu jelaskan secara singkat bahwa pekerjaan dilanjutkan dari handoff ini. Sebelum mengedit atau deploy, periksa status repo dan tanyakan yang belum diketahui, terutama URL repo website jika belum ada, kesiapan bucket/custom domain, dan cara memperoleh source Worker yang sudah disamarkan. Jangan meminta pengguna mengirimkan secret. Mulai dengan audit dan rencana tahap pertama; jangan mengklaim infrastruktur atau implementasi sudah ada tanpa verifikasi.
