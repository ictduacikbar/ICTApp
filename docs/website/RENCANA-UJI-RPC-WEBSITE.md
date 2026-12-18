# Rencana uji RPC website sebelum produksi

**Status: rencana untuk draft, bukan persetujuan deploy.** Acuan utama `sql/website_dinamis_001_tables.sql`, `sql/website_dinamis_002_rpc.sql`, dan rollback 002. Kontrak data masih draft. Catat versi/commit yang diuji; bila implementasi berubah, perbarui ekspektasi dan ulangi pengujian. Jangan simpan kredensial, JWT, device identifier asli, atau data pribadi dalam dokumen, fixture, maupun bukti.

## Batas dan persiapan

1. Gunakan proyek/database Supabase **terisolasi**, bukan produksi atau replika yang masih terhubung ke layanan produksi; pastikan endpoint, project ID, database, bucket dan proxy adalah lingkungan uji. Gunakan data sintetis dan akun/perangkat uji yang dapat dicabut. Jangan lakukan tes destruktif di produksi.
2. Sebelum migrasi, ambil backup sesuai prosedur operator, termasuk definisi objek, grant, data relevan dan konfigurasi; simpan aman dan uji pemulihan pada lingkungan terpisah. Backup bukan pengganti rollback. Untuk produksi, persetujuan perubahan dan backup terverifikasi wajib sebelum tindakan apa pun.
3. Inventarisasi schema, owner, RLS/FORCE RLS, grant, policy, trigger, overload fungsi, dependensi, `public.profiles`, `private.me_(text)`, `auth.uid()` serta perilaku proxy. Tinjau `sql/cek_persiapan_rpc_website.sql` dan skrip cek terkait sebelum digunakan. Jangan mengubah owner tabel atau menonaktifkan RLS demi lolos preflight.
4. Siapkan dependensi representatif secara terisolasi, lalu uji 001, 002 dan draft trigger versi 003 sesuai urutan oleh owner tepercaya. Preflight 002 mensyaratkan pengguna saat ini pemilik ketiga tabel, RLS aktif dan FORCE RLS tidak aktif. Verifikasi owner fungsi dan konsekuensi bypass RLS oleh owner; `SECURITY DEFINER` bukan pengganti review keamanan. Jangan menambahkan grant/policy generik. Sebelum deploy 002, mekanisme versi untuk semua jalur UPDATE wajib disetujui dan diuji; 002 saja tidak melindungi dari penulis lain yang tidak memperbarui `updated_at`. Draft 003 adalah kandidat, bukan solusi yang sudah tervalidasi.
5. Siapkan fixture: kategori terpakai published, kategori hanya draft, kategori kosong; beberapa posisi dan galeri published/draft, nilai urutan sama untuk tie-breaker, serta nilai opsional null. Pisahkan data tiap skenario. Uji melalui koneksi role sesuai ACL **dan** jalur HTTP nyata dengan JWT uji valid; SQL sebagai owner saja tidak membuktikan otorisasi API.

## Matriks ACL dan identitas

Ekspektasi berikut adalah draft 001/002, diverifikasi dengan pemeriksaan katalog ACL efektif termasuk grant turunan/PUBLIC dan pemanggilan aktual; privilege lain atau konfigurasi live harus ditinjau terpisah.

| Aktor | RPC publik tiga fungsi | Admin list/save/delete | Tabel & sequence 001 langsung | Helper private langsung |
|---|---|---|---|---|
| `PUBLIC` | Tidak ada grant | Tidak ada grant | Tidak ada grant | Tidak ada grant |
| `anon` | EXECUTE | Ditolak | Ditolak | Ditolak |
| `authenticated` | EXECUTE | EXECUTE, tetapi wajib lolos pemeriksaan admin | Ditolak | Ditolak |
| Owner tepercaya | Sesuai kepemilikan; khusus administrasi | Sesuai kepemilikan; pemeriksaan identitas tetap berlaku | Akses owner; RLS dapat dibypass | Akses owner |

Uji SELECT/INSERT/UPDATE/DELETE tabel dan akses sequence oleh `anon` dan `authenticated`, juga akses helper melalui API dan SQL role tersebut. Pastikan schema exposure, privilege schema, overload dan default privileges tidak menciptakan jalur alternatif. Hak efektif service role atau role lain tidak disimpulkan dari tabel di atas; inventarisasi dan batasi terpisah.

| Kasus admin | Ekspektasi |
|---|---|
| JWT sah, profil aktif `pelatih` atau `pengurus`, device terikat sah | List/save/delete diizinkan sesuai validasi data |
| Tanpa JWT, JWT rusak/kedaluwarsa atau identitas tidak cocok | Ditolak pada gateway atau pemeriksaan server; tidak ada perubahan |
| Role lain, profil tidak ada/nonaktif, role null | Ditolak; tidak ada perubahan |
| Device null, kosong/spasi, salah, tidak terikat atau dicabut | Ditolak; tidak ada perubahan |
| Profil hasil `private.me_` berbeda dari `auth.uid()` | Ditolak `42501` oleh guard jika helper mengembalikan profil tersebut |
| `anon` mencoba admin | Ditolak privilege/gateway sebelum operasi |

Jalankan setiap kombinasi penting untuk **ketiga** operasi admin, termasuk device milik akun lain dan klaim role palsu. `private.me_` dapat menghasilkan error sendiri: catat perilaku aktual tanpa mengasumsikan semua penolakan memiliki kode sama. Verifikasi identitas JWT benar-benar diteruskan dan diperiksa; jangan gunakan service role sebagai pengganti pengguna. Pastikan error/log tidak membocorkan token atau detail internal.

## Kasus fungsional

Catat ID fixture, langkah, hasil aktual/harapan, SQLSTATE bila tersedia, dan kondisi data sebelum/sesudah; samarkan seluruh identitas.

- **Publikasi dan proyeksi:** tiga RPC publik hanya mengembalikan field yang didefinisikan di SQL, tanpa `is_published`, audit, profil atau device. Posisi/galeri draft tidak muncul; kategori hanya muncul bila memiliki item published. Respons kosong adalah `[]`. Admin list memuat draft; resource hanya `categories`, `positions`, `gallery`, lainnya `22023` setelah otorisasi. Draft admin list dan save saat ini mengembalikan seluruh kolom tabel: tinjau dan batasi proyeksi eksplisit sebelum deploy, lalu uji bahwa penambahan kolom internal tidak otomatis membocorkannya.
- **Urutan dan halaman:** posisi berdasarkan tipe ketua, wakil, bendahara, sekretaris, lainnya, lalu key kolasi C dan ID; galeri berdasarkan tanggal, created_at, ID menurun; kategori berdasarkan name kolasi C dan ID. Admin posisi berdasarkan ID, lainnya sesuai SQL. Uji default 50/0, limit 1 dan 100, offset 0, halaman terakhir/kosong serta tie-breaker. Limit null/0/101 dan offset null/negatif menghasilkan `22023`; bedakan parameter dihilangkan dari null eksplisit. Pada dataset statis, gabungan halaman harus sesuai urutan tanpa duplikasi/kehilangan. Dengan perubahan antarhalaman, demonstrasikan offset dapat bergeser; jangan menjanjikan snapshot stabil.
- **Create dan validasi:** untuk setiap resource, create memakai `p_id` dan `p_expected_updated_at` null, semua field yang diizinkan hadir. Uji field ekstra/hilang, JSON bukan object/null, resource salah, ID tidak positif dan kombinasi versi salah (`22023`). Uji constraint 001: key duplikat/format, nama kosong, enum/group, array names kosong/blank/null, image key/icon, tanggal, FK dan thumbnail tanpa image. Pastikan error dan keadaan tanpa perubahan; kode constraint dapat berbeda.
- **Partial update dan null:** 002 **bukan PATCH**: update harus mengirim seluruh field yang diizinkan; field yang dihilangkan ditolak `22023`, bukan dipertahankan. JSON null eksplisit pada field nullable mengosongkan nilai; null pada field wajib ditolak constraint. Uji string kosong berbeda dari null. Setelah gagal, baca ulang dan pastikan data tidak berubah. Daftar field yang tepat ada pada cabang `website_admin_save` untuk tiap resource; jangan sertakan `id` atau audit dalam `p_data`.
- **Optimistic locking update:** baca respons admin dan pertahankan `updated_at` dengan presisi penuh. Dua klien membaca versi sama: update pertama berhasil dan mengembalikan versi lebih baru; update kedua dengan versi lama menghasilkan `40001` tanpa overwrite. ID tidak ada juga `40001`; versi null pada update atau non-null saat create `22023`. Uji berturut-turut dan bersamaan menggunakan koneksi terpisah. Penulis lain wajib memperbarui `updated_at`; audit seluruh jalur tulis dan trigger sebelum mengandalkan perlindungan ini.
- **Delete:** `website_admin_delete` memerlukan device, resource, ID dan `p_expected_updated_at` dengan presisi penuh. Uji delete dengan versi cocok untuk setiap resource, serta versi stale dan ID hilang menghasilkan `40001` tanpa perubahan; ID null/tidak positif atau versi null menghasilkan `22023`. Uji update dan delete bersamaan dengan koneksi terpisah. Kategori yang masih direferensikan ditolak FK dan tidak menghapus item. Delete hanya metadata, tidak menghapus objek R2.
- **Trigger:** inventarisasi trigger aktual dan fungsi yang dipanggil pada tiga tabel. Draft 001 tidak membuat trigger `updated_at`; update RPC menetapkannya sendiri. Uji draft 003 bersama 002, termasuk update non-RPC diikuti update dan delete dengan versi lama, serta urutan trigger, efek samping, rollback dan kegagalan tanpa perubahan parsial. Pastikan trigger lain tidak menurunkan atau menimpa versi; audit pula kemampuan role istimewa menonaktifkan atau melewati trigger.

## Helper, proxy, dan end-to-end

- Verifikasi helper admin menolak `auth.uid()` null dan device kosong, memeriksa profil aktif, ID dan role; helper pagination menolak batas tidak valid. Uji via RPC dan pastikan helper tidak dapat dipanggil langsung oleh role aplikasi. Periksa `SECURITY DEFINER`, owner tepercaya, `search_path = pg_catalog`, nama objek terkualifikasi dan tidak adanya overload/grant yang memperluas akses.
- Melalui proxy/Worker uji, pastikan JWT pengguna dan device uji diteruskan sebagaimana desain, tanpa mengganti identitas menjadi akun istimewa; permintaan yang memalsukan identitas/device tetap ditolak server. Bandingkan hasil direct RPC dan proxy untuk publik, admin valid, penolakan, pagination, null, konflik dan error. Pastikan respons/error tidak mengungkap rahasia, logging disunting, dan cache tidak mencampur respons admin dengan publik. CORS atau penyembunyian UI bukan kontrol otorisasi.
- Uji website/panel: loading, kosong, error dan retry, konten draft tidak muncul, halaman/filter sesuai data publik, rendering teks aman dan fallback media. Upload/hapus media bukan bagian transaksi RPC; verifikasi integrasi terpisah memakai bucket uji dan tanpa menganggap delete metadata menghapus file.

## Rollback dan pengujian konfirmasi

1. Di database uji yang telah dibackup, inventarisasi trigger dan dependensi. Sebelum rollback 003, hentikan semua jalur tulis atau siapkan mekanisme versi pengganti yang telah diuji: 002 tetap memperbarui versi untuk update RPC, tetapi tidak menjamin penulis non-RPC melakukannya. Jalankan `sql/website_dinamis_003_version_trigger_rollback.sql` sebagai role berwenang, tanpa `CASCADE`. Konfirmasi tiga trigger dan fungsi 003 hilang, sedangkan RPC 002, tabel, data, RLS dan grant tetap; versi data tidak dipulihkan. Jangan buka kembali jalur tulis tanpa perlindungan versi yang memadai.
2. Uji kegagalan rollback 003 secara terisolasi, misalnya dengan dependensi tambahan pada fungsi: seluruh transaksi harus batal sehingga ketiga trigger dan fungsi tetap ada. Investigasi dependensi, jangan paksa hapus. Uji pemasangan ulang 003 dan ulangi pengujian versi, konflik update/delete serta urutan trigger sebelum membuka akses tulis.
3. Untuk rollback penuh, hentikan jalur tulis, rollback 003 sebelum 001, lalu jalankan `sql/website_dinamis_002_rollback.sql` sebagai role berwenang, tanpa `CASCADE`, sebelum rollback 001. Jika dependensi menghalangi, transaksi terkait harus gagal tanpa perubahan parsial; investigasi dan tinjau dependensi, jangan paksa hapus.
4. Konfirmasi via katalog bahwa enam RPC dan dua helper 002 sudah tidak ada; tabel, data, RLS, grant dan sequence 001 tetap sesuai keadaan sebelum rollback. Konfirmasi endpoint RPC tidak lagi tersedia dan jalur aplikasi menangani kegagalan dengan aman. Rollback 002 tidak mengembalikan perubahan data hasil save/delete dan tidak memulihkan media.
5. Uji restore backup pada lingkungan terpisah, bandingkan data, definisi, ACL dan akses fungsional. Jika perlu rollback 001, tinjau `sql/website_dinamis_001_rollback.sql` secara terpisah: berpotensi menghapus data; lakukan hanya pada fixture terisolasi setelah dependensi dilepas dan backup terverifikasi.
6. Uji pemasangan ulang 002 dan 003 sesuai urutan pada lingkungan uji yang sesuai dan ulangi smoke test ACL, publik, admin, konflik, trigger dan proxy. Catat bukti serta hasil restore, bukan rahasia.

## Kriteria keluar dan konfirmasi produksi

Semua kasus relevan lulus, tidak ada akses/bocor lintas role, backup dan restore terbukti, owner/RLS/trigger/proxy serta jalur tulis telah direview, perlindungan versi delete dan kontrak full replacement diterima serta diuji ulang. Catat penyimpangan, pemilik risiko dan persetujuan eksplisit sebelum rollout. Di produksi hanya lakukan pemeriksaan konfirmasi **non-destruktif** yang disetujui: identitas lingkungan, versi, ACL/RLS dan smoke read publik/admin menggunakan akun uji yang disetujui; jangan menjalankan create/update/delete, rollback, atau tes destruktif. Bila konfirmasi gagal, hentikan rollout dan ikuti rencana insiden/perubahan yang disetujui.
