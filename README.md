# ICTApp
App untuk management Absensi dan Anggota ICT

## Catatan perubahan

### 2.6.6
- Interval polling status langsung diubah dari 10 detik menjadi 60 detik untuk mengurangi jumlah request API.
- Ditambahkan pengingat sesi setelah 10 menit tanpa aktivitas, dengan pilihan melanjutkan sesi atau keluar dan hitung mundur 60 detik sebelum keluar otomatis.
