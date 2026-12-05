-- Read-only: inventaris sebelum migration RPC website. Hasil per SELECT terpisah.
-- Tinjau dan samarkan kredensial atau informasi sensitif pada definisi sebelum berbagi.

-- Fungsi website yang sudah ada: identifikasi konflik nama dan overload.
SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       pg_get_function_result(p.oid) AS result_type,
       pg_get_userbyid(p.proowner) AS owner, p.prosecdef, p.proconfig, p.proacl
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public', 'private') AND p.proname LIKE 'website\_%' ESCAPE '\'
ORDER BY 1, 2, 3;

-- Definisi helper yang dipakai, termasuk signature dan owner aktual.
SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       pg_get_function_result(p.oid) AS result_type,
       pg_get_userbyid(p.proowner) AS owner, p.prosecdef, p.proconfig, p.proacl,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'private' AND p.proname IN ('me_', 'staff_') AND p.prokind = 'f'
ORDER BY 1, 2, 3;

-- Hak CREATE pada schema public: penting untuk search_path dan pembuatan fungsi.
SELECT r.rolname, has_schema_privilege(r.oid, n.oid, 'USAGE') AS can_use,
       has_schema_privilege(r.oid, n.oid, 'CREATE') AS can_create
FROM pg_roles r CROSS JOIN pg_namespace n
WHERE n.nspname = 'public' AND r.rolname IN ('anon', 'authenticated', 'service_role')
ORDER BY r.rolname;

-- Cek data kolom dan RLS tanpa membaca isi tabel.
SELECT c.table_name, c.ordinal_position, c.column_name, c.data_type, c.is_nullable, c.column_default
FROM information_schema.columns c
WHERE c.table_schema = 'public' AND c.table_name IN
  ('profiles', 'website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY c.table_name, c.ordinal_position;

SELECT n.nspname, c.relname, pg_get_userbyid(c.relowner) AS owner,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname IN
  ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
ORDER BY c.relname;
