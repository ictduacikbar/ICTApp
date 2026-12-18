-- DRAFT BELUM DIUJI: JANGAN JALANKAN ATAU DEPLOY, TERMASUK DI PRODUKSI.
-- REVIEW: penghapusan lock trigger dapat berlomba dengan transaksi tombstone;
-- pemeriksaan deleting tidak mengunci claim. Rollback ini belum aman.
-- PARTIAL ROLLBACK, bukan pemulihan R2 dan bukan pembukaan penulis legacy.
-- Hentikan semua upload/claim/worker; tunggu dan rekonsiliasi R2 sebelum menjalankan.
-- Guard, registry, audit dan tombstone sengaja dipertahankan.
BEGIN;
DO $guard$
BEGIN
  IF EXISTS (SELECT 1 FROM private.website_media_registry_005 WHERE status = 'deleting') THEN
    RAISE EXCEPTION 'rollback ditolak: masih ada klaim deleting';
  END IF;
END
$guard$;
REVOKE EXECUTE ON FUNCTION public.website_media_tombstone_005(text, uuid, text) FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER website_media_lock_005 ON public.website_organization_positions;
DROP TRIGGER website_media_lock_005 ON public.website_gallery_items;
DROP FUNCTION private.website_media_statement_005();
DROP FUNCTION private.website_media_lock_005();
-- Jangan drop guard/tombstone: referensi ke objek deleted tetap ditolak.
COMMIT;
-- Untuk kembali mengaktifkan 005, restore kedua lock trigger dan fungsi dari
-- migrasi (bukan seluruh CREATE TABLE). Belum ada script reapply terpisah.
