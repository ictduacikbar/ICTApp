-- DRAFT: belum deploy; rollback hanya trigger dan fungsi 003.
-- Tanpa CASCADE: dependency lain harus ditinjau terlebih dahulu.
-- Setelah rollback, 002 saja tidak menjamin semua penulis memperbarui versi.
-- Hentikan semua jalur tulis atau pastikan mekanisme pengganti telah diuji
-- sebelum rollback dan sebelum membuka kembali akses tulis.
BEGIN;

DROP TRIGGER website_version_updated_at ON public.website_gallery_categories;
DROP TRIGGER website_version_updated_at ON public.website_organization_positions;
DROP TRIGGER website_version_updated_at ON public.website_gallery_items;
DROP FUNCTION private.website_version_updated_at_();

COMMIT;
