-- Verifikasi read-only migration 001 setelah diterapkan.
-- Jalankan seluruh script; setiap SELECT menghasilkan result set terpisah.
-- Tidak mengubah data atau membaca data pribadi.

-- 1. Ketiga tabel, status RLS dan owner.
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced,
       pg_get_userbyid(c.relowner) AS owner
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
  AND c.relname IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY c.relname;

-- 2. Kategori awal. Tidak mengandung data pribadi.
SELECT id, key, name FROM public.website_gallery_categories ORDER BY name;

-- 3. Constraint, termasuk foreign key kategori.
SELECT t.relname AS table_name, con.conname AS constraint_name,
       con.contype AS constraint_type, pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con JOIN pg_class t ON t.oid = con.conrelid
JOIN pg_namespace n ON n.oid = t.relnamespace
WHERE n.nspname = 'public'
  AND t.relname IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY 1, 2;

-- 4. Index yang tersedia.
SELECT tablename, indexname, indexdef FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY tablename, indexname;

-- 5. Policy jika ada; hasil kosong diharapkan untuk migration ini.
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies WHERE schemaname = 'public'
  AND tablename IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY tablename, policyname;

-- 6. Hak efektif tabel dan USAGE schema untuk role aplikasi.
-- Hak tabel saja tidak menjamin akses jika RLS atau hak schema membatasi.
SELECT c.relname AS table_name, r.rolname AS role_name,
       has_schema_privilege(r.oid, n.oid, 'USAGE') AS schema_usage,
       has_table_privilege(r.oid, c.oid, 'SELECT') AS can_select,
       has_table_privilege(r.oid, c.oid, 'INSERT') AS can_insert,
       has_table_privilege(r.oid, c.oid, 'UPDATE') AS can_update,
       has_table_privilege(r.oid, c.oid, 'DELETE') AS can_delete
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
CROSS JOIN pg_roles r
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
  AND c.relname IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
  AND r.rolname IN ('anon', 'authenticated', 'service_role')
ORDER BY 1, 2;

-- 7. Hak efektif pada sequence identity.
SELECT c.relname AS sequence_name, r.rolname AS role_name,
       has_sequence_privilege(r.oid, c.oid, 'USAGE') AS can_use,
       has_sequence_privilege(r.oid, c.oid, 'SELECT') AS can_select,
       has_sequence_privilege(r.oid, c.oid, 'UPDATE') AS can_update
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
CROSS JOIN pg_roles r
WHERE n.nspname = 'public' AND c.relkind = 'S'
  AND c.relname IN ('website_gallery_categories_id_seq', 'website_organization_positions_id_seq', 'website_gallery_items_id_seq')
  AND r.rolname IN ('anon', 'authenticated', 'service_role')
ORDER BY 1, 2;
