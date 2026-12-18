# Pengujian cleanup media

Status: rencana; cleanup tetap nonaktif. Jangan menjalankan penghapusan pada foto produksi. Gunakan fixture sintetis pada bucket dan database terisolasi bila tersedia; persetujuan untuk menggunakan satu environment tidak berarti izin menghapus objek yang sudah ada.

## Pemeriksaan sebelum aktivasi

- Pastikan semua jalur tulis, termasuk `website_admin_save`, SQL owner, `service_role`, trigger, dan pekerjaan batch mematuhi guard atau telah dibatasi; role istimewa dapat mengubah/menonaktifkan trigger. Audit akses dan kebijakan operasional, bukan hanya ACL role aplikasi.
- Pastikan identitas pemilik key tidak dapat dipalsukan oleh klien, objek lama tidak otomatis diadopsi, dan tidak ada pemakaian eksternal. Foto di bucket publik tidak menjadi privat karena berstatus draft.
- Pastikan backup objek berikut metadata dapat dipulihkan, dan amankan audit serta tombstone selama rollback. Catat bukti tanpa token atau data pribadi.

## Skenario integrasi dan concurrency

1. Upload berhasil, gagal, timeout, retry, dan pembatalan sebelum simpan; pastikan objek yang masih dapat ditulis tidak menjadi kandidat. Periksa status registry dan audit.
2. Referensi dari posisi, gambar galeri, atau thumbnail, pada draft dan published, menolak claim. Key yang sama di beberapa kolom/baris tetap terlindungi hingga referensi terakhir hilang.
3. Waktu tunggu minimal 24 jam dimulai saat referensi terakhir hilang atau upload yatim diselesaikan secara pasti, bukan saat file pertama kali diunggah. Uji batas 24 jam dan penambahan ulang referensi.
4. Dua koneksi: claim vs tambah/ganti referensi, dua claim sekaligus, delete metadata vs claim, dan multi-row berlawanan. Pastikan objek yang berhasil diklaim tidak bisa dirujuk kembali; uji deadlock/retry tanpa kehilangan integritas.
5. JWT salah/kedaluwarsa, peserta, akun nonaktif, perangkat salah, dan anon ditolak; pengurus serta pelatih valid dapat melihat kandidat dan mengonfirmasi batch. Audit hanya mencatat identitas dan hasil yang diperlukan.
6. Gagal sebelum R2 delete, sesudah R2 delete sebelum commit, timeout dan proses terhenti: status tetap aman, retry idempoten, audit per item, dan hasil batch parsial terlihat.
7. Objek legacy, key di luar cakupan, dan objek yang mungkin digunakan eksternal tidak menjadi kandidat. Uji object generation/ETag agar retry tidak menghapus objek pengganti.
8. Uji penonaktifan/rollback dan pemulihan pada fixture: tidak ada penghapusan audit atau guard yang membolehkan referensi ke objek terhapus. Periksa regresi upload, panel, publikasi dan API website.

## Kondisi saat ini

Worker produksi versi `5f9eeeb4-8e41-429b-84d1-bb14cf658ffd` menolak hapus media setelah otorisasi. Ini bukan implementasi cleanup. Migration registry, mekanisme claim, panel kandidat dan pengujian integrasi belum tersedia. PostgreSQL, Docker dan Supabase CLI belum ditemukan di perangkat pada pemeriksaan terakhir.
