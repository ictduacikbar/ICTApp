# Draft kontrak data website dinamis

**Status: draft untuk review, belum menjadi schema, API, atau migration.** Disusun berdasarkan halaman modern lokal, handoff, hasil audit Supabase, dan keputusan pengguna. Nama field, format, batas, dan perilaku dapat berubah sebelum implementasi. Pengguna mengonfirmasi metadata dan deskripsi disimpan di Supabase, sedangkan file foto tetap di R2.

## Tujuan dan cakupan

ICTApp menyediakan pengelolaan struktur organisasi dan galeri untuk pelatih/pengurus. Website modern membaca metadata yang dipublikasikan; file media disimpan di R2. Data publik tidak memuat identitas internal, perangkat, atau metadata admin. Endpoint dan signature RPC belum diputuskan.

Pada pemeriksaan repo website `main`, kedua HTML modern identik dengan salinan ICTApp. Tujuh path foto pengurus yang dirujuk tersedia di repo website, sedangkan enam path foto galeri yang diperiksa tidak ditemukan. Ini bukan inventaris seluruh aset atau verifikasi deployment live.

## Struktur organisasi: posisi, bukan orang

Satu record mewakili satu **posisi** dan dapat menampilkan beberapa nama. Contoh logis, bukan JSON API final:

| Field usulan | Kegunaan |
|---|---|
| `id` | ID stabil posisi. |
| `key` | Kunci unik stabil, misalnya `ketua-umum` atau `kadiv-dkv`. |
| `group` | Kelompok filter: `inti` atau `divisi`. |
| `position_type` | Jenis posisi untuk urutan template: ketua, wakil, bendahara, sekretaris, atau ketua divisi. Urutan bukan pengaturan manual pengurus. |
| `names` | Daftar nama tampilan yang mendukung beberapa orang dan pemisahan baris. |
| `card_title`, `detail_title` | Jabatan pada kartu dan popup; boleh berbeda. |
| `badge` | Label atau penanda kartu bila diperlukan. |
| `quote`, `motto` | Teks kutipan dan moto. |
| `image_key`, `image_alt` | Referensi objek foto dan teks alternatif; foto boleh tidak tersedia. |
| `fallback_icon` | Ikon fallback dari daftar yang disetujui, bukan HTML bebas. |
| `division_key` | Relasi opsional ke divisi untuk tombol ketua divisi; unik bila ada. |
| `is_published` | Status tampil di website; khusus metadata admin, bukan privasi file. |

Representasi pasti `names`, batas ukuran, field opsional, aturan badge dan penyimpanan `division_key` perlu diputuskan pada review schema. Perbedaan teks kartu dan popup dipertahankan. Urutan template adalah ketua, wakil, bendahara, sekretaris, lalu ketua divisi; urutan sesama ketua divisi bebas dan harus deterministik. Pengurus tidak mengubah urutan template. Tombol ketua divisi tetap ditampilkan; jika posisi belum ada atau belum dipublikasikan, tampilkan penjelasan bahwa ketua belum tersedia tanpa mengungkap konten tersembunyi.

## Galeri

| Field usulan | Kegunaan |
|---|---|
| `id`, `gallery_date` | Identitas stabil dan tanggal kegiatan/foto yang wajib diisi; urutan terbaru dahulu, lalu waktu pembuatan dan ID sebagai tie-breaker. |
| `category_id` | Referensi kategori dinamis yang dikelola pengurus. Label dan kunci berasal dari data kategori, bukan salinan bebas pada setiap item. |
| `period_text` | Keterangan bebas seperti “Sesi Rutin · Programming”; tidak terbatas tipe tanggal. |
| `card_title`, `card_description` | Teks ringkas pada kartu dan pencarian. |
| `detail_title`, `detail_description` | Teks popup; dapat berbeda dari kartu. |
| `image_key`, `thumbnail_key`, `image_alt` | Referensi gambar penuh, thumbnail opsional, dan teks alternatif. |
| `fallback_icon` | Ikon fallback dari daftar yang disetujui. |
| `is_published` | Kontrol publikasi metadata. |

Foto dan thumbnail boleh kosong agar placeholder tetap berfungsi. Jika thumbnail kosong, UI dapat memakai gambar penuh. Field audit seperti waktu dibuat/diperbarui dan identitas pengubah hanya untuk admin bila diperlukan.

## Kategori galeri dinamis

Kategori disimpan di Supabase dan dapat ditambahkan, diubah, serta dihapus oleh pengurus melalui panel. Data mencakup ID stabil, kunci unik, dan nama tampilan. Kategori awal adalah Kegiatan, Programming, DKV, dan Fotografi. Filter publik menampilkan hanya kategori dengan item published, diurutkan alfabetis setelah tombol Semua. Penghapusan kategori yang masih dipakai item galeri ditolak sampai item dipindahkan ke kategori lain.

## Kontrak perilaku

- Publik hanya memperoleh record published, dengan urutan stabil. Hitungan, filter, pencarian, navigasi popup, serta daftar ketua divisi berasal dari dataset publik yang relevan; tidak memakai hitungan statis lama.
- Pertahankan filter struktur, galeri, pencarian, grid/list, popup dan navigasi sesuai hasil filter, keyboard, focus trap/restore, label aksesibel, serta empty state.
- Bedakan loading, sukses kosong, dan error. Sukses kosong tidak memunculkan ulang data statis; fallback saat error tidak boleh menampilkan ulang konten yang sengaja disembunyikan.
- Render teks sebagai teks DOM, bukan HTML mentah. Validasi URL media; jangan terima path arbitrer atau ikon/HTML bebas tanpa validasi.
- Format respons, versi, pagination/batas data, error dan fallback offline belum final; tetapkan berdasarkan kebutuhan dan pengujian sebelum kontrak API dibekukan.

## Media dan akses

- Usulan: simpan object key R2 yang dibatasi ke prefix yang disetujui, bukan URL arbitrer. Server menghasilkan key acak dan URL publik hanya dari domain media yang disetujui.
- File di bucket publik dapat diakses melalui URL meskipun metadata draft. Pengguna telah menyetujui foto draft boleh disimpan di bucket publik; jangan menyimpan data yang harus dirahasiakan di sana.
- Setiap operasi admin, termasuk upload dan hapus, wajib memverifikasi identitas, status aktif, role pelatih/pengurus, dan binding perangkat di server. Validasi token saja atau menyembunyikan tombol tidak cukup.
- Validasi ukuran, tipe dan isi file serta dimensi di server; pembatasan browser dan CORS bukan pengganti otorisasi/validasi.
- R2 dan PostgreSQL bukan satu transaksi. Tentukan urutan upload/simpan, cleanup dan retry, cek referensi sebelum hapus, serta perilaku cache dan rollback sebelum mengimplementasikan penghapusan media.
- Implementasi RPC, grant, RLS, owner, `search_path`, dan penerusan identitas dari Worker harus direview terhadap konfigurasi live. Jangan menonaktifkan RLS atau menambahkan policy generik.

## Keputusan yang disepakati

- Tanggal kegiatan/foto wajib; galeri ditampilkan terbaru dahulu. Teks periode bebas tetap terpisah.
- Setiap item galeri memiliki maksimal satu foto utama; setiap posisi organisasi maksimal satu foto bersama. Foto boleh kosong.
- Pelatih dan pengurus dapat mengubah, menerbitkan, dan menyembunyikan konten tanpa persetujuan tambahan.
- Saat API gagal, tampilkan pesan konten sementara tidak tersedia dan tombol coba lagi, tanpa menghidupkan kembali data statis lama.
- Tujuh foto pengurus yang tersedia boleh digunakan sebagai data awal setelah nama dan isi diverifikasi. Gunakan placeholder untuk galeri sampai foto diunggah.
- File R2 lama dipertahankan saat item dihapus atau foto diganti; pembersihan dilakukan terpisah setelah referensi diperiksa.

Detail teknis seperti representasi nama multi-orang, batas ukuran teks, thumbnail dan respons API masih perlu ditetapkan dan direview saat implementasi.

## Implementasi dan rollout

Setelah keputusan disepakati: review source Worker dan schema live yang relevan; buat migration version-controlled beserta rollback dan uji akses berdasarkan role; review sebelum menjalankan SQL; integrasikan Worker, panel, dan website bertahap. Audit dan migrasikan hanya aset yang benar-benar tersedia, dengan backup dan rencana rollback.
