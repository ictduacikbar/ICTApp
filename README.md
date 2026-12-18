# ICTApp

ICTApp adalah aplikasi manajemen kegiatan dan keanggotaan **ICT Club SMKN 2 Cikarang Barat**. Aplikasi ini membantu pelatih, pengurus, dan peserta mengelola kehadiran, kas, kegiatan, pembelajaran, serta konten website organisasi.

**Versi aplikasi:** 2.7.0 (sesuai metadata pada `index.html`).

## Akses

- **Aplikasi:** [app.ictclubsmkn2cikbar.web.id](https://app.ictclubsmkn2cikbar.web.id/)
- **Website ICT Club:** [ictclubsmkn2cikbar.web.id](https://ictclubsmkn2cikbar.web.id/)
- **API aplikasi:** `https://api.ictclubsmkn2cikbar.web.id` — Cloudflare Worker yang meneruskan permintaan ke Supabase; bukan halaman aplikasi.
- **Media website:** `https://media.ictclubsmkn2cikbar.web.id` — domain publik untuk file media di Cloudflare R2.

## Fitur

- **Keanggotaan dan akun:** pendaftaran, pengelolaan anggota dan divisi, login dengan NIK dan password, perubahan password, serta pengikatan perangkat.
- **Kehadiran dan kas:** pencatatan absensi, tagihan dan pembayaran kas, laporan, serta ekspor data.
- **Kelompok:** pembagian dan pengelolaan kelompok anggota.
- **Event:** pengajuan, peninjauan, pengelolaan peserta dan tugas kegiatan.
- **Kursus dan nilai:** materi, pertemuan, tugas, pengumpulan, penilaian, dan pemantauan progres belajar.
- **Notifikasi:** pemberitahuan kegiatan dan informasi aplikasi.
- **Voting:** voting pilihan tunggal atau jamak dengan jadwal, penutupan manual, dan arsip. Pengurus dan pelatih dapat mengelola voting; anggota aktif dapat memberikan atau mengubah suara selama voting terbuka.
- **Konten website:** pengelolaan struktur organisasi, kategori, dan galeri website oleh pengurus dan pelatih, termasuk unggah media.
- **Tampilan aplikasi:** antarmuka responsif dan manifest untuk tampilan standalone pada perangkat yang mendukung.

Menu dan operasi yang tersedia bergantung pada peran akun. Pemeriksaan hak akses tetap dilakukan di server; penyembunyian menu bukan pengganti otorisasi.

### Privasi voting

Voting mendukung mode **bernama** dan **rahasia**. Pada mode bernama, pengurus dan pelatih dapat melihat identitas serta pilihan pemilih saat hasil tersedia. Pada mode rahasia, rincian tersebut tidak ditampilkan melalui aplikasi dan hasil baru ditampilkan setelah voting ditutup.

**Rahasia bukan anonim absolut:** hubungan akun dan pilihan tetap disimpan di database dan dapat diakses operator database yang berwenang atau melalui backup. Hasil kelompok kecil masih dapat memungkinkan orang menyimpulkan pilihan. Notifikasi khusus voting belum tersedia pada versi pertama.

## Teknologi dan struktur

- Frontend aplikasi: HTML, CSS, dan JavaScript pada `index.html`.
- Autentikasi dan database: Supabase Auth dan PostgreSQL/RPC.
- Proxy API dan media: Cloudflare Worker serta R2.
- `index-modern.html` dan `galeri-modern.html`: salinan halaman modern website publik yang terkait integrasi konten dinamis.
- `sql/`: skrip dan draft database. **File berlabel draft atau rollback tidak boleh dijalankan tanpa review, backup, dan persetujuan.**
- `scripts/`: source kerja Worker yang berkaitan dengan deployment.
- `tests/`: pengujian lokal berbasis mock. Jalankan dari root repo, misalnya `node --test tests/test-voting.local.cjs tests/test-worker-patched.local.cjs`.
- `docs/`: dokumentasi aplikasi, pengembangan, laporan audit, serta rencana website, voting, dan cleanup media.

Dokumentasi tambahan tersedia di `docs/DOKUMENTASI-SCAN.md`, `docs/SUPABASE-FUNCTIONS.md`, `docs/website/PROGRES-WEBSITE-DINAMIS.md`, dan `docs/voting/RANCANGAN-VOTING-ICTAPP.md`.

## Pengembangan

Sajikan checkout ini menggunakan server HTTP lokal dan buka `index.html` di browser; beberapa fitur memerlukan koneksi ke API dan akun yang berwenang. Jangan menyimpan password, token, service-role key, atau kredensial lainnya di repo. Perubahan pada Supabase, Worker, dan deployment memerlukan review serta rencana rollback terpisah.

Pengujian manual voting dan integrasi produksi masih diperlukan; keberadaan menu atau migration bukan bukti bahwa seluruh skenario hak akses dan concurrency telah terverifikasi.

## Catatan perubahan

### 2.7.0

- Ditambahkan pengelolaan konten website dan fitur voting.
- Versi aplikasi diperbarui dari 2.6.6 menjadi 2.7.0. Pengujian integrasi voting masih diperlukan.

### 2.6.6

- Interval polling status langsung diubah dari 10 detik menjadi 60 detik untuk mengurangi jumlah request API.
- Ditambahkan pengingat sesi setelah 10 menit tanpa aktivitas, dengan pilihan melanjutkan sesi atau keluar dan hitung mundur 60 detik sebelum keluar otomatis.
