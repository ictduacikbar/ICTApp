-- DRAFT: belum deploy; review dan uji pada database terisolasi setelah 001.
-- Setiap UPDATE mengganti updated_at, termasuk UPDATE tanpa perubahan data.
-- Berlaku untuk UPDATE biasa, bukan INSERT/DELETE; penulis tetap harus memakai
-- predicate versi untuk mencegah lost update dan menjaga presisi mikrodetik.
-- Bypass dimungkinkan oleh role berwenang yang menonaktifkan/mengubah trigger,
-- mengubah session_replication_role, atau melalui trigger lain yang berjalan
-- sesudahnya dan menimpa NEW.updated_at. Batasi hak istimewa dan audit trigger.
-- Nilai infinity atau timestamp mendekati batas tipe dapat menggagalkan jaminan
-- versi atau menyebabkan overflow; validasi data sebelum penerapan.
BEGIN;

CREATE FUNCTION private.website_version_updated_at_()
RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog
AS $fn$
BEGIN
    IF NOT pg_catalog.isfinite(OLD.updated_at) THEN
        RAISE EXCEPTION 'updated_at harus finite untuk versioning';
    END IF;
    NEW.updated_at := greatest(pg_catalog.clock_timestamp(), OLD.updated_at + interval '1 microsecond');
    RETURN NEW;
END
$fn$;

REVOKE ALL ON FUNCTION private.website_version_updated_at_() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER website_version_updated_at
BEFORE UPDATE ON public.website_gallery_categories
FOR EACH ROW EXECUTE FUNCTION private.website_version_updated_at_();

CREATE TRIGGER website_version_updated_at
BEFORE UPDATE ON public.website_organization_positions
FOR EACH ROW EXECUTE FUNCTION private.website_version_updated_at_();

CREATE TRIGGER website_version_updated_at
BEFORE UPDATE ON public.website_gallery_items
FOR EACH ROW EXECUTE FUNCTION private.website_version_updated_at_();

COMMIT;
