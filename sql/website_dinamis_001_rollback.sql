-- Destruktif: menghapus seluruh metadata website pada tabel ini, bukan objek R2.
-- Review dependensi dan backup sebelum menjalankan; tidak menggunakan CASCADE.
BEGIN;

DROP TABLE public.website_gallery_items;
DROP TABLE public.website_organization_positions;
DROP TABLE public.website_gallery_categories;

COMMIT;
