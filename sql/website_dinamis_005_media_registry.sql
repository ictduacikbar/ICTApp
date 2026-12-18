-- DRAFT BELUM DIUJI: JANGAN JALANKAN ATAU DEPLOY, TERMASUK DI PRODUKSI.
-- EXPERIMENTAL: untuk review dan database uji terisolasi setelah disetujui; bukan otorisasi cleanup R2.
-- CHECK object_key di bawah BELUM cocok dengan prefix produksi; harus diperbaiki dan diuji.
-- 004 sudah dipakai. Prasyarat: owner tepercaya memiliki kedua tabel, schema
-- private dan role Supabase; audit semua privilege, trigger dan consumer dahulu.
-- Tahap ini sengaja TIDAK menyediakan reservasi, upload, kandidat atau claim.
-- Legacy tidak diadopsi. Jangan hapus objek berdasarkan tabel ini.
BEGIN;

DO $preflight$
BEGIN
  IF (SELECT count(*) FROM pg_catalog.pg_class c
      JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname IN
        ('website_organization_positions', 'website_gallery_items')
        AND c.relkind = 'r' AND pg_catalog.pg_get_userbyid(c.relowner) = current_user
        AND c.relrowsecurity AND NOT c.relforcerowsecurity) <> 2 THEN
    RAISE EXCEPTION '005 membutuhkan owner kedua tabel dengan RLS aktif tanpa FORCE';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
    RAISE EXCEPTION 'role service_role tidak tersedia';
  END IF;
END
$preflight$;

-- Registry privat hanya menyimpan metadata hasil verifikasi backend. Belum ada
-- fungsi mutasi publik; backend/prosedur upload/claim tidak diaktifkan migrasi ini.
CREATE TABLE private.website_media_registry_005 (
  object_key text PRIMARY KEY CHECK (object_key ~ '^website/(organization|gallery)/[a-zA-Z0-9_-]+([.][a-zA-Z0-9]+)?$' AND length(object_key) <= 512),
  owner_id uuid NOT NULL,
  status text NOT NULL CHECK (status IN ('pending','ready','failed','deleting','deleted')),
  byte_size bigint CHECK (byte_size >= 0),
  reserved_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  confirmed_at timestamptz,
  unused_since timestamptz,
  claim_id uuid,
  claimed_at timestamptz,
  CHECK (status <> 'ready' OR confirmed_at IS NOT NULL),
  CHECK (status <> 'ready' OR (byte_size IS NOT NULL AND confirmed_at >= reserved_at)),
  CHECK (status <> 'deleting' OR (claim_id IS NOT NULL AND claimed_at IS NOT NULL AND confirmed_at IS NOT NULL)),
  CHECK (status <> 'deleted' OR claim_id IS NOT NULL)
);
ALTER TABLE private.website_media_registry_005 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.website_media_registry_005 FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON TABLE private.website_media_registry_005 IS 'Belum aktif: tidak ada candidate, claim, upload atau worker otorisasi.';

-- Audit tidak boleh memuat token, device, credential atau body response.
CREATE TABLE private.website_media_audit_005 (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  object_key text,
  actor_id uuid,
  claim_id uuid,
  action text NOT NULL CHECK (action IN ('reserve','confirm','fail','claim','delete','tombstone','reconcile','rollback')),
  result text NOT NULL CHECK (result IN ('success','failure','unknown')),
  recorded_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
ALTER TABLE private.website_media_audit_005 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.website_media_audit_005 FROM PUBLIC, anon, authenticated, service_role;

-- Permanent denylist, bukan bukti kepemilikan atau izin delete.
CREATE TABLE private.website_media_tombstones_005 (
  object_key text PRIMARY KEY CHECK (length(object_key) BETWEEN 1 AND 512),
  recorded_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  actor_id uuid NOT NULL,
  reason text NOT NULL CHECK (reason IN ('deleted', 'unsafe'))
);
ALTER TABLE private.website_media_tombstones_005 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.website_media_tombstones_005 FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.website_media_lock_005() RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog AS $fn$
BEGIN
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'media guard requires READ COMMITTED' USING ERRCODE = '25001';
  END IF;
  PERFORM pg_advisory_xact_lock(1464682037, 5);
END
$fn$;

CREATE FUNCTION private.website_media_statement_005() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $fn$
BEGIN
  PERFORM private.website_media_lock_005();
  RETURN NULL;
END
$fn$;

CREATE FUNCTION private.website_media_guard_005() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $fn$
BEGIN
  IF TG_TABLE_NAME = 'website_gallery_items' THEN
    IF EXISTS (SELECT 1 FROM private.website_media_tombstones_005 t
               WHERE t.object_key = NEW.image_key OR t.object_key = NEW.thumbnail_key) THEN
      RAISE EXCEPTION 'media key ditombstone' USING ERRCODE = '23514';
    END IF;
  ELSE
    IF EXISTS (SELECT 1 FROM private.website_media_tombstones_005 t
               WHERE t.object_key = NEW.image_key) THEN
      RAISE EXCEPTION 'media key ditombstone' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NULL;
END
$fn$;

CREATE FUNCTION private.website_media_no_truncate_005() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $fn$
BEGIN
  RAISE EXCEPTION 'TRUNCATE media content dilarang';
END
$fn$;

CREATE TRIGGER website_media_lock_005 BEFORE INSERT OR UPDATE OR DELETE
ON public.website_organization_positions FOR EACH STATEMENT EXECUTE FUNCTION private.website_media_statement_005();
CREATE TRIGGER website_media_lock_005 BEFORE INSERT OR UPDATE OR DELETE
ON public.website_gallery_items FOR EACH STATEMENT EXECUTE FUNCTION private.website_media_statement_005();
CREATE TRIGGER website_media_guard_005 AFTER INSERT OR UPDATE
ON public.website_organization_positions FOR EACH ROW EXECUTE FUNCTION private.website_media_guard_005();
CREATE TRIGGER website_media_guard_005 AFTER INSERT OR UPDATE
ON public.website_gallery_items FOR EACH ROW EXECUTE FUNCTION private.website_media_guard_005();
CREATE TRIGGER website_media_no_truncate_005 BEFORE TRUNCATE
ON public.website_organization_positions FOR EACH STATEMENT EXECUTE FUNCTION private.website_media_no_truncate_005();
CREATE TRIGGER website_media_no_truncate_005 BEFORE TRUNCATE
ON public.website_gallery_items FOR EACH STATEMENT EXECUTE FUNCTION private.website_media_no_truncate_005();
ALTER TABLE public.website_organization_positions ENABLE ALWAYS TRIGGER website_media_lock_005;
ALTER TABLE public.website_organization_positions ENABLE ALWAYS TRIGGER website_media_guard_005;
ALTER TABLE public.website_organization_positions ENABLE ALWAYS TRIGGER website_media_no_truncate_005;
ALTER TABLE public.website_gallery_items ENABLE ALWAYS TRIGGER website_media_lock_005;
ALTER TABLE public.website_gallery_items ENABLE ALWAYS TRIGGER website_media_guard_005;
ALTER TABLE public.website_gallery_items ENABLE ALWAYS TRIGGER website_media_no_truncate_005;

-- Service backend saja: tandai key yang sudah dihapus/berbahaya setelah
-- verifikasi out-of-band. Ini BUKAN claim dan tidak menghapus objek. Actor
-- harus diverifikasi oleh backend; service_role dapat memalsukan parameter.
CREATE FUNCTION public.website_media_tombstone_005(p_key text, p_actor uuid, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $fn$
BEGIN
  IF p_key IS NULL OR length(p_key) NOT BETWEEN 1 AND 512 OR p_actor IS NULL
     OR p_reason IS NULL OR p_reason NOT IN ('deleted', 'unsafe') THEN
    RAISE EXCEPTION 'parameter tombstone tidak valid' USING ERRCODE = '22023';
  END IF;
  PERFORM private.website_media_lock_005();
  IF EXISTS (SELECT 1 FROM public.website_organization_positions WHERE image_key = p_key)
     OR EXISTS (SELECT 1 FROM public.website_gallery_items WHERE image_key = p_key OR thumbnail_key = p_key) THEN
    RAISE EXCEPTION 'media masih direferensikan' USING ERRCODE = '23514';
  END IF;
  INSERT INTO private.website_media_tombstones_005 (object_key, actor_id, reason)
  VALUES (p_key, p_actor, p_reason) ON CONFLICT (object_key) DO NOTHING;
  IF FOUND THEN
    INSERT INTO private.website_media_audit_005 (object_key, actor_id, action, result)
    VALUES (p_key, p_actor, 'tombstone', 'success');
  END IF;
END
$fn$;
REVOKE ALL ON FUNCTION private.website_media_lock_005(), private.website_media_statement_005(),
  private.website_media_guard_005(), private.website_media_no_truncate_005(),
  public.website_media_tombstone_005(text, uuid, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.website_media_tombstone_005(text, uuid, text) TO service_role;
REVOKE TRUNCATE ON public.website_organization_positions, public.website_gallery_items FROM PUBLIC, anon, authenticated, service_role;
COMMIT;
