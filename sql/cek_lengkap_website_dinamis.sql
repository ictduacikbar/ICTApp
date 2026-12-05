-- Pemeriksaan read-only sebelum merancang migrasi website dinamis.
-- Jalankan seluruh file di Supabase SQL Editor atau DBeaver pada database yang benar.
-- Setiap SELECT menghasilkan result set terpisah; hasil kosong juga penting.
-- Tidak membaca baris data aplikasi dan tidak mengubah database.
-- Tinjau hasil sebelum dibagikan: samarkan secret, kredensial, URL sensitif,
-- atau informasi pribadi yang mungkin tertanam dalam definisi fungsi/policy.

-- 1. Identitas database dan versi PostgreSQL.
SELECT current_database() AS database_name, current_user AS current_role,
       current_setting('server_version') AS postgres_version;

-- 2. Objek dengan nama yang direncanakan atau berkaitan dengan website.
SELECT n.nspname AS schema_name, c.relname AS object_name,
       c.relkind AS object_kind, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS rls_forced,
       pg_get_userbyid(c.relowner) AS owner
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('public', 'private')
  AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
  AND (c.relname ILIKE '%website%' OR c.relname ILIKE '%gallery%'
       OR c.relname ILIKE '%galeri%')
ORDER BY 1, 2;

-- 3. Kolom dan constraint tabel yang kemungkinan menjadi acuan integrasi.
SELECT c.table_schema, c.table_name, c.ordinal_position, c.column_name,
       c.data_type, c.udt_schema, c.udt_name, c.is_nullable, c.column_default
FROM information_schema.columns c
WHERE c.table_schema = 'public'
  AND (c.table_name IN ('profiles', 'devices', 'website_members', 'website_gallery')
       OR c.table_name ILIKE '%website%')
ORDER BY c.table_schema, c.table_name, c.ordinal_position;

SELECT n.nspname AS schema_name, t.relname AS table_name,
       con.conname AS constraint_name, con.contype AS constraint_type,
       pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con
JOIN pg_class t ON t.oid = con.conrelid
JOIN pg_namespace n ON n.oid = t.relnamespace
WHERE n.nspname = 'public'
  AND (t.relname IN ('profiles', 'devices', 'website_members', 'website_gallery')
       OR t.relname ILIKE '%website%')
ORDER BY 1, 2, 3;

-- 4. Fungsi website dan helper autentikasi: signature, owner, konfigurasi,
-- grant eksplisit, serta definisinya. Definisi bisa mengandung nilai sensitif.
SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       pg_get_function_result(p.oid) AS return_type,
       pg_get_userbyid(p.proowner) AS owner,
       p.prosecdef AS security_definer, p.proconfig AS function_settings,
       p.proacl AS explicit_acl, pg_get_functiondef(p.oid) AS definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE p.prokind = 'f'
  AND ((n.nspname = 'private' AND p.proname IN ('me_', 'staff_'))
       OR (n.nspname = 'public' AND p.proname LIKE 'website\_%' ESCAPE '\'))
ORDER BY 1, 2, 3;

-- 5. Hak EXECUTE efektif untuk role aplikasi, termasuk hak melalui PUBLIC.
SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       r.rolname AS role_name,
       has_schema_privilege(r.oid, n.oid, 'USAGE') AS schema_usage,
       has_function_privilege(r.oid, p.oid, 'EXECUTE') AS function_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
CROSS JOIN pg_roles r
WHERE p.prokind = 'f' AND r.rolname IN ('anon', 'authenticated', 'service_role')
  AND ((n.nspname = 'private' AND p.proname IN ('me_', 'staff_'))
       OR (n.nspname = 'public' AND p.proname LIKE 'website\_%' ESCAPE '\'))
ORDER BY 1, 2, 3, 4;

-- 6. Nilai role yang diizinkan jika ditentukan sebagai enum.
SELECT n.nspname AS schema_name, t.typname AS enum_name,
       e.enumsortorder, e.enumlabel
FROM pg_type t
JOIN pg_namespace n ON n.oid = t.typnamespace
JOIN pg_enum e ON e.enumtypid = t.oid
WHERE n.nspname IN ('public', 'private')
  AND (t.typname ILIKE '%role%' OR t.typname IN (
    SELECT c.udt_name FROM information_schema.columns c
    WHERE c.table_schema = 'public' AND c.table_name = 'profiles'
      AND c.column_name = 'role'
  ))
ORDER BY 1, 2, 3;

-- 7. RLS dan policy pada tabel acuan serta tabel website yang mungkin sudah ada.
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced,
       pg_get_userbyid(c.relowner) AS owner
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
  AND (c.relname IN ('profiles', 'devices') OR c.relname ILIKE '%website%')
ORDER BY 1, 2;

SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND (tablename IN ('profiles', 'devices') OR tablename ILIKE '%website%')
ORDER BY schemaname, tablename, policyname;

-- 8. Hak akses tabel efektif; tidak membaca isi tabel.
SELECT n.nspname AS schema_name, c.relname AS table_name, r.rolname AS role_name,
       has_table_privilege(r.oid, c.oid, 'SELECT') AS can_select,
       has_table_privilege(r.oid, c.oid, 'INSERT') AS can_insert,
       has_table_privilege(r.oid, c.oid, 'UPDATE') AS can_update,
       has_table_privilege(r.oid, c.oid, 'DELETE') AS can_delete
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
CROSS JOIN pg_roles r
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
  AND r.rolname IN ('anon', 'authenticated', 'service_role')
  AND (c.relname IN ('profiles', 'devices') OR c.relname ILIKE '%website%')
ORDER BY 1, 2, 3;

-- 9. Ketersediaan schema dan tabel riwayat migrasi. Tidak mengasumsikan
-- bahwa tabel riwayat ada atau membaca isinya jika tidak tersedia.
SELECT n.nspname AS schema_name, c.relname AS object_name, c.relkind AS object_kind
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'supabase_migrations' AND c.relname = 'schema_migrations';
