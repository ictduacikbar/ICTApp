-- DRAFT: review dan uji di database terisolasi; jangan deploy langsung.
-- Prasyarat: 001, public.profiles, private.me_(text), auth.uid(), dan role Supabase.
-- Owner fungsi harus tepercaya, dapat mengakses tabel 001 (RLS aktif) dan helper.
-- Kontrak DRAFT (breaking): semua list menerima p_limit 1..100 (default 50),
-- p_offset >= 0 (default 0), menghasilkan array berurutan; halaman dapat bergeser
-- jika data berubah. NULL atau nilai di luar rentang ditolak.
-- Save: p_id NULL = create dan p_expected_updated_at harus NULL; update perlu
-- p_id positif dan p_expected_updated_at persis dari respons sebelumnya.
-- p_data adalah object penggantian penuh: SEMUA field yang diizinkan wajib hadir,
-- termasuk field opsional dengan nilai JSON null bila ingin dikosongkan.
-- Konflik versi atau ID tidak ditemukan pada update menghasilkan SQLSTATE 40001.
-- Timestamp harus dikirim tanpa kehilangan presisi; penulis lain wajib memperbarui
-- updated_at agar perlindungan optimistic concurrency berlaku.
BEGIN;

-- Model sementara untuk pengujian: owner RPC sama dengan owner tabel.
-- Jangan mengubah owner tabel atau menonaktifkan RLS untuk melewati guard ini.
DO $preflight$
BEGIN
    IF (SELECT count(*) FROM pg_catalog.pg_class c
        JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public'
          AND c.relname IN ('website_gallery_categories', 'website_organization_positions', 'website_gallery_items')
          AND c.relkind = 'r'
          AND pg_catalog.pg_get_userbyid(c.relowner) = current_user
          AND c.relrowsecurity AND NOT c.relforcerowsecurity) <> 3 THEN
        RAISE EXCEPTION 'RPC 002 memerlukan role pemilik ketiga tabel dengan RLS aktif tanpa FORCE';
    END IF;
END;
$preflight$;

CREATE FUNCTION private.website_admin_check_(p_device text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
DECLARE u public.profiles;
BEGIN
    IF auth.uid() IS NULL OR p_device IS NULL OR length(btrim(p_device)) = 0 THEN
        RAISE EXCEPTION 'AUTH' USING ERRCODE = '42501';
    END IF;
    u := private.me_(p_device);
    IF u.id IS DISTINCT FROM auth.uid() OR u.active IS DISTINCT FROM true
       OR u.role IS NULL OR u.role NOT IN ('pelatih', 'pengurus') THEN
        RAISE EXCEPTION 'AUTH' USING ERRCODE = '42501';
    END IF;
END
$fn$;
REVOKE ALL ON FUNCTION private.website_admin_check_(text) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION private.website_page_check_(p_limit integer, p_offset integer)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog
AS $fn$
BEGIN
    IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 OR p_offset IS NULL OR p_offset < 0 THEN
        RAISE EXCEPTION 'Pagination tidak valid' USING ERRCODE = '22023';
    END IF;
END
$fn$;
REVOKE ALL ON FUNCTION private.website_page_check_(integer, integer) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.website_public_positions(p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
BEGIN
    PERFORM private.website_page_check_(p_limit, p_offset);
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'key', p.key, 'group', p."group", 'position_type', p.position_type,
        'names', p.names, 'card_title', p.card_title, 'detail_title', p.detail_title,
        'badge', p.badge, 'quote', p.quote, 'motto', p.motto, 'image_key', p.image_key,
        'image_alt', p.image_alt, 'fallback_icon', p.fallback_icon, 'division_key', p.division_key
    ) ORDER BY CASE p.position_type WHEN 'ketua' THEN 1 WHEN 'wakil' THEN 2
        WHEN 'bendahara' THEN 3 WHEN 'sekretaris' THEN 4 ELSE 5 END, p.key COLLATE "C", p.id), '[]'::jsonb)
    FROM (SELECT * FROM public.website_organization_positions
          WHERE is_published IS TRUE
          ORDER BY CASE position_type WHEN 'ketua' THEN 1 WHEN 'wakil' THEN 2
              WHEN 'bendahara' THEN 3 WHEN 'sekretaris' THEN 4 ELSE 5 END, key COLLATE "C", id
          LIMIT p_limit OFFSET p_offset) p);
END
$fn$;

CREATE FUNCTION public.website_public_gallery(p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
BEGIN
    PERFORM private.website_page_check_(p_limit, p_offset);
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object(
        'id', g.id, 'gallery_date', g.gallery_date, 'category_id', c.id,
        'category_key', c.key, 'category_name', c.name, 'period_text', g.period_text,
        'card_title', g.card_title, 'card_description', g.card_description,
        'detail_title', g.detail_title, 'detail_description', g.detail_description,
        'image_key', g.image_key, 'thumbnail_key', g.thumbnail_key, 'image_alt', g.image_alt,
        'fallback_icon', g.fallback_icon
    ) ORDER BY g.gallery_date DESC, g.created_at DESC, g.id DESC), '[]'::jsonb)
    FROM (SELECT * FROM public.website_gallery_items WHERE is_published IS TRUE
          ORDER BY gallery_date DESC, created_at DESC, id DESC LIMIT p_limit OFFSET p_offset) g
    JOIN public.website_gallery_categories c ON c.id = g.category_id);
END
$fn$;

CREATE FUNCTION public.website_public_categories(p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
BEGIN
    PERFORM private.website_page_check_(p_limit, p_offset);
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'key', c.key, 'name', c.name)
        ORDER BY c.name COLLATE "C", c.id), '[]'::jsonb)
    FROM (SELECT c.* FROM public.website_gallery_categories c
          WHERE EXISTS (SELECT 1 FROM public.website_gallery_items g
                        WHERE g.category_id = c.id AND g.is_published IS TRUE)
          ORDER BY c.name COLLATE "C", c.id LIMIT p_limit OFFSET p_offset) c);
END
$fn$;

-- List hanya menerima tiga nama resource eksplisit, tanpa SQL dinamis.
CREATE FUNCTION public.website_admin_list(p_device text, p_resource text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
DECLARE result jsonb;
BEGIN
    PERFORM private.website_admin_check_(p_device);
    PERFORM private.website_page_check_(p_limit, p_offset);
    CASE p_resource
    WHEN 'categories' THEN
        SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.name COLLATE "C", c.id), '[]'::jsonb)
        INTO result FROM (SELECT id, key, name, created_at, updated_at FROM public.website_gallery_categories ORDER BY name COLLATE "C", id LIMIT p_limit OFFSET p_offset) c;
    WHEN 'positions' THEN
        SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.id), '[]'::jsonb)
        INTO result FROM (SELECT id, key, "group", position_type, names, card_title, detail_title, badge, quote, motto, image_key, image_alt, fallback_icon, division_key, is_published, created_at, updated_at FROM public.website_organization_positions ORDER BY id LIMIT p_limit OFFSET p_offset) p;
    WHEN 'gallery' THEN
        SELECT coalesce(jsonb_agg(to_jsonb(g) ORDER BY g.gallery_date DESC, g.created_at DESC, g.id DESC), '[]'::jsonb)
        INTO result FROM (SELECT id, gallery_date, category_id, period_text, card_title, card_description, detail_title, detail_description, image_key, thumbnail_key, image_alt, fallback_icon, is_published, created_at, updated_at FROM public.website_gallery_items ORDER BY gallery_date DESC, created_at DESC, id DESC LIMIT p_limit OFFSET p_offset) g;
    ELSE RAISE EXCEPTION 'Resource tidak valid' USING ERRCODE = '22023';
    END CASE;
    RETURN result;
END
$fn$;

CREATE FUNCTION public.website_admin_save(p_device text, p_resource text, p_id bigint, p_data jsonb, p_expected_updated_at timestamptz)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
DECLARE
    c public.website_gallery_categories;
    p public.website_organization_positions;
    g public.website_gallery_items;
    result jsonb;
BEGIN
    PERFORM private.website_admin_check_(p_device);
    IF p_id IS NOT NULL AND p_id <= 0 THEN
        RAISE EXCEPTION 'ID tidak valid' USING ERRCODE = '22023';
    END IF;
    IF (p_id IS NULL AND p_expected_updated_at IS NOT NULL)
       OR (p_id IS NOT NULL AND p_expected_updated_at IS NULL) THEN
        RAISE EXCEPTION 'Versi update tidak valid' USING ERRCODE = '22023';
    END IF;
    IF p_data IS NULL OR jsonb_typeof(p_data) <> 'object' THEN
        RAISE EXCEPTION 'Data harus berupa object' USING ERRCODE = '22023';
    END IF;
    CASE p_resource
    WHEN 'categories' THEN
        IF p_data - ARRAY['key','name'] <> '{}'::jsonb OR NOT (p_data ?& ARRAY['key','name']) THEN
            RAISE EXCEPTION 'Field kategori tidak valid' USING ERRCODE = '22023';
        END IF;
        c := jsonb_populate_record(NULL::public.website_gallery_categories, p_data);
        IF p_id IS NULL THEN
            INSERT INTO public.website_gallery_categories (key, name) VALUES (c.key, c.name) RETURNING jsonb_build_object('id', website_gallery_categories.id, 'key', website_gallery_categories.key, 'name', website_gallery_categories.name, 'created_at', website_gallery_categories.created_at, 'updated_at', website_gallery_categories.updated_at) INTO result;
        ELSE
            UPDATE public.website_gallery_categories SET key = c.key, name = c.name, updated_at = greatest(clock_timestamp(), updated_at + interval '1 microsecond')
            WHERE id = p_id AND updated_at = p_expected_updated_at RETURNING jsonb_build_object('id', website_gallery_categories.id, 'key', website_gallery_categories.key, 'name', website_gallery_categories.name, 'created_at', website_gallery_categories.created_at, 'updated_at', website_gallery_categories.updated_at) INTO result;
        END IF;
    WHEN 'positions' THEN
        IF p_data - ARRAY['key','group','position_type','names','card_title','detail_title','badge','quote','motto','image_key','image_alt','fallback_icon','division_key','is_published'] <> '{}'::jsonb
           OR NOT (p_data ?& ARRAY['key','group','position_type','names','card_title','detail_title','badge','quote','motto','image_key','image_alt','fallback_icon','division_key','is_published']) THEN
            RAISE EXCEPTION 'Field posisi tidak valid' USING ERRCODE = '22023';
        END IF;
        p := jsonb_populate_record(NULL::public.website_organization_positions, p_data);
        IF EXISTS (SELECT 1 FROM unnest(p.names) AS n(name) WHERE length(btrim(n.name)) = 0) THEN
            RAISE EXCEPTION 'Nama tidak boleh kosong' USING ERRCODE = '22023';
        END IF;
        IF p_id IS NULL THEN
            INSERT INTO public.website_organization_positions (key, "group", position_type, names, card_title, detail_title, badge, quote, motto, image_key, image_alt, fallback_icon, division_key, is_published)
            VALUES (p.key, p."group", p.position_type, p.names, p.card_title, p.detail_title, p.badge, p.quote, p.motto, p.image_key, p.image_alt, p.fallback_icon, p.division_key, p.is_published)
            RETURNING jsonb_build_object('id', website_organization_positions.id, 'key', website_organization_positions.key, 'group', website_organization_positions."group", 'position_type', website_organization_positions.position_type, 'names', website_organization_positions.names, 'card_title', website_organization_positions.card_title, 'detail_title', website_organization_positions.detail_title, 'badge', website_organization_positions.badge, 'quote', website_organization_positions.quote, 'motto', website_organization_positions.motto, 'image_key', website_organization_positions.image_key, 'image_alt', website_organization_positions.image_alt, 'fallback_icon', website_organization_positions.fallback_icon, 'division_key', website_organization_positions.division_key, 'is_published', website_organization_positions.is_published, 'created_at', website_organization_positions.created_at, 'updated_at', website_organization_positions.updated_at) INTO result;
        ELSE
            UPDATE public.website_organization_positions SET key=p.key, "group"=p."group", position_type=p.position_type, names=p.names, card_title=p.card_title, detail_title=p.detail_title, badge=p.badge, quote=p.quote, motto=p.motto, image_key=p.image_key, image_alt=p.image_alt, fallback_icon=p.fallback_icon, division_key=p.division_key, is_published=p.is_published, updated_at=greatest(clock_timestamp(), updated_at + interval '1 microsecond')
            WHERE id=p_id AND updated_at=p_expected_updated_at RETURNING jsonb_build_object('id', website_organization_positions.id, 'key', website_organization_positions.key, 'group', website_organization_positions."group", 'position_type', website_organization_positions.position_type, 'names', website_organization_positions.names, 'card_title', website_organization_positions.card_title, 'detail_title', website_organization_positions.detail_title, 'badge', website_organization_positions.badge, 'quote', website_organization_positions.quote, 'motto', website_organization_positions.motto, 'image_key', website_organization_positions.image_key, 'image_alt', website_organization_positions.image_alt, 'fallback_icon', website_organization_positions.fallback_icon, 'division_key', website_organization_positions.division_key, 'is_published', website_organization_positions.is_published, 'created_at', website_organization_positions.created_at, 'updated_at', website_organization_positions.updated_at) INTO result;
        END IF;
    WHEN 'gallery' THEN
        IF p_data - ARRAY['gallery_date','category_id','period_text','card_title','card_description','detail_title','detail_description','image_key','thumbnail_key','image_alt','fallback_icon','is_published'] <> '{}'::jsonb
           OR NOT (p_data ?& ARRAY['gallery_date','category_id','period_text','card_title','card_description','detail_title','detail_description','image_key','thumbnail_key','image_alt','fallback_icon','is_published']) THEN
            RAISE EXCEPTION 'Field galeri tidak valid' USING ERRCODE = '22023';
        END IF;
        g := jsonb_populate_record(NULL::public.website_gallery_items, p_data);
        IF p_id IS NULL THEN
            INSERT INTO public.website_gallery_items (gallery_date, category_id, period_text, card_title, card_description, detail_title, detail_description, image_key, thumbnail_key, image_alt, fallback_icon, is_published)
            VALUES (g.gallery_date, g.category_id, g.period_text, g.card_title, g.card_description, g.detail_title, g.detail_description, g.image_key, g.thumbnail_key, g.image_alt, g.fallback_icon, g.is_published)
            RETURNING jsonb_build_object('id', website_gallery_items.id, 'gallery_date', website_gallery_items.gallery_date, 'category_id', website_gallery_items.category_id, 'period_text', website_gallery_items.period_text, 'card_title', website_gallery_items.card_title, 'card_description', website_gallery_items.card_description, 'detail_title', website_gallery_items.detail_title, 'detail_description', website_gallery_items.detail_description, 'image_key', website_gallery_items.image_key, 'thumbnail_key', website_gallery_items.thumbnail_key, 'image_alt', website_gallery_items.image_alt, 'fallback_icon', website_gallery_items.fallback_icon, 'is_published', website_gallery_items.is_published, 'created_at', website_gallery_items.created_at, 'updated_at', website_gallery_items.updated_at) INTO result;
        ELSE
            UPDATE public.website_gallery_items SET gallery_date=g.gallery_date, category_id=g.category_id, period_text=g.period_text, card_title=g.card_title, card_description=g.card_description, detail_title=g.detail_title, detail_description=g.detail_description, image_key=g.image_key, thumbnail_key=g.thumbnail_key, image_alt=g.image_alt, fallback_icon=g.fallback_icon, is_published=g.is_published, updated_at=greatest(clock_timestamp(), updated_at + interval '1 microsecond')
            WHERE id=p_id AND updated_at=p_expected_updated_at RETURNING jsonb_build_object('id', website_gallery_items.id, 'gallery_date', website_gallery_items.gallery_date, 'category_id', website_gallery_items.category_id, 'period_text', website_gallery_items.period_text, 'card_title', website_gallery_items.card_title, 'card_description', website_gallery_items.card_description, 'detail_title', website_gallery_items.detail_title, 'detail_description', website_gallery_items.detail_description, 'image_key', website_gallery_items.image_key, 'thumbnail_key', website_gallery_items.thumbnail_key, 'image_alt', website_gallery_items.image_alt, 'fallback_icon', website_gallery_items.fallback_icon, 'is_published', website_gallery_items.is_published, 'created_at', website_gallery_items.created_at, 'updated_at', website_gallery_items.updated_at) INTO result;
        END IF;
    ELSE RAISE EXCEPTION 'Resource tidak valid' USING ERRCODE = '22023';
    END CASE;
    IF result IS NULL THEN RAISE EXCEPTION 'Konflik versi atau data tidak ditemukan' USING ERRCODE = '40001'; END IF;
    RETURN result;
END
$fn$;

-- Hanya metadata yang dihapus; versi wajib cocok dan objek R2 tidak dihapus.
CREATE FUNCTION public.website_admin_delete(p_device text, p_resource text, p_id bigint, p_expected_updated_at timestamptz)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $fn$
BEGIN
    PERFORM private.website_admin_check_(p_device);
    IF p_id IS NULL OR p_id <= 0 OR p_expected_updated_at IS NULL THEN
        RAISE EXCEPTION 'ID atau versi tidak valid' USING ERRCODE = '22023';
    END IF;
    CASE p_resource
    WHEN 'categories' THEN DELETE FROM public.website_gallery_categories WHERE id = p_id AND updated_at = p_expected_updated_at;
    WHEN 'positions' THEN DELETE FROM public.website_organization_positions WHERE id = p_id AND updated_at = p_expected_updated_at;
    WHEN 'gallery' THEN DELETE FROM public.website_gallery_items WHERE id = p_id AND updated_at = p_expected_updated_at;
    ELSE RAISE EXCEPTION 'Resource tidak valid' USING ERRCODE = '22023';
    END CASE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Konflik versi atau data tidak ditemukan' USING ERRCODE = '40001'; END IF;
END
$fn$;

REVOKE ALL ON FUNCTION public.website_public_positions(integer, integer), public.website_public_gallery(integer, integer), public.website_public_categories(integer, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.website_admin_list(text, text, integer, integer), public.website_admin_save(text, text, bigint, jsonb, timestamptz), public.website_admin_delete(text, text, bigint, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.website_public_positions(integer, integer), public.website_public_gallery(integer, integer), public.website_public_categories(integer, integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.website_admin_list(text, text, integer, integer), public.website_admin_save(text, text, bigint, jsonb, timestamptz), public.website_admin_delete(text, text, bigint, timestamptz) TO authenticated;
COMMIT;
