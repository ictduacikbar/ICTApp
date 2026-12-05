-- Pemeriksaan read-only objek database untuk persiapan website dinamis.
-- Tidak membaca data anggota atau mengubah database.

SELECT
  'table' AS object_type,
  n.nspname AS schema_name,
  c.relname AS object_name,
  CASE c.relkind
    WHEN 'r' THEN 'table'
    WHEN 'p' THEN 'partitioned table'
    WHEN 'v' THEN 'view'
    WHEN 'm' THEN 'materialized view'
  END AS details
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('website_members', 'website_gallery')
  AND c.relkind IN ('r', 'p', 'v', 'm')

UNION ALL

SELECT
  'function' AS object_type,
  n.nspname AS schema_name,
  p.proname AS object_name,
  pg_get_function_identity_arguments(p.oid) AS details
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
WHERE
  (
    n.nspname = 'public'
    AND p.proname LIKE 'website\_%' ESCAPE '\'
  )
  OR
  (
    n.nspname = 'private'
    AND p.proname IN ('me_', 'staff_')
  )

ORDER BY object_type, schema_name, object_name, details;
