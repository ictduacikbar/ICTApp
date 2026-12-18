# Rancangan voting ICTApp

Status: migration Supabase `voting_001` dan proxy Worker diterapkan atas permintaan pengguna; pengujian fungsional, hak akses runtime dan concurrency belum dilakukan. Menu aplikasi disiapkan untuk pengujian manual. Cleanup media tetap ditunda.

## Keputusan fitur

- Pengurus dan pelatih mengelola voting; seluruh anggota aktif yang memenuhi validasi perangkat boleh ikut. Hak mengelola dan memilih tidak saling mengecualikan.
- Pembuat memilih satu pilihan atau beberapa pilihan; pilihan jamak membutuhkan batas yang jelas dan validasi server.
- Peserta boleh mengganti pilihan selama terbuka. Jadwal mulai/tutup ditetapkan dan pengurus/pelatih dapat menutup lebih awal; status efektif dihitung server, tidak bergantung scheduler.
- Mode rahasia selalu menampilkan hasil setelah ditutup; mode bernama dapat memilih hasil langsung atau setelah tutup, default setelah tutup. Identitas dan pilihan pada mode bernama hanya untuk pengurus/pelatih. Voting tertutup tetap terlihat sebagai arsip.
- Pertanyaan dan opsi dikunci setelah suara pertama, termasuk saat semua suara kemudian ditarik jika penarikan diperbolehkan. Penghapusan voting yang sudah memiliki suara memerlukan konfirmasi; retensi dan efek hapus harus dijelaskan.
- Keputusan pengguna: versi pertama tanpa notifikasi voting, termasuk voting terjadwal. Notifikasi dapat dirancang sebagai pengembangan berikutnya; jangan menjanjikan pengiriman tanpa implementasi dan uji.

## Privasi: keputusan mode rahasia

Mode bernama menyimpan identitas dan pilihan; pengurus/pelatih memiliki akses rinci. Mode 'anonim' tidak boleh dinyatakan anonim kuat hanya karena UI menyembunyikan nama. Mencegah pemilihan ganda, mendukung penggantian suara, dan sekaligus menyembunyikan hubungan identitas-pilihan dari operator database adalah persoalan desain yang belum diselesaikan.

**Keputusan pengguna: pilihan 1, disebut mode rahasia.** Hubungan akun dan pilihan disimpan di server; pengguna aplikasi lain, termasuk pengurus/pelatih, tidak diberi akses ke hubungan tersebut melalui API/UI. Operator database berwenang dan backup tetap dapat mengaksesnya. Jelaskan batas ini di UI. Alternatif yang telah dipertimbangkan:

1. **Rahasia dari pengguna aplikasi**: server dapat menyimpan hubungan identitas-pilihan untuk mengelola suara unik dan perubahan; API/UI tidak memperlihatkannya, termasuk kepada pengurus/pelatih. Operator database berwenang dan backup dapat mengaksesnya. Nama yang tepat adalah 'rahasia', bukan anonim absolut.
2. **Anonimitas lebih kuat**: mekanisme kredensial/ballot terpisah dengan protokol yang direview dan pengelolaan kunci; korelasi lewat log/waktu/akses istimewa tetap menjadi risiko. Perlu desain, keahlian dan tes tambahan; jangan menjanjikan operator sama sekali tidak bisa menghubungkan suara tanpa model ancaman dan verifikasi independen.

Jumlah kecil responden, perubahan suara, waktu akses, backup, log proxy/DB, dan akses operator dapat mengungkap atau menyimpulkan pilihan. Kebijakan retensi dan pesan di UI harus mencerminkan model yang dipilih. Jangan menaruh pilihan atau token dalam log/notifikasi.

## Integrasi dan kontrol

- Menu Voting untuk role yang berhak; cek role eksplisit di server, bukan hanya menu. Periksa akun aktif, JWT dan perangkat pada setiap RPC dengan pola helper aktual. Pemeriksaan read-only menemukan `private.me_(text)` memeriksa `auth.uid()`, status aktif dan pasangan perangkat; `private.staff_(text)` menolak role peserta, sehingga batas eksplisit pelatih/pengurus tetap perlu direview.
- Worker produksi menggunakan allowlist RPC; penambahan hanya RPC yang diaudit, identitas pengguna diteruskan, tidak memakai service-role key. Perubahan Worker perlu review, pengujian dan persetujuan terpisah.
- Data polling dan suara mempunyai RLS serta grant eksplisit; akses langsung dibatasi. `SECURITY DEFINER` memakai owner tepercaya, search_path aman dan proyeksi eksplisit. Validasi server untuk pilihan, jumlah, deadline, status, hak baca dan penggantian suara.
- Perubahan suara harus atomik dan memakai versi suara yang terakhir dibaca untuk menolak permintaan stale; klien harus memuat ulang saat konflik. Satu pengguna tidak boleh memperoleh lebih dari satu ballot aktif per voting. Simpan waktu server; transaksi bersamaan antara suara, penutupan dan perubahan opsi harus memiliki hasil yang didefinisikan dan diuji.
- Notifikasi voting tidak termasuk versi pertama. Jika ditambahkan kemudian, audit helper `private.notify_role_` yang ditemukan live dan dispatch frontend; dedup notifikasi existing bukan jaminan idempotensi permanen. Jadwal memerlukan mekanisme pemicu tersendiri.
- Device ID di localStorage adalah identifier binding, bukan bukti kriptografis kepemilikan perangkat. Wrapper frontend mengirim `p_device` dan menghasilkan null saat RPC gagal; bedakan error dari respons kosong.
- Paginasi list/arsip dan hasil, state loading/kosong/error/retry dan render teks aman. Hindari bocornya suara melalui respons, error, logs, cache, ekspor, atau notifikasi.

## Kasus uji dan kriteria selesai

1. ACL/JWT/perangkat: anon, token salah/kedaluwarsa, peserta, pengurus, pelatih, akun nonaktif, perangkat salah/cabutan; tes SQL role dan HTTP nyata. Role admin tidak dapat ditempa klien.
2. Create/edit/close/archive/delete: batas teks/opsi, jadwal salah, close sebelum mulai, edit setelah suara pertama, konfirmasi hapus, akses langsung tabel/sequence dan hasil antar role.
3. Pilihan tunggal/jamak: opsi tidak sah atau duplikat, batas jumlah, polling tertutup/terjadwal, pergantian dan retry. Jalankan transaksi bersamaan dua koneksi termasuk saat close dan saat opsi diubah; tidak ada suara ganda atau hasil parsial.
4. Hasil langsung/setelah tutup: uji setiap role sebelum dan sesudah tenggat dan saat penutupan manual, termasuk mode bernama dan pilihan privasi final. Pastikan API/log/notifikasi tidak membocorkan data di luar kontrak.
5. Jadwal di zona waktu yang benar, batas waktu tepat, retry notifikasi dan idempotensi; tidak ada notifikasi duplikat atau bocoran hasil.
6. Backup, restore dan rollback diuji pada lingkungan terisolasi jika tersedia; rollback tidak menghapus data suara tanpa persetujuan dan backup. Rekam versi yang diuji. Tidak lakukan tes tulis/destruktif pada produksi tanpa rencana dan persetujuan.
7. Lakukan review model ancaman privasi serta verifikasi independen proporsional sebelum menggunakan istilah anonim kuat. Catat bukti, keterbatasan, dan persetujuan rollout.

## Status pemeriksaan awal

- Berdasarkan pencarian katalog live terhadap nama fungsi yang mengandung `vot` atau `poll`, tidak ditemukan fungsi terkait; ini bukan bukti menyeluruh tidak adanya semua objek atau integrasi voting.
- Fungsi notifikasi live ditemukan. Ringkasan jumlah baris `list_tables` bisa bersifat perkiraan dan tidak dipakai untuk menyimpulkan isi database.
- Belum ada migration, perubahan Worker, frontend, atau pengujian runtime voting.
