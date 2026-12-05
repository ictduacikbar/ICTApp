-- DRAFT: jangan deploy tanpa tes terisolasi; rollback RPC 002 saja sebelum tabel 001.
-- Tanpa CASCADE: dependency baru harus ditinjau dan dilepas terlebih dahulu.
BEGIN;
DROP FUNCTION public.website_admin_delete(text, text, bigint, timestamptz);
DROP FUNCTION public.website_admin_save(text, text, bigint, jsonb, timestamptz);
DROP FUNCTION public.website_admin_list(text, text, integer, integer);
DROP FUNCTION public.website_public_categories(integer, integer);
DROP FUNCTION public.website_public_gallery(integer, integer);
DROP FUNCTION public.website_public_positions(integer, integer);
DROP FUNCTION private.website_page_check_(integer, integer);
DROP FUNCTION private.website_admin_check_(text);
COMMIT;
