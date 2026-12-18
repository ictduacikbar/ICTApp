# Rencana cleanup media ICTApp

Status: rancangan; belum diimplementasikan atau di-deploy. Jangan hapus objek produksi berdasarkan prefix atau hasil inventaris saja.

## Keputusan

- Cleanup manual oleh pelatih atau pengurus, dengan konfirmasi batch dan masa tunggu minimal 24 jam sejak objek terakhir menjadi tidak terpakai, bukan sekadar sejak diunggah.
- Cakupan hanya objek yang terbukti dikelola ICTApp. Objek lama atau dengan kepemilikan tidak diketahui dikecualikan, meski key cocok prefix. Referensi posisi dan galeri, baik draft maupun published, termasuk thumbnail, melindungi objek.
- Foto yang diganti, metadata yang dihapus, dan upload yang gagal disimpan tidak langsung menghapus objek R2.

## Risiko saat ini

Versi Worker sebelumnya memiliki `DELETE /api/website/media` yang hanya memvalidasi format key. Mitigasi penolakan sementara telah di-deploy pada versi `5f9eeeb4-8e41-429b-84d1-bb14cf658ffd`; pengujian dengan akun admin belum dilakukan. Jangan mengaktifkan kembali endpoint lama. Rollback ke versi sebelumnya mengembalikan perilaku hapus yang tidak aman.

## Desain yang perlu diimplementasikan dan diuji

1. Registry media di database mencatat key unik yang dihasilkan server, status upload, waktu, dan pemilik; gagal tertibkan upload ke status terdaftar atau gagal dengan rekonsiliasi objek tersisa. Jangan otomatis mengadopsi objek lama. Pisahkan pendaftaran sebelum upload, penyelesaian upload dan retry; akses langsung ke registry dibatasi.
2. Semua jalur yang dapat mengubah referensi media (termasuk RPC save/delete, penulis istimewa, `service_role`, trigger, dan pekerjaan batch) harus memakai protokol penguncian yang sama atau dibatasi haknya. Dalam transaksi, kunci baris registry dari semua key lama dan baru dengan urutan deterministik, periksa status, ubah referensi, dan perbarui waktu mulai tidak terpakai ketika referensi terakhir hilang. Key yang tidak terdaftar hanya boleh tetap digunakan sebagai legacy, bukan dihapus melalui cleanup. Trigger saja tidak mencegah bypass oleh role berwenang; audit dan pembatasan akses tetap diperlukan.
3. Daftar kandidat hanya menampilkan objek registry berstatus siap dan tanpa referensi selama sedikitnya 24 jam. Sertakan ukuran, waktu, dan identitas key; jika data tidak dapat dibuktikan, kecualikan. Upload yatim memerlukan aturan eksplisit untuk memulai masa tunggu.
4. Setelah autentikasi server untuk setiap permintaan dan konfirmasi batch, transaksi database mengunci registry, memeriksa ulang seluruh referensi, usia dan status, lalu mengubah status menjadi `deleting`. Semua jalur yang menambah referensi wajib menolak `deleting` dan `deleted`. Ini menutup race lintas database dan R2 tanpa mengklaim transaksi atomik antar layanan.
5. Worker menghapus hanya key yang telah diklaim dalam database. Catat hasil audit per key dan operator; tandai `deleted` setelah sukses. Jika terjadi timeout atau crash, pertahankan `deleting` dan lakukan rekonsiliasi/idempotent retry terotorisasi. Jangan memulihkan status `ready` jika hasil penghapusan R2 belum pasti. Kegagalan parsial dilaporkan per item.
6. Audit juga jalur yang mungkin memakai objek di luar tabel website. Registry tidak membuktikan tidak ada konsumen eksternal; cleanup dibatasi ke key yang kebijakan aplikasinya melarang penggunaan eksternal, dan legacy dikecualikan.
7. Rollback skema harus menghentikan cleanup, menyelesaikan atau merekonsiliasi klaim `deleting`, dan mempertahankan registry/audit; menghapus registry tidak memulihkan objek R2. Rencanakan backup objek dan prosedur pemulihan terpisah sebelum menghapus permanen.

## Pengujian sebelum rollout

Gunakan Supabase dan bucket uji terisolasi dengan fixture sintetis. Uji role, JWT/device, publik dan peserta ditolak; referensi draft/published pada semua kolom; 24 jam dihitung sejak tidak terpakai; objek legacy dikecualikan; batch campuran dan retry; gagal upload, timeout sebelum/sesudah hapus, crash dan rekonsiliasi. Jalankan race dua koneksi antara klaim hapus dan penambahan referensi untuk setiap jalur tulis, termasuk penulis istimewa. Periksa audit tanpa token/secret, backup dan restore objek, rollback, dan regresi fitur existing. Jangan menguji hapus di bucket produksi.
