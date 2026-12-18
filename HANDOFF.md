# Handoff ICTApp

- Repo `main` terakhir dirapikan pada commit `2f56989`. Mulai dengan `git status`; verifikasi kondisi live karena dokumen lama dapat bertentangan.
- Aplikasi: `index.html`, versi 2.7.0; frontend tetap di root. Docs di `docs/`, SQL di `sql/`, Worker lokal di `scripts/worker-patched.js`, tes di `tests/`. API: `api.ictclubsmkn2cikbar.web.id`.
- Voting sudah diterapkan ke Supabase dan Worker; menu diaktifkan. Pengujian browser oleh pengguna, hak akses runtime, rollback dan concurrency belum terbukti lengkap. Mode rahasia bukan anonim bagi operator DB/backup; hasil setelah tutup. Detail: `docs/voting/RANCANGAN-VOTING-ICTAPP.md`, `sql/DRAFT-voting-001-rencana-tes.md`.
- Website dinamis menggunakan Supabase dan R2. Enam tanggal galeri pernah diisi sebagai estimasi dan perlu dikonfirmasi; jangan mengubahnya dengan menebak. Rincian: `docs/website/PROGRES-WEBSITE-DINAMIS.md`.
- Cleanup media ditunda: endpoint hapus Worker dinonaktifkan, registry 005 masih draft tidak aman/teruji. Jangan hapus objek atau jalankan draft/rollback tanpa review, backup dan persetujuan. Keputusan dan pertanyaan tertunda: `docs/cleanup/RENCANA-CLEANUP-MEDIA.md`, `docs/cleanup/RENCANA-UJI-CLEANUP-MEDIA.md`.
- Pengguna meminta setiap perubahan Supabase disertai skrip rollback; rollback voting destruktif. Jangan klaim tes lulus tanpa bukti. Jangan minta atau simpan kredensial. Sebelum deploy atau tindakan destruktif, jelaskan risiko dan minta persetujuan.
