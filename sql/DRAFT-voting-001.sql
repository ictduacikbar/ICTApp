-- DRAFT BELUM DIUJI. Review dan uji terisolasi; jangan deploy.
-- Jalankan sebagai owner tepercaya tabel/fungsi yang dapat memakai private.me_.
-- Rahasia, bukan anonim: operator DB dan backup dapat menghubungkan pemilih/pilihan.
BEGIN;
CREATE TABLE public.voting_polls (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 question text NOT NULL CHECK (length(btrim(question)) BETWEEN 1 AND 500),
 starts_at timestamptz NOT NULL, ends_at timestamptz NOT NULL,
 max_choices integer NOT NULL CHECK (max_choices BETWEEN 1 AND 20),
 results_live boolean NOT NULL DEFAULT false,
 privacy_mode text NOT NULL CHECK (privacy_mode IN ('bernama','rahasia')),
 closed_at timestamptz, has_votes boolean NOT NULL DEFAULT false,
 created_by uuid NOT NULL REFERENCES public.profiles(id),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK (isfinite(starts_at) AND isfinite(ends_at) AND starts_at < ends_at)
);
CREATE TABLE public.voting_options (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 poll_id bigint NOT NULL REFERENCES public.voting_polls(id) ON DELETE CASCADE,
 label text NOT NULL CHECK (length(btrim(label)) BETWEEN 1 AND 200),
 position integer NOT NULL CHECK (position BETWEEN 1 AND 20),
 UNIQUE (poll_id, position), UNIQUE (poll_id, id)
);
CREATE TABLE public.voting_ballots (
 poll_id bigint NOT NULL REFERENCES public.voting_polls(id) ON DELETE CASCADE,
 voter_id uuid NOT NULL REFERENCES public.profiles(id),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
 PRIMARY KEY (poll_id, voter_id)
);
CREATE TABLE public.voting_selections (
 poll_id bigint NOT NULL, voter_id uuid NOT NULL, option_id bigint NOT NULL,
 PRIMARY KEY (poll_id, voter_id, option_id),
 FOREIGN KEY (poll_id, voter_id) REFERENCES public.voting_ballots(poll_id, voter_id) ON DELETE CASCADE,
 FOREIGN KEY (poll_id, option_id) REFERENCES public.voting_options(poll_id, id) ON DELETE CASCADE
);
ALTER TABLE public.voting_polls ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.voting_options ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.voting_ballots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.voting_selections ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.voting_polls, public.voting_options, public.voting_ballots, public.voting_selections FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.voting_polls_id_seq, public.voting_options_id_seq FROM PUBLIC, anon, authenticated;

CREATE FUNCTION private.voting_actor_(p_device text, p_manage boolean DEFAULT false)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE u public.profiles;
BEGIN
 IF auth.uid() IS NULL OR p_device IS NULL OR length(btrim(p_device)) = 0 THEN
  RAISE EXCEPTION 'AUTH' USING ERRCODE = '42501';
 END IF;
 u := private.me_(p_device);
 IF u.id IS DISTINCT FROM auth.uid() OR u.active IS DISTINCT FROM true
    OR u.role IS NULL OR u.role NOT IN ('peserta','pengurus','pelatih')
    OR (p_manage AND u.role NOT IN ('pengurus','pelatih')) THEN
  RAISE EXCEPTION 'AUTH' USING ERRCODE = '42501';
 END IF;
 RETURN u.id;
END $f$;
REVOKE ALL ON FUNCTION private.voting_actor_(text, boolean) FROM PUBLIC, anon, authenticated;

-- Create atau replace penuh sebelum suara pertama. Semua operasi mutasi mengunci poll.
CREATE FUNCTION public.voting_save(p_device text, p_id bigint, p_question text,
 p_options text[], p_starts_at timestamptz, p_ends_at timestamptz,
 p_max_choices integer, p_privacy_mode text, p_results_live boolean DEFAULT false)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE actor uuid; v_id bigint; v_poll public.voting_polls; n integer;
BEGIN
 actor := private.voting_actor_(p_device, true);
 n := cardinality(p_options);
 IF p_question IS NULL OR length(btrim(p_question)) NOT BETWEEN 1 AND 500
 OR p_options IS NULL OR array_ndims(p_options) IS DISTINCT FROM 1 OR n NOT BETWEEN 2 AND 20
 OR EXISTS (SELECT 1 FROM unnest(p_options) x WHERE x IS NULL OR length(btrim(x)) NOT BETWEEN 1 AND 200)
 OR (SELECT count(DISTINCT btrim(x)) FROM unnest(p_options) x) <> n
 OR p_max_choices IS NULL OR p_max_choices NOT BETWEEN 1 AND n
 OR p_starts_at IS NULL OR p_ends_at IS NULL OR NOT isfinite(p_starts_at) OR NOT isfinite(p_ends_at)
 OR p_starts_at >= p_ends_at OR p_ends_at <= clock_timestamp() OR p_results_live IS NULL
 OR p_privacy_mode IS NULL OR p_privacy_mode NOT IN ('bernama','rahasia') THEN
  RAISE EXCEPTION 'Data voting tidak valid' USING ERRCODE = '22023';
 END IF;
 IF p_id IS NULL THEN
  INSERT INTO public.voting_polls(question,starts_at,ends_at,max_choices,privacy_mode,results_live,created_by)
  VALUES (btrim(p_question),p_starts_at,p_ends_at,p_max_choices,p_privacy_mode,p_results_live,actor) RETURNING id INTO v_id;
 ELSE
  SELECT * INTO v_poll FROM public.voting_polls WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Voting tidak ditemukan' USING ERRCODE = '22023'; END IF;
  IF v_poll.has_votes OR v_poll.closed_at IS NOT NULL OR clock_timestamp() >= v_poll.ends_at
     OR p_ends_at <= clock_timestamp() THEN
   RAISE EXCEPTION 'Voting terkunci' USING ERRCODE = '22023';
  END IF;
  UPDATE public.voting_polls SET question=btrim(p_question), starts_at=p_starts_at, ends_at=p_ends_at,
   max_choices=p_max_choices, privacy_mode=p_privacy_mode, results_live=p_results_live WHERE id=p_id;
  DELETE FROM public.voting_options WHERE poll_id=p_id;
  v_id := p_id;
 END IF;
 INSERT INTO public.voting_options(poll_id,label,position)
 SELECT v_id,btrim(x.label),x.ord::integer FROM unnest(p_options) WITH ORDINALITY x(label,ord);
 RETURN v_id;
END $f$;

-- p_expected_version dari detail: null berarti belum ada ballot, selain itu versi saat dibaca.
CREATE FUNCTION public.voting_cast(p_device text, p_id bigint, p_options bigint[], p_expected_version bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE actor uuid; p public.voting_polls; n integer; t timestamptz; current_version bigint;
BEGIN
 actor := private.voting_actor_(p_device, false);
 SELECT * INTO p FROM public.voting_polls WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Voting tidak ditemukan' USING ERRCODE = '22023'; END IF;
 t := clock_timestamp();
 IF p.closed_at IS NOT NULL OR t < p.starts_at OR t >= p.ends_at THEN
  RAISE EXCEPTION 'Voting tidak terbuka' USING ERRCODE = '22023'; END IF;
 n := cardinality(p_options);
 IF p_options IS NULL OR array_ndims(p_options) IS DISTINCT FROM 1 OR n < 1 OR n > p.max_choices
 OR EXISTS (SELECT 1 FROM unnest(p_options) x WHERE x IS NULL)
 OR (SELECT count(DISTINCT x) FROM unnest(p_options) x) <> n
 OR (SELECT count(*) FROM public.voting_options o WHERE o.poll_id=p_id AND o.id=ANY(p_options)) <> n THEN
  RAISE EXCEPTION 'Pilihan tidak valid' USING ERRCODE = '22023'; END IF;
 SELECT version INTO current_version FROM public.voting_ballots WHERE poll_id=p_id AND voter_id=actor;
 IF FOUND THEN
  IF p_expected_version IS DISTINCT FROM current_version THEN
   RAISE EXCEPTION 'Versi ballot konflik' USING ERRCODE = '40001'; END IF;
  UPDATE public.voting_ballots SET updated_at=t, version=version+1 WHERE poll_id=p_id AND voter_id=actor;
 ELSE
  IF p_expected_version IS NOT NULL THEN
   RAISE EXCEPTION 'Versi ballot konflik' USING ERRCODE = '40001'; END IF;
  INSERT INTO public.voting_ballots(poll_id,voter_id,updated_at,version) VALUES(p_id,actor,t,0);
 END IF;
 DELETE FROM public.voting_selections WHERE poll_id=p_id AND voter_id=actor;
 INSERT INTO public.voting_selections(poll_id,voter_id,option_id)
 SELECT p_id,actor,x FROM unnest(p_options) x;
 UPDATE public.voting_polls SET has_votes=true WHERE id=p_id;
END $f$;

CREATE FUNCTION public.voting_close(p_device text, p_id bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE p public.voting_polls; t timestamptz;
BEGIN
 PERFORM private.voting_actor_(p_device,true);
 SELECT * INTO p FROM public.voting_polls WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Voting tidak ditemukan' USING ERRCODE='22023'; END IF;
 t := clock_timestamp();
 IF p.closed_at IS NOT NULL OR t < p.starts_at OR t >= p.ends_at THEN
  RAISE EXCEPTION 'Voting tidak terbuka' USING ERRCODE='22023'; END IF;
 UPDATE public.voting_polls SET closed_at=t WHERE id=p_id;
END $f$;

CREATE FUNCTION public.voting_delete(p_device text, p_id bigint, p_confirm_votes boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE p public.voting_polls;
BEGIN
 PERFORM private.voting_actor_(p_device,true);
 SELECT * INTO p FROM public.voting_polls WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Voting tidak ditemukan' USING ERRCODE='22023'; END IF;
 IF p.has_votes AND p_confirm_votes IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'Konfirmasi penghapusan suara diperlukan' USING ERRCODE='22023'; END IF;
 DELETE FROM public.voting_polls WHERE id=p_id;
END $f$;

-- List/detail tidak mengungkap pilihan orang lain; hasil dapat memungkinkan inferensi.
CREATE FUNCTION public.voting_list(p_device text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
BEGIN
 PERFORM private.voting_actor_(p_device,false);
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset < 0 THEN
  RAISE EXCEPTION 'Paginasi tidak valid' USING ERRCODE='22023'; END IF;
 RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('id',q.id,'question',q.question,
  'starts_at',q.starts_at,'ends_at',q.ends_at,'closed_at',q.closed_at,
  'max_choices',q.max_choices,'privacy_mode',q.privacy_mode,'results_live',q.results_live,'has_votes',q.has_votes)
  ORDER BY q.created_at DESC,q.id DESC),'[]'::jsonb)
  FROM (SELECT * FROM public.voting_polls ORDER BY created_at DESC,id DESC LIMIT p_limit OFFSET p_offset) q);
END $f$;

CREATE FUNCTION public.voting_detail(p_device text, p_id bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE p public.voting_polls; t timestamptz; show_results boolean; actor uuid;
BEGIN
 actor := private.voting_actor_(p_device,false);
 SELECT * INTO p FROM public.voting_polls WHERE id=p_id FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Voting tidak ditemukan' USING ERRCODE='22023'; END IF;
 t := clock_timestamp();
 show_results := p.closed_at IS NOT NULL OR t >= p.ends_at OR
  (p.privacy_mode = 'bernama' AND p.results_live AND t >= p.starts_at);
 RETURN jsonb_build_object('id',p.id,'question',p.question,'starts_at',p.starts_at,
  'ends_at',p.ends_at,'closed_at',p.closed_at,'max_choices',p.max_choices,
  'results_live',p.results_live,'privacy_mode',p.privacy_mode,'has_votes',p.has_votes,
  'my_version',(SELECT b.version FROM public.voting_ballots b WHERE b.poll_id=p.id AND b.voter_id=actor),
  'my_options',(SELECT coalesce(jsonb_agg(s.option_id ORDER BY o.position),'[]'::jsonb)
    FROM public.voting_selections s JOIN public.voting_options o ON o.poll_id=s.poll_id AND o.id=s.option_id
    WHERE s.poll_id=p.id AND s.voter_id=actor),
  'status',CASE WHEN p.closed_at IS NOT NULL OR t >= p.ends_at THEN 'closed'
                WHEN t < p.starts_at THEN 'scheduled' ELSE 'open' END,
  'options',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',o.id,'label',o.label,
    'count',CASE WHEN show_results THEN (SELECT count(*) FROM public.voting_selections s
       WHERE s.poll_id=p.id AND s.option_id=o.id) ELSE NULL END)
    ORDER BY o.position),'[]'::jsonb) FROM public.voting_options o WHERE o.poll_id=p.id));
END $f$;

CREATE FUNCTION public.voting_named_ballots(p_device text, p_id bigint, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE p public.voting_polls;
BEGIN
 PERFORM private.voting_actor_(p_device,true);
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset < 0 THEN
  RAISE EXCEPTION 'Paginasi tidak valid' USING ERRCODE='22023'; END IF;
 SELECT * INTO p FROM public.voting_polls WHERE id=p_id FOR SHARE;
 IF NOT FOUND OR p.privacy_mode <> 'bernama' THEN
  RAISE EXCEPTION 'Detail bernama tidak tersedia' USING ERRCODE='22023'; END IF;
 IF NOT (p.closed_at IS NOT NULL OR clock_timestamp() >= p.ends_at OR
         (p.results_live AND clock_timestamp() >= p.starts_at)) THEN
  RAISE EXCEPTION 'Hasil belum tersedia' USING ERRCODE='22023'; END IF;
 RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('voter_id',b.voter_id,
   'nama',pr.nama,
   'options',(SELECT coalesce(jsonb_agg(s.option_id ORDER BY o.position),'[]'::jsonb)
    FROM public.voting_selections s JOIN public.voting_options o ON o.poll_id=s.poll_id AND o.id=s.option_id
    WHERE s.poll_id=b.poll_id AND s.voter_id=b.voter_id)) ORDER BY b.voter_id),'[]'::jsonb)
  FROM (SELECT poll_id,voter_id FROM public.voting_ballots WHERE poll_id=p_id
        ORDER BY voter_id LIMIT p_limit OFFSET p_offset) b
  JOIN public.profiles pr ON pr.id=b.voter_id);
END $f$;

REVOKE ALL ON FUNCTION public.voting_save(text,bigint,text,text[],timestamptz,timestamptz,integer,text,boolean),
 public.voting_cast(text,bigint,bigint[],bigint), public.voting_close(text,bigint),
 public.voting_delete(text,bigint,boolean), public.voting_list(text,integer,integer),
 public.voting_detail(text,bigint), public.voting_named_ballots(text,bigint,integer,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.voting_save(text,bigint,text,text[],timestamptz,timestamptz,integer,text,boolean),
 public.voting_cast(text,bigint,bigint[],bigint), public.voting_close(text,bigint),
 public.voting_delete(text,bigint,boolean), public.voting_list(text,integer,integer),
 public.voting_detail(text,bigint), public.voting_named_ballots(text,bigint,integer,integer) TO authenticated;
COMMIT;
