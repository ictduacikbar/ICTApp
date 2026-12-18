-- DRAFT BELUM DIUJI: JANGAN JALANKAN DI PRODUKSI.
-- Hanya database lokal/disposable yang sudah berisi 001 dan 005 setelah review.
-- Jalankan sebagai role yang memiliki kedua tabel (owner, bukan superuser cloud).
-- psql -v ON_ERROR_STOP=1 -f file ini. Semua perubahan di-ROLLBACK di akhir.
-- Uji race dua koneksi penuh dijelaskan di komentar akhir; butuh dblink eksternal
-- atau dua sesi psql dan TIDAK dijalankan otomatis di sini.
\pset pager off
BEGIN;
SET LOCAL lock_timeout = '2s';
SET LOCAL statement_timeout = '10s';

DO $test$
DECLARE
  k1 text := 'website/gallery/test005a';
  k2 text := 'website/gallery/test005b';
  actor uuid := '00000000-0000-0000-0000-000000005005';
  n bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.website_gallery_items WHERE image_key IN (k1,k2))
     OR EXISTS (SELECT 1 FROM private.website_media_tombstones_005 WHERE object_key IN (k1,k2)) THEN
    RAISE EXCEPTION 'database uji tidak bersih untuk fixture 005';
  END IF;

  -- 1) Guard menolak key tombstone pada INSERT.
  INSERT INTO private.website_media_tombstones_005 (object_key, actor_id, reason)
  VALUES (k2, actor, 'deleted');
  BEGIN
    INSERT INTO public.website_organization_positions (key,"group",position_type,names,card_title,detail_title,image_key)
    VALUES ('test005a','inti','ketua',ARRAY['test'],'test','test',k2);
    RAISE EXCEPTION 'tombstone tidak menolak insert';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  -- 2) Guard bertahan terhadap session_replication_role = replica (ALWAYS trigger).
  IF (SELECT rolsuper FROM pg_catalog.pg_roles WHERE rolname = current_user) THEN
    SET LOCAL session_replication_role = replica;
    BEGIN
      INSERT INTO public.website_organization_positions (key,"group",position_type,names,card_title,detail_title,image_key)
      VALUES ('test005b','inti','ketua',ARRAY['test'],'test','test',k2);
      RAISE EXCEPTION 'replica bypass tidak tertutup';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    RESET session_replication_role;
  ELSE
    RAISE NOTICE 'SKIP replica: butuh superuser';
  END IF;

  -- 3) RPC tombstone menolak key yang masih direferensikan.
  INSERT INTO public.website_organization_positions (key,"group",position_type,names,card_title,detail_title,image_key)
  VALUES ('test005c','inti','ketua',ARRAY['test'],'test','test',k1);
  BEGIN
    PERFORM public.website_media_tombstone_005(k1, actor, 'deleted');
    RAISE EXCEPTION 'tombstone key rujukan tidak ditolak';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  SELECT count(*) INTO n FROM private.website_media_tombstones_005 WHERE object_key = k1;
  IF n <> 0 THEN RAISE EXCEPTION 'tombstone rujukan tersimpan'; END IF;

  -- 4) Key tidak rujukan dapat ditombstone idempoten; update referensi ke key itu ditolak.
  DELETE FROM public.website_organization_positions WHERE key = 'test005c';
  PERFORM public.website_media_tombstone_005(k1, actor, 'deleted');
  PERFORM public.website_media_tombstone_005(k1, actor, 'deleted');
  INSERT INTO public.website_organization_positions (key,"group",position_type,names,card_title,detail_title)
  VALUES ('test005c','inti','ketua',ARRAY['test'],'test','test');
  SELECT count(*) INTO n FROM private.website_media_tombstones_005 WHERE object_key = k1;
  IF n <> 1 THEN RAISE EXCEPTION 'tombstone tidak idempoten'; END IF;
  BEGIN
    UPDATE public.website_organization_positions SET image_key = k2 WHERE key = 'test005c';
    RAISE EXCEPTION 'update ke key tombstone tidak ditolak';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  -- 5) Privilege: registry/audit/tombstone tidak terbaca role standar.
  IF has_table_privilege('service_role','private.website_media_registry_005','SELECT')
     OR has_table_privilege('service_role','private.website_media_audit_005','SELECT')
     OR has_table_privilege('service_role','private.website_media_tombstones_005','SELECT')
     OR has_table_privilege('authenticated','private.website_media_registry_005','SELECT') THEN
    RAISE EXCEPTION 'privilege registry/audit/tombstone bocor';
  END IF;

  -- 6) Rollback safety: meniru guard rollback harus menolak bila ada deleting.
  INSERT INTO private.website_media_registry_005 (object_key, owner_id, status, byte_size,
    confirmed_at, unused_since, claim_id, claimed_at)
  VALUES ('website/gallery/test005d', actor, 'deleting', 1, now(), now(), '00000000-0000-0000-0000-000000005006', now());
  IF NOT EXISTS (SELECT 1 FROM private.website_media_registry_005 WHERE status = 'deleting') THEN
    RAISE EXCEPTION 'fixture deleting gagal';
  END IF;
  DELETE FROM private.website_media_registry_005;

  RAISE NOTICE '005 smoke test PASS';
END
$test$;
ROLLBACK;

-- Uji race dua koneksi (manual, wajib sebelum produksi): sesi A BEGIN lalu panggil
-- website_media_tombstone_005 untuk key X (mengambil advisory lock); sesi B BEGIN
-- dan INSERT referensi key X (harus menunggu, karena lock statement-trigger sama);
-- COMMIT A; B harus ditolak oleh trigger. Pada urutan sebaliknya, bila B
-- commit lebih dulu maka A ditolak karena
-- referensi ada. Tidak boleh ada hasil "keduanya berhasil".
