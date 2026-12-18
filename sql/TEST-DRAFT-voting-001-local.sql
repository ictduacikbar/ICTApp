-- USANG: signature voting_cast berubah; skrip ini belum diselaraskan, JANGAN JALANKAN.
-- HANYA UNTUK DATABASE LOKAL DISPOSABLE KOSONG. JANGAN UNTUK PRODUKSI.
-- Skrip ini membuat role, schema, fungsi, dan tabel serta melakukan COMMIT melalui draft.
-- Jangan gunakan pada database berisi data, termasuk Supabase lokal yang ingin dipertahankan.
-- Buat database kosong khusus tes, lalu dari direktori sql jalankan:
--   psql -X -v ON_ERROR_STOP=1 -d NAMA_DATABASE_DISPOSABLE -f TEST-DRAFT-voting-001-local.sql
-- Gunakan koneksi lokal sebagai superuser PostgreSQL; hapus database tes setelahnya.
-- Role adalah objek level cluster: gunakan cluster lokal disposable yang terisolasi.
-- Harness ini bukan pengganti pengujian terhadap auth/private.me_ Supabase sebenarnya.
\set ON_ERROR_STOP on

DO $$ BEGIN
 IF current_database() !~ '^voting_test_disposable_' THEN
  RAISE EXCEPTION 'Nama database harus diawali voting_test_disposable_';
 END IF;
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated')) THEN
  RAISE EXCEPTION 'Role anon/authenticated sudah ada; gunakan cluster disposable kosong';
 END IF;
 IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname IN ('auth','private'))
    OR to_regclass('public.profiles') IS NOT NULL THEN
  RAISE EXCEPTION 'Fixture sudah ada; gunakan database disposable kosong';
 END IF;
END $$;

CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA auth;
CREATE SCHEMA private;
CREATE TABLE public.profiles (id uuid PRIMARY KEY, active boolean, role text, nama text);
INSERT INTO public.profiles VALUES
 ('00000000-0000-0000-0000-000000000001',true,'pengurus','Manajer Sintetis'),
 ('00000000-0000-0000-0000-000000000002',true,'peserta','Pemilih Sintetis A'),
 ('00000000-0000-0000-0000-000000000003',true,'peserta','Pemilih Sintetis B'),
 ('00000000-0000-0000-0000-000000000004',false,'peserta','Tidak Aktif'),
 ('00000000-0000-0000-0000-000000000005',true,'lain','Role Tidak Sah');
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub', true),'')::uuid
$$;
CREATE FUNCTION private.me_(device text) RETURNS public.profiles LANGUAGE plpgsql STABLE AS $$
DECLARE p public.profiles;
BEGIN
 IF device <> 'device-test' THEN RAISE EXCEPTION 'AUTH' USING ERRCODE='42501'; END IF;
 SELECT * INTO p FROM public.profiles WHERE id=auth.uid();
 RETURN p;
END $$;

-- \ir resolves relative to this file, not the current working directory.
\ir DRAFT-voting-001.sql

-- Helpers run as invoker, so denied operations are tested under the selected role.
CREATE SCHEMA voting_test;
GRANT USAGE ON SCHEMA voting_test TO anon, authenticated;
CREATE FUNCTION voting_test.ok(condition boolean, description text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 IF condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', description; END IF;
 RAISE NOTICE 'PASS: %', description;
END $$;
CREATE FUNCTION voting_test.raises(command text, expected_state text, description text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE actual text;
BEGIN
 BEGIN
  EXECUTE command;
 EXCEPTION WHEN OTHERS THEN
  GET STACKED DIAGNOSTICS actual = RETURNED_SQLSTATE;
  IF actual <> expected_state THEN
   RAISE EXCEPTION 'FAIL: % (expected %, got %)', description, expected_state, actual;
  END IF;
  RAISE NOTICE 'PASS: %', description;
  RETURN;
 END;
 RAISE EXCEPTION 'FAIL: % (no exception)', description;
END $$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
SELECT public.voting_save('device-test',NULL,' Pertanyaan ',ARRAY[' A ',' B '],
 clock_timestamp()-interval '1 hour',clock_timestamp()+interval '1 day',1,'rahasia',false) AS secret_id \gset
SELECT public.voting_save('device-test',NULL,'Bernama',ARRAY['A','B'],
 clock_timestamp()-interval '1 hour',clock_timestamp()+interval '1 day',1,'bernama',false) AS named_id \gset
SELECT public.voting_save('device-test',NULL,'Live',ARRAY['A','B'],
 clock_timestamp()-interval '1 hour',clock_timestamp()+interval '1 day',1,'bernama',true) AS live_id \gset
SELECT public.voting_save('device-test',NULL,'Terjadwal',ARRAY['A','B'],
 clock_timestamp()+interval '1 day',clock_timestamp()+interval '2 days',1,'rahasia',false) AS future_id \gset
SELECT (public.voting_detail('device-test',:secret_id)->'options'->0->>'id')::bigint AS option_a,
       (public.voting_detail('device-test',:secret_id)->'options'->1->>'id')::bigint AS option_b \gset
SELECT (public.voting_detail('device-test',:named_id)->'options'->0->>'id')::bigint AS named_option \gset
SELECT (public.voting_detail('device-test',:live_id)->'options'->0->>'id')::bigint AS live_option \gset
SELECT voting_test.ok(public.voting_detail('device-test',:secret_id)->>'question'='Pertanyaan','create trims question');
SELECT voting_test.raises($q$SELECT public.voting_save('device-test',NULL,'X',ARRAY['A',' A '],clock_timestamp(),clock_timestamp()+interval '1 day',1,'rahasia',false)$q$,'22023','duplicate options rejected');
SELECT voting_test.raises($q$SELECT public.voting_save('device-test',NULL,'X',ARRAY['A','B'],clock_timestamp(),clock_timestamp()+interval '1 day',3,'rahasia',false)$q$,'22023','invalid max choices rejected');
SELECT voting_test.raises(format('SELECT public.voting_cast(%L,%s,ARRAY[%s]::bigint[])','device-test',:future_id,:option_a),'22023','scheduled poll cannot be cast');
SELECT voting_test.raises(format('SELECT public.voting_named_ballots(%L,%s)','device-test',:named_id),'22023','named results hidden before close');
SELECT voting_test.raises(format('SELECT public.voting_named_ballots(%L,%s)','device-test',:secret_id),'22023','secret ballots unavailable to manager');

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT voting_test.raises($q$SELECT public.voting_save('device-test',NULL,'X',ARRAY['A','B'],clock_timestamp(),clock_timestamp()+interval '1 day',1,'rahasia',false)$q$,'42501','participant cannot create');
SELECT voting_test.raises('SELECT * FROM public.voting_ballots','42501','direct ballot read denied');
SELECT voting_test.raises('SELECT * FROM public.voting_selections','42501','direct selection read denied');
SELECT voting_test.raises('SELECT * FROM public.voting_polls','42501','direct poll read denied');
SELECT voting_test.raises('DELETE FROM public.voting_options','42501','direct option mutation denied');
SELECT voting_test.raises(format('SELECT public.voting_cast(%L,%s,ARRAY[%s,%s]::bigint[])','device-test',:secret_id,:option_a,:option_a),'22023','duplicate choices rejected');
SELECT voting_test.raises(format('SELECT public.voting_cast(%L,%s,ARRAY[%s]::bigint[])','device-test',:secret_id,:named_option),'22023','foreign poll option rejected');
SELECT public.voting_cast('device-test',:secret_id,ARRAY[:option_a]::bigint[]);
SELECT public.voting_cast('device-test',:secret_id,ARRAY[:option_b]::bigint[]);
SELECT public.voting_cast('device-test',:named_id,ARRAY[:named_option]::bigint[]);
SELECT public.voting_cast('device-test',:live_id,ARRAY[:live_option]::bigint[]);
SELECT voting_test.ok(public.voting_detail('device-test',:secret_id)->'my_options'=jsonb_build_array(:option_b),'recast replaces own selection');
SELECT voting_test.ok(public.voting_detail('device-test',:secret_id)->'options'->0->'count'='null'::jsonb,'secret counts hidden while open');
SELECT voting_test.ok((public.voting_detail('device-test',:live_id)->'options'->0->>'count')::int=1,'live count visible');
SELECT voting_test.raises(format('SELECT public.voting_named_ballots(%L,%s)','device-test',:live_id),'42501','participant cannot read named ballots');
SELECT voting_test.raises(format('SELECT public.voting_close(%L,%s)','device-test',:secret_id),'42501','participant cannot close');

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT voting_test.ok(public.voting_detail('device-test',:secret_id)->'my_options'='[]'::jsonb,'another voter cannot see selection in detail');
SELECT voting_test.ok(position('00000000-0000-0000-0000-000000000002' in public.voting_detail('device-test',:secret_id)::text)=0,'detail omits other voter identity');
SELECT voting_test.ok(position('00000000-0000-0000-0000-000000000002' in public.voting_list('device-test')::text)=0,'list omits voter identity');
SELECT voting_test.raises(format('SELECT public.voting_cast(%L,%s,ARRAY[%s]::bigint[])','wrong-device',:secret_id,:option_a),'42501','invalid device denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT voting_test.raises($q$SELECT public.voting_list('device-test')$q$,'42501','inactive user denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT voting_test.raises($q$SELECT public.voting_list('device-test')$q$,'42501','unsupported role denied');
SELECT set_config('request.jwt.claim.sub','',false);
SELECT voting_test.raises($q$SELECT public.voting_list('device-test')$q$,'42501','missing JWT denied');

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
SELECT voting_test.ok(jsonb_array_length(public.voting_named_ballots('device-test',:live_id))=1,'manager can see live named ballots');
SELECT voting_test.raises(format('SELECT public.voting_save(%L,%s,%L,ARRAY[%L,%L],clock_timestamp(),clock_timestamp()+interval %L,1,%L,false)','device-test',:secret_id,'changed','A','B','1 day','rahasia'),'22023','edit after first vote denied');
SELECT voting_test.raises(format('SELECT public.voting_delete(%L,%s,false)','device-test',:secret_id),'22023','delete with votes needs confirmation');
SELECT public.voting_close('device-test',:secret_id);
SELECT voting_test.ok((public.voting_detail('device-test',:secret_id)->'options'->1->>'count')::int=1,'closed aggregate counts replacement only');
SELECT voting_test.raises(format('SELECT public.voting_named_ballots(%L,%s)','device-test',:secret_id),'22023','secret named ballots remain unavailable after close');
SELECT voting_test.raises(format('SELECT public.voting_cast(%L,%s,ARRAY[%s]::bigint[])','device-test',:secret_id,:option_a),'22023','closed poll cannot be cast');
SELECT public.voting_close('device-test',:named_id);
SELECT voting_test.ok(public.voting_named_ballots('device-test',:named_id)->0->>'voter_id'='00000000-0000-0000-0000-000000000002','closed named ballot identifies voter to manager');
SELECT public.voting_delete('device-test',:secret_id,true);
SELECT voting_test.raises(format('SELECT public.voting_detail(%L,%s)','device-test',:secret_id),'22023','confirmed delete removes poll');
RESET ROLE;
SET ROLE anon;
SELECT voting_test.raises($q$SELECT public.voting_list('device-test')$q$,'42501','anon RPC denied');
RESET ROLE;
-- Inspect notices; a failure aborts psql. Drop the disposable database and cluster afterwards.
