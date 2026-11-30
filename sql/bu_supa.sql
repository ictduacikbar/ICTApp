-- Supabase Function Backup
-- Generated: 2026-11-29 17:37:44.697756+00

BEGIN;

CREATE OR REPLACE FUNCTION private.can_course_(u profiles, c courses)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  select u.role <> 'peserta' or (c.status = 'DISETUJUI' and (c.divisi_id is null or c.divisi_id = u.divisi_id)) $function$
;

CREATE OR REPLACE FUNCTION private.can_edit_(u profiles, p_status text, p_by uuid)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select u.role = 'pelatih' or (u.role = 'pengurus' and p_by is not null and p_by = u.id and p_status <> 'DISETUJUI') $function$
;

CREATE OR REPLACE FUNCTION private.client_ip_()
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select nullif(nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-client-ip', '')
$function$
;

CREATE OR REPLACE FUNCTION private.create_user_(p_nik text, p_nama text, p_role text, p_pw text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare uid uuid := gen_random_uuid(); em text := p_nik || '@kas.local';
begin
  insert into auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at,
    confirmation_token,recovery_token,email_change_token_new,email_change)
  values ('00000000-0000-0000-0000-000000000000',uid,'authenticated','authenticated',em,
    crypt(p_pw, gen_salt('bf')),now(),'{"provider":"email","providers":["email"]}','{}',now(),now(),'','','','');
  insert into auth.identities (id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
  values (gen_random_uuid(),uid,uid::text,jsonb_build_object('sub',uid::text,'email',em),'email',now(),now(),now());
  insert into profiles (id,nik,nama,role) values (uid,p_nik,p_nama,p_role);
end $function$
;

CREATE OR REPLACE FUNCTION private.hadir_(p_pengurus boolean)
 RETURNS TABLE(nik text, nama text, role text, dnama text)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.nik, p.nama, p.role, coalesce(d.nama, 'Tanpa Divisi')
  from attendance a
  join profiles p on p.id = a.user_id
  left join divisions d on d.id = p.divisi_id
  where a.tanggal = private.jkt_today() and (p_pengurus or p.role = 'peserta') $function$
;

CREATE OR REPLACE FUNCTION private.jkt_today()
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$ select (now() at time zone 'Asia/Jakarta')::date $function$
;

CREATE OR REPLACE FUNCTION private.me_(p_device text)
 RETURNS profiles
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles;
begin
  select * into u from profiles where id = auth.uid();
  if not found or not u.active then raise exception 'AUTH'; end if;
  if not exists (select 1 from devices where user_id = u.id and device_id = p_device) then
    raise exception 'DEVICE'; end if;
  return u;
end $function$
;

CREATE OR REPLACE FUNCTION private.next_nik_(p_angkatan text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare pref text := to_char(private.jkt_today(), 'YYYY') || p_angkatan; seq int;
begin
  select coalesce(max(substr(nik, length(pref) + 1)::int), 0) + 1 into seq
    from profiles where nik ~ ('^' || pref || '\d{3}$');
  if seq > 999 then raise exception 'Urutan NIK untuk angkatan ini sudah penuh (maks. 999).'; end if;
  return pref || lpad(seq::text, 3, '0');
end $function$
;

CREATE OR REPLACE FUNCTION private.notify_(p_user uuid, p_tipe text, p_judul text, p_isi text, p_jenis text, p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_user is null then return; end if;
  if exists (select 1 from notifications where user_id = p_user and tipe = p_tipe and read_at is null
             and target_jenis is not distinct from p_jenis and target_id is not distinct from p_id
             and judul = left(p_judul,160) and isi is not distinct from left(p_isi,300)) then return; end if;
  insert into notifications (user_id, tipe, judul, isi, target_jenis, target_id)
  values (p_user, p_tipe, left(p_judul,160), left(p_isi,300), p_jenis, p_id);
end $function$
;

CREATE OR REPLACE FUNCTION private.notify_course_(c courses, p_except uuid[], p_tipe text, p_judul text, p_isi text, p_jenis text, p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record;
begin
  for r in select p.id from profiles p where p.active and p.role <> 'pelatih'
           and (p.role = 'pengurus' or c.divisi_id is null or c.divisi_id = p.divisi_id)
           and p.id <> all(array_remove(coalesce(p_except, '{}'::uuid[]), null::uuid)) loop
    perform private.notify_(r.id, p_tipe, p_judul, p_isi, p_jenis, p_id);
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION private.notify_role_(p_roles text[], p_except uuid[], p_tipe text, p_judul text, p_isi text, p_jenis text, p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record;
begin
  for r in select id from profiles where active and role = any(p_roles)
           and id <> all(array_remove(coalesce(p_except, '{}'::uuid[]), null::uuid)) loop
    perform private.notify_(r.id, p_tipe, p_judul, p_isi, p_jenis, p_id);
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION private.rate_limit_(p_key text, p_max integer, p_window interval, p_msg text DEFAULT 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.'::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'private', 'public'
AS $function$
declare n int;
begin
  perform pg_advisory_xact_lock(hashtext(p_key));
  select count(*) into n from private.rate_events where key = p_key and at > now() - p_window;
  if n >= p_max then raise exception '%', p_msg; end if;
  insert into private.rate_events (key) values (p_key);
  if random() < 0.02 then delete from private.rate_events where at < now() - interval '2 days'; end if;
end $function$
;

CREATE OR REPLACE FUNCTION private.staff_(p_device text)
 RETURNS profiles
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  if u.role = 'peserta' then raise exception 'Anda tidak punya akses.'; end if;
  return u;
end $function$
;

CREATE OR REPLACE FUNCTION private.state_(u profiles)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s sessions; a attendance; g text; t date := private.jkt_today();
begin
  select * into s from sessions where tanggal = t;
  select * into a from attendance where user_id = u.id and tanggal = t;
  g := case when u.role = 'pengurus' then s.gate_pengurus else s.gate_peserta end;
  return jsonb_build_object(
    'user', jsonb_build_object('nik',u.nik,'nama',u.nama,'role',u.role,'mustChange',u.must_change,
            'divisi',(select nama from divisions where id = u.divisi_id)),
    'notif', case u.role
               when 'pelatih'  then (select count(*) from registrations where status = 'MENUNGGU')
               when 'pengurus' then (select count(*) from registrations where status = 'DISETUJUI')
               else 0 end,
    'notifEvt', case when u.role = 'pelatih' then (select count(*) from events where status = 'MENUNGGU') else 0 end,
    'unread', (select count(*) from notifications where user_id = u.id and read_at is null), 'today', t,
    'sesi', case when s.id is null then null else to_jsonb(s) end,
    'sudahAbsen', to_char(a.waktu at time zone 'Asia/Jakarta','YYYY-MM-DD HH24:MI:SS'),
    'canAbsen', u.role <> 'pelatih' and a.id is null and coalesce(g = 'OPEN', false),
    'canOpenPeserta', u.role = 'pengurus' and s.id is not null and s.gate_pengurus is not null and a.id is not null,
    'hadirPengurus', (select count(*) from attendance x join profiles p on p.id = x.user_id where x.tanggal = t and p.role = 'pengurus'),
    'hadirPeserta',  (select count(*) from attendance x join profiles p on p.id = x.user_id where x.tanggal = t and p.role = 'peserta'));
end $function$
;

CREATE OR REPLACE FUNCTION public.activate_registration(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); r registrations; v_nik text; pw text;
begin
  if u.role <> 'pengurus' then raise exception 'Hanya pengurus yang dapat mengaktifkan akun.'; end if;
  select * into r from registrations where id = p_id for update;
  if not found then raise exception 'Pendaftaran tidak ditemukan.'; end if;
  if r.status <> 'DISETUJUI' then raise exception 'Pendaftaran belum disetujui pelatih.'; end if;
  perform pg_advisory_xact_lock(hashtext('gen_nik'));
  v_nik := private.next_nik_(r.angkatan);
  pw := (floor(random() * 900000) + 100000)::int::text;
  perform private.create_user_(v_nik, r.nama, 'peserta', pw);
  update profiles set divisi_id = r.divisi_id where nik = v_nik;
  update registrations set status = 'AKTIF', nik = v_nik, activated_by = u.nama, activated_at = now() where id = r.id;
  return jsonb_build_object('nik', v_nik, 'password', pw, 'hp', r.hp, 'nama', r.nama);
end $function$
;

CREATE OR REPLACE FUNCTION public.add_event_members(p_device text, p_id bigint, p_niks text[], p_peran text, p_tugas text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); e events; n int;
begin
  select * into e from events where id = p_id;
  if not found or e.status <> 'DISETUJUI' then raise exception 'Event belum disetujui atau tidak ditemukan.'; end if;
  if p_peran not in ('PANITIA', 'PESERTA') then raise exception 'Peran tidak valid.'; end if;
  if coalesce(array_length(p_niks, 1), 0) = 0 then raise exception 'Pilih minimal satu anggota.'; end if;
  insert into event_members (event_id, user_id, peran, tugas, status, ditambah_oleh)
  select e.id, p.id, p_peran, left(nullif(trim(coalesce(p_tugas,'')),''),100), 'IKUT', u.nama
    from profiles p where p.nik = any(p_niks) and p.active and p.role in ('pengurus', 'peserta')
  on conflict (event_id, user_id) do update set peran = excluded.peran, tugas = excluded.tugas,
    status = 'IKUT', ditambah_oleh = excluded.ditambah_oleh, updated_at = now();
  get diagnostics n = row_count;
  return jsonb_build_object('jumlah', n);
end $function$
;

CREATE OR REPLACE FUNCTION public.change_password(p_device text, p_old text, p_new text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u profiles := private.me_(p_device);
begin
  if coalesce(length(p_new),0) < 6 then raise exception 'Password baru minimal 6 karakter.'; end if;
  if not exists (select 1 from auth.users where id = u.id and encrypted_password = crypt(p_old, encrypted_password)) then
    raise exception 'Password lama salah.'; end if;
  update auth.users set encrypted_password = crypt(p_new, gen_salt('bf')) where id = u.id;
  update profiles set must_change = false where id = u.id;
  return jsonb_build_object('ok', true);
end $function$
;

CREATE OR REPLACE FUNCTION public.claim_device(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles; d devices;
begin
  if coalesce(length(p_device),0) < 16 then raise exception 'Perangkat tidak valid.'; end if;
  select * into u from profiles where id = auth.uid();
  if not found then raise exception 'NIK belum terdaftar.'; end if;
  if not u.active then raise exception 'Akun nonaktif. Hubungi pelatih.'; end if;
  select * into d from devices where user_id = u.id;
  if not found then insert into devices (user_id, device_id) values (u.id, p_device);
  elsif d.device_id <> p_device then
    raise exception 'Akun ini terikat ke perangkat lain. Minta pelatih/pengurus untuk mereset perangkat.';
  end if;
  update profiles set last_login = now() where id = u.id;
  return private.state_(u);
end $function$
;

CREATE OR REPLACE FUNCTION public.close_gate(p_device text, p_target text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); t date := private.jkt_today();
begin
  if p_target = 'pengurus' then
    if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menutup absen pengurus.'; end if;
    update sessions set gate_pengurus='CLOSED' where tanggal = t;
  else update sessions set gate_peserta='CLOSED' where tanggal = t; end if;
  if not found then raise exception 'Belum ada sesi hari ini.'; end if;
  return private.state_(u);
end $function$
;

CREATE OR REPLACE FUNCTION public.course_detail(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); kc courses; stf boolean;
begin
  stf := u.role <> 'peserta';
  select * into kc from courses where id = p_id;
  if not found or not private.can_course_(u, kc) then raise exception 'Kursus tidak ditemukan.'; end if;
  return jsonb_build_object(
    'course', jsonb_build_object('id',kc.id,'judul',kc.judul,'deskripsi',kc.deskripsi,'divisiId',kc.divisi_id,
        'divisi',(select nama from divisions where id = kc.divisi_id),'status',kc.status,'alasan',kc.alasan,
        'dibuatNama',kc.dibuat_nama,'canEdit',private.can_edit_(u, kc.status, kc.dibuat_oleh)),
    'meetings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'nomor', m.nomor, 'judul', m.judul, 'status', m.status,
        'done', exists (select 1 from meeting_progress p where p.meeting_id = m.id and p.user_id = u.id)) order by m.nomor)
      from course_meetings m where m.course_id = kc.id and (stf or m.status = 'DISETUJUI')), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_assignment(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings;
begin
  select m.* into km from course_meetings m join assignments a on a.meeting_id = m.id where a.id = p_id;
  if not found then raise exception 'Tugas tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat menghapus tugas ini.'; end if;
  delete from assignments where id = p_id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_course(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); kc courses;
begin
  select * into kc from courses where id = p_id for update;
  if not found then raise exception 'Kursus tidak ditemukan.'; end if;
  if not private.can_edit_(u, kc.status, kc.dibuat_oleh) then raise exception 'Anda tidak dapat menghapus kursus ini.'; end if;
  delete from courses where id = kc.id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_division(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat mengelola divisi.'; end if;
  delete from divisions where id = p_id;   -- anggota otomatis menjadi "Tanpa Divisi"
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_event(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); e events;
begin
  select * into e from events where id = p_id for update;
  if not found then raise exception 'Event tidak ditemukan.'; end if;
  if u.role <> 'pelatih' and (e.dibuat_oleh is distinct from u.id or e.status = 'DISETUJUI') then
    raise exception 'Anda tidak dapat menghapus event ini.'; end if;
  delete from events where id = e.id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_item(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings;
begin
  select m.* into km from course_meetings m join course_items i on i.meeting_id = m.id where i.id = p_id;
  if not found then raise exception 'Materi tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat menghapus materi ini.'; end if;
  delete from course_items where id = p_id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_meeting(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings;
begin
  select * into km from course_meetings where id = p_id for update;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat menghapus pertemuan ini.'; end if;
  delete from course_meetings where id = km.id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.delete_notifications(p_device text, p_ids bigint[] DEFAULT NULL::bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  delete from notifications where user_id = u.id and (p_ids is null or id = any(p_ids));
  return jsonb_build_object('unread', (select count(*) from notifications where user_id = u.id and read_at is null));
end $function$
;

CREATE OR REPLACE FUNCTION public.do_absen(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); s sessions; g text; t date := private.jkt_today();
begin
  if u.role = 'pelatih' then raise exception 'Pelatih tidak perlu absen.'; end if;
  select * into s from sessions where tanggal = t for update;
  g := case when u.role = 'pengurus' then s.gate_pengurus else s.gate_peserta end;
  if g is distinct from 'OPEN' then
    raise exception '%', case when u.role = 'pengurus' then 'Pelatih belum membuka akses absen.' else 'Pengurus belum membuka akses absen.' end;
  end if;
  begin
    insert into attendance (session_id, user_id, tanggal, device_id) values (s.id, u.id, t, p_device);
  exception when unique_violation then raise exception 'Anda sudah absen hari ini.'; end;
  if s.nominal > 0 then   -- pengurus & peserta sama-sama ditagih
    insert into cash_bills (session_id, tanggal, user_id, tagihan) values (s.id, t, u.id, s.nominal); end if;
  return private.state_(u);
end $function$
;

CREATE OR REPLACE FUNCTION public.event_candidates(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('nik', p.nik, 'nama', p.nama, 'role', p.role, 'divisi', d.nama) order by p.nama)
    from profiles p left join divisions d on d.id = p.divisi_id
    where p.active and p.role in ('pengurus', 'peserta')), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.event_choice(p_device text, p_id bigint, p_pilihan text, p_tugas text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); e events; v_t text := left(nullif(trim(coalesce(p_tugas,'')),''),100);
begin
  select * into e from events where id = p_id;
  if not found or e.status <> 'DISETUJUI' then raise exception 'Event belum tersedia.'; end if;
  if p_pilihan = 'tidak' then
    insert into event_members (event_id, user_id, peran, status, ditambah_oleh)
    values (e.id, u.id, 'PESERTA', 'TIDAK', u.nama)
    on conflict (event_id, user_id) do update set status = 'TIDAK', updated_at = now();
  elsif p_pilihan in ('peserta', 'panitia') then
    insert into event_members (event_id, user_id, peran, tugas, status, ditambah_oleh)
    values (e.id, u.id, upper(p_pilihan), case when p_pilihan = 'panitia' then v_t end, 'IKUT', u.nama)
    on conflict (event_id, user_id) do update set status = 'IKUT', peran = excluded.peran, updated_at = now(),
      tugas = case when excluded.peran = 'PANITIA' and v_t is not null then v_t
                   when event_members.peran = excluded.peran then event_members.tugas else null end;
  else raise exception 'Pilihan tidak valid.'; end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.event_detail(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); e events; stf boolean;
begin
  stf := u.role <> 'peserta';
  select * into e from events where id = p_id;
  if not found or (e.status <> 'DISETUJUI' and not stf) then raise exception 'Event tidak ditemukan.'; end if;
  return jsonb_build_object(
    'event', jsonb_build_object('id',e.id,'judul',e.judul,'deskripsi',e.deskripsi,'lokasi',e.lokasi,
        'mulai',e.mulai,'selesai',e.selesai,'status',e.status,'alasan',e.alasan,
        'dibuatNama',e.dibuat_nama,'mine',e.dibuat_oleh = u.id),
    'my', (select jsonb_build_object('peran', m.peran, 'status', m.status)
             from event_members m where m.event_id = e.id and m.user_id = u.id),
    'members', coalesce((select jsonb_agg(jsonb_build_object(
          'nik', case when stf then p.nik end, 'nama', p.nama, 'role', p.role, 'divisi', d.nama,
          'peran', m.peran, 'tugas', m.tugas, 'status', m.status) order by m.peran, p.nama)
        from event_members m
        join profiles p on p.id = m.user_id
        left join divisions d on d.id = p.divisi_id
        where m.event_id = e.id and (stf or m.status = 'IKUT')), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.events_range(p_device text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', e.id, 'judul', e.judul, 'lokasi', e.lokasi, 'mulai', e.mulai, 'selesai', e.selesai,
      'my', (select case when m.status = 'IKUT' then m.peran else 'TIDAK' end
               from event_members m where m.event_id = e.id and m.user_id = u.id)) order by e.mulai, e.id)
    from events e
    where e.status = 'DISETUJUI' and e.mulai <= p_to and coalesce(e.selesai, e.mulai) >= p_from), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.get_state(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin return private.state_(private.me_(p_device)); end $function$
;

CREATE OR REPLACE FUNCTION public.grade_submission(p_device text, p_id bigint, p_nilai integer, p_feedback text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menilai.'; end if;
  if p_nilai is null or p_nilai < 0 or p_nilai > 100 then raise exception 'Nilai harus 0–100.'; end if;
  update submissions set nilai = p_nilai, feedback = left(nullif(trim(coalesce(p_feedback,'')),''),300), dinilai_oleh = u.nama, dinilai_at = now()
   where id = p_id;
  if not found then raise exception 'Pengumpulan tidak ditemukan.'; end if;
  declare v record; begin
    select s.user_id, a.judul as tugas, m.id as mid, m.nomor, c.judul as kursus into v
      from submissions s join assignments a on a.id = s.assignment_id
      join course_meetings m on m.id = a.meeting_id join courses c on c.id = m.course_id where s.id = p_id;
    if found then
      perform private.notify_(v.user_id, 'tugas_dinilai', 'Tugas dinilai: '||v.tugas, 'Nilai '||p_nilai::text||' · '||v.kursus||' – Pertemuan '||v.nomor, 'tugas', v.mid);
    end if;
  end;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.group_by_divisi(p_device text, p_mode text, p_n integer, p_pengurus boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  if p_n is null or p_n < 1 then raise exception 'Angka minimal 1.'; end if;
  if p_mode not in ('jumlah','ukuran') then raise exception 'Mode tidak valid.'; end if;
  if not exists (select 1 from private.hadir_(p_pengurus)) then raise exception 'Belum ada yang hadir hari ini.'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('divisi', dnama, 'kelompok', kel) order by dnama) from (
      select dnama, jsonb_agg(jsonb_build_object('kelompok', grp, 'anggota', m) order by grp) kel from (
        select dnama, grp, jsonb_agg(jsonb_build_object('nama', nama, 'role', role) order by rn) m from (
          select dnama, nama, role, rn, ((rn - 1) % k) + 1 grp from (
            select h.*, row_number() over (partition by dnama order by random()) rn,
              case when p_mode = 'jumlah' then least(p_n, count(*) over (partition by dnama))::int
                   else ceil(count(*) over (partition by dnama)::numeric / p_n)::int end k
            from private.hadir_(p_pengurus) h) r) s
        group by dnama, grp) g
      group by dnama) x), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.group_games(p_device text, p_jumlah integer, p_pengurus boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); n int; k int;
begin
  select count(*) into n from private.hadir_(p_pengurus);
  if n = 0 then raise exception 'Belum ada yang hadir hari ini.'; end if;
  if p_jumlah is null or p_jumlah < 2 then raise exception 'Jumlah kelompok minimal 2.'; end if;
  k := least(p_jumlah, n);
  return coalesce((
    select jsonb_agg(jsonb_build_object('kelompok', grp, 'anggota', m) order by grp) from (
      select grp, jsonb_agg(jsonb_build_object('nama', nama, 'role', role, 'divisi', dnama) order by rn) m from (
        select nama, role, dnama, rn, ((rn - 1) % k) + 1 grp from (
          select h.*, row_number() over (order by dnama, random()) rn
          from private.hadir_(p_pengurus) h) r) s
      group by grp) q), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_attendance(p_device text, p_tanggal date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('nama',p.nama,'role',p.role,'tanggal',a.tanggal,
      'waktu',to_char(a.waktu at time zone 'Asia/Jakarta','HH24:MI:SS'),
      'billId',b.id,'tagihan',b.tagihan,'dibayar',b.dibayar,'status',b.status) order by a.waktu)
    from attendance a join profiles p on p.id = a.user_id
    left join cash_bills b on b.session_id = a.session_id and b.user_id = a.user_id
    where a.tanggal = coalesce(p_tanggal, private.jkt_today())), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_courses(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  return jsonb_build_object(
    'todo', case when u.role = 'pelatih' then jsonb_build_object(
        'approval', (select count(*) from courses where status = 'MENUNGGU') + (select count(*) from course_meetings where status = 'MENUNGGU'),
        'nilai', (select count(*) from submissions where nilai is null)) end,
    'courses', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'judul', c.judul, 'deskripsi', c.deskripsi, 'divisiId', c.divisi_id, 'divisi', d.nama,
        'status', c.status, 'alasan', c.alasan, 'dibuatNama', c.dibuat_nama, 'mine', c.dibuat_oleh = u.id,
        'jumlah', (select count(*) from course_meetings m where m.course_id = c.id and m.status = 'DISETUJUI'),
        'menunggu', (select count(*) from course_meetings m where m.course_id = c.id and m.status <> 'DISETUJUI'),
        'selesai', (select count(*) from meeting_progress p join course_meetings m on m.id = p.meeting_id
                     where m.course_id = c.id and m.status = 'DISETUJUI' and p.user_id = u.id))
        order by coalesce(d.nama, '~'), c.judul)
      from courses c left join divisions d on d.id = c.divisi_id
      where private.can_course_(u, c)), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.list_divisions(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'nama', d.nama,
      'jumlah', (select count(*) from profiles p where p.divisi_id = d.id)) order by d.nama)
    from divisions d), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_events(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); stf boolean;
begin
  stf := u.role <> 'peserta';
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', e.id, 'judul', e.judul, 'lokasi', e.lokasi, 'mulai', e.mulai, 'selesai', e.selesai,
      'status', e.status, 'alasan', e.alasan, 'dibuatNama', e.dibuat_nama, 'mine', e.dibuat_oleh = u.id,
      'panitia', (select count(*) from event_members m where m.event_id = e.id and m.status = 'IKUT' and m.peran = 'PANITIA'),
      'peserta', (select count(*) from event_members m where m.event_id = e.id and m.status = 'IKUT' and m.peran = 'PESERTA'),
      'my', (select case when m.status = 'IKUT' then m.peran else 'TIDAK' end
               from event_members m where m.event_id = e.id and m.user_id = u.id))
      order by e.mulai desc, e.id desc)
    from (select * from events where stf or status = 'DISETUJUI' order by mulai desc, id desc limit 300) e), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_members(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('nik',p.nik,'nama',p.nama,'role',p.role,'active',p.active,
      'device',dv.user_id is not null,'divisiId',p.divisi_id,'divisi',dn.nama) order by p.nama)
    from profiles p
    left join devices dv on dv.user_id = p.id
    left join divisions dn on dn.id = p.divisi_id
    where u.role = 'pelatih' or p.role = 'peserta'), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_notifications(p_device text, p_limit integer DEFAULT 50, p_before bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); v_lim int := least(greatest(coalesce(p_limit,50),1),100);
begin
  return jsonb_build_object(
    'unread', (select count(*) from notifications where user_id = u.id and read_at is null),
    'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.id desc) from (
        select n.id, n.tipe, n.judul, n.isi, n.target_jenis as jenis, n.target_id as tid,
               to_char(n.created_at at time zone 'Asia/Jakarta','YYYY-MM-DD HH24:MI') as at,
               (n.read_at is not null) as read
        from notifications n where n.user_id = u.id and (p_before is null or n.id < p_before)
        order by n.id desc limit v_lim) x), '[]'::jsonb));
end $function$
;

CREATE OR REPLACE FUNCTION public.list_registrations(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'nama',r.nama,'hp',r.hp,'divisi',d.nama,
      'catatan',r.catatan,'status',r.status,'angkatan',r.angkatan,'alasan',r.alasan,'nik',r.nik,
      'reviewedBy',r.reviewed_by,'activatedBy',r.activated_by,
      'created',to_char(r.created_at at time zone 'Asia/Jakarta','YYYY-MM-DD HH24:MI')) order by r.created_at desc)
    from (select * from registrations order by created_at desc limit 300) r
    left join divisions d on d.id = r.divisi_id), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_submissions(p_device text, p_assignment bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); ka assignments; km course_meetings; kc courses;
begin
  select * into ka from assignments where id = p_assignment;
  if found then select * into km from course_meetings where id = ka.meeting_id; end if;
  if found then select * into kc from courses where id = km.course_id; end if;
  if not found then raise exception 'Tugas tidak ditemukan.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'nik', p.nik, 'nama', p.nama, 'role', p.role, 'divisi', d.nama,
      'id', s.id, 'link', s.link, 'catatan', s.catatan,
      'at', to_char(s.dikumpulkan_at at time zone 'Asia/Jakarta', 'YYYY-MM-DD HH24:MI'),
      'terlambat', ka.tenggat is not null and s.dikumpulkan_at > ka.tenggat,
      'nilai', s.nilai, 'feedback', s.feedback) order by (s.id is null), p.nama)
    from profiles p
    left join divisions d on d.id = p.divisi_id
    left join submissions s on s.assignment_id = ka.id and s.user_id = p.id
    where p.active and p.role in ('pengurus', 'peserta') and (kc.divisi_id is null or p.divisi_id = kc.divisi_id)), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.list_unpaid(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('nama',p.nama,'role',p.role,'tanggal',b.tanggal,'waktu','',
      'billId',b.id,'tagihan',b.tagihan,'dibayar',b.dibayar,'status',b.status) order by b.tanggal desc, p.nama)
    from cash_bills b join profiles p on p.id = b.user_id where b.status <> 'LUNAS'), '[]');
end $function$
;

CREATE OR REPLACE FUNCTION public.live_status(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  return jsonb_build_object(
    'unread', (select count(*) from notifications where user_id = u.id and read_at is null),
    'notif', case u.role when 'pelatih' then (select count(*) from registrations where status = 'MENUNGGU')
                         when 'pengurus' then (select count(*) from registrations where status = 'DISETUJUI') else 0 end,
    'notifEvt', case when u.role = 'pelatih' then (select count(*) from events where status = 'MENUNGGU') else 0 end,
    'sig', md5(concat_ws('|',
      (select md5(string_agg(id::text||judul||mulai::text||coalesce(selesai::text,'')||status||coalesce(lokasi,'')||coalesce(deskripsi,''), ',' order by id)) from events),
      (select md5(string_agg(event_id::text||user_id::text||peran||status||coalesce(tugas,''), ',' order by event_id, user_id)) from event_members),
      (select md5(string_agg(id::text||judul||status||coalesce(divisi_id::text,'')||coalesce(deskripsi,''), ',' order by id)) from courses),
      (select md5(string_agg(id::text||nomor::text||judul||status||coalesce(deskripsi,''), ',' order by id)) from course_meetings),
      (select md5(string_agg(id::text||judul||coalesce(url,'')||coalesce(isi,''), ',' order by id)) from course_items),
      (select md5(string_agg(id::text||judul||coalesce(instruksi,'')||coalesce(tenggat::text,''), ',' order by id)) from assignments),
      (select md5(string_agg(id::text||coalesce(nilai::text,'')||dikumpulkan_at::text||coalesce(dinilai_at::text,''), ',' order by id)) from submissions),
      (select count(*)::text from meeting_progress where user_id = u.id),
      (select count(*)::text||':'||coalesce(max(waktu)::text,'') from attendance),
      (select coalesce(string_agg(id::text||coalesce(gate_pengurus,'')||coalesce(gate_peserta,''), ','), '') from sessions where tanggal = private.jkt_today()),
      (select md5(string_agg(id::text||status||coalesce(nik,''), ',' order by id)) from registrations),
      (select count(*)::text||':'||coalesce(sum(dibayar),0)::text||':'||coalesce(sum(tagihan),0)::text from cash_bills),
      (select count(*)::text from transactions),
      (select md5(string_agg(id::text||role||nama||coalesce(divisi_id::text,'')||active::text, ',' order by id)) from profiles),
      (select md5(string_agg(id::text||nama, ',' order by id)) from divisions)
    )));
end $function$
;

CREATE OR REPLACE FUNCTION public.mark_meeting_done(p_device text, p_id bigint, p_done boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); km course_meetings; kc courses;
begin
  if u.role = 'pelatih' then raise exception 'Pelatih tidak perlu menandai progres.'; end if;
  select * into km from course_meetings where id = p_id;
  if found then select * into kc from courses where id = km.course_id; end if;
  if not found or km.status <> 'DISETUJUI' or kc.status <> 'DISETUJUI' or not private.can_course_(u, kc) then
    raise exception 'Pertemuan tidak tersedia.'; end if;
  if p_done then insert into meeting_progress (meeting_id, user_id) values (km.id, u.id) on conflict do nothing;
  else delete from meeting_progress where meeting_id = km.id and user_id = u.id; end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.mark_notifications_read(p_device text, p_ids bigint[] DEFAULT NULL::bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  update notifications set read_at = now() where user_id = u.id and read_at is null and (p_ids is null or id = any(p_ids));
  delete from notifications where user_id = u.id and created_at < now() - interval '90 days';
  return jsonb_build_object('unread', (select count(*) from notifications where user_id = u.id and read_at is null));
end $function$
;

CREATE OR REPLACE FUNCTION public.meeting_detail(p_device text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); km course_meetings; kc courses;
begin
  select * into km from course_meetings where id = p_id;
  if found then select * into kc from courses where id = km.course_id; end if;
  if not found or not private.can_course_(u, kc) or (km.status <> 'DISETUJUI' and u.role = 'peserta') then
    raise exception 'Pertemuan tidak ditemukan.'; end if;
  return jsonb_build_object(
    'meeting', jsonb_build_object('id',km.id,'courseId',kc.id,'course',kc.judul,'nomor',km.nomor,'judul',km.judul,
        'deskripsi',km.deskripsi,'status',km.status,'alasan',km.alasan,'dibuatNama',km.dibuat_nama,
        'canEdit',private.can_edit_(u, km.status, km.dibuat_oleh)),
    'done', exists (select 1 from meeting_progress p where p.meeting_id = km.id and p.user_id = u.id),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'jenis',i.jenis,'judul',i.judul,'isi',i.isi,'url',i.url)
        order by i.urut, i.id) from course_items i where i.meeting_id = km.id), '[]'),
    'tugas', coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'judul',a.judul,'instruksi',a.instruksi,'tenggat',a.tenggat,
        'my', (select jsonb_build_object('link',s.link,'catatan',s.catatan,'at',s.dikumpulkan_at,'nilai',s.nilai,'feedback',s.feedback,
                 'terlambat', a.tenggat is not null and s.dikumpulkan_at > a.tenggat)
               from submissions s where s.assignment_id = a.id and s.user_id = u.id),
        'jml', (select count(*) from submissions s where s.assignment_id = a.id),
        'dinilai', (select count(*) from submissions s where s.assignment_id = a.id and s.nilai is not null)) order by a.id)
      from assignments a where a.meeting_id = km.id), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.member_action(p_device text, p_nik text, p_act text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u profiles := private.staff_(p_device); x profiles; pw text;
begin
  select * into x from profiles where nik = p_nik;
  if not found or (u.role <> 'pelatih' and x.role <> 'peserta') then raise exception 'Pengguna tidak ditemukan atau tidak punya akses.'; end if;
  if p_act = 'resetDevice' then delete from devices where user_id = x.id;
  elsif p_act = 'resetPassword' then
    pw := (floor(random()*900000)+100000)::int::text;
    update auth.users set encrypted_password = crypt(pw, gen_salt('bf')) where id = x.id;
    update profiles set must_change = true where id = x.id;
    return jsonb_build_object('password', pw);
  elsif p_act = 'toggle' then
    if x.id = u.id then raise exception 'Tidak dapat menonaktifkan akun sendiri.'; end if;
    update profiles set active = not active where id = x.id;
  else raise exception 'Aksi tidak valid.'; end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.my_bills(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object('tanggal',tanggal,'tagihan',tagihan,'dibayar',dibayar,'status',status) order by tanggal desc)
              from cash_bills where user_id = u.id), '[]'),
    'tunggakan', coalesce((select sum(tagihan - dibayar) from cash_bills where user_id = u.id), 0));
end $function$
;

CREATE OR REPLACE FUNCTION public.my_grades(p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device);
begin
  return jsonb_build_object(
    'rataRata', (select round(avg(nilai))::int from submissions where user_id = u.id and nilai is not null),
    'dinilai', (select count(*) from submissions where user_id = u.id and nilai is not null),
    'terkumpul', (select count(*) from submissions where user_id = u.id),
    'total', (select count(*) from assignments a join course_meetings m on m.id = a.meeting_id join courses c on c.id = m.course_id
               where m.status = 'DISETUJUI' and c.status = 'DISETUJUI' and (c.divisi_id is null or c.divisi_id = u.divisi_id)),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'course', c.judul, 'pertemuan', m.nomor, 'tugas', a.judul, 'tenggat', a.tenggat,
        'terkumpul', s.id is not null, 'nilai', s.nilai, 'feedback', s.feedback) order by c.judul, m.nomor, a.id)
      from assignments a
      join course_meetings m on m.id = a.meeting_id
      join courses c on c.id = m.course_id
      left join submissions s on s.assignment_id = a.id and s.user_id = u.id
      where m.status = 'DISETUJUI' and c.status = 'DISETUJUI' and (c.divisi_id is null or c.divisi_id = u.divisi_id)), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.open_gate(p_device text, p_target text, p_judul text DEFAULT NULL::text, p_nominal integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); s sessions; t date := private.jkt_today();
begin
  select * into s from sessions where tanggal = t;
  if p_target = 'pengurus' then
    if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat membuka absen pengurus.'; end if;
    if p_nominal < 0 then raise exception 'Nominal kas tidak valid.'; end if;
    insert into sessions (tanggal,judul,nominal,gate_pengurus,pengurus_oleh,pengurus_at)
    values (t, coalesce(nullif(p_judul,''),'Latihan'), coalesce(p_nominal,0), 'OPEN', u.nama, now())
    on conflict (tanggal) do update set gate_pengurus='OPEN', pengurus_oleh=u.nama, pengurus_at=now(),
      judul = coalesce(nullif(p_judul,''), sessions.judul), nominal = coalesce(p_nominal, sessions.nominal);
  elsif p_target = 'peserta' then
    if u.role <> 'pengurus' then raise exception 'Hanya pengurus yang dapat membuka absen peserta.'; end if;
    if s.id is null or s.gate_pengurus is null then raise exception 'Pelatih belum membuka sesi hari ini.'; end if;
    if not exists (select 1 from attendance where user_id = u.id and tanggal = t) then
      raise exception 'Anda harus absen terlebih dahulu.'; end if;
    update sessions set gate_peserta='OPEN', peserta_oleh=u.nama, peserta_at=now() where id = s.id;
  else raise exception 'Target tidak valid.'; end if;
  return private.state_(u);
end $function$
;

CREATE OR REPLACE FUNCTION public.pay_bill(p_device text, p_bill bigint, p_jumlah integer, p_metode text DEFAULT 'Tunai'::text, p_catatan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); b cash_bills;
begin
  select * into b from cash_bills where id = p_bill for update;
  if not found then raise exception 'Data kas tidak ditemukan.'; end if;
  if b.user_id = u.id then raise exception 'Pembayaran kas Anda sendiri harus dicatat oleh pengurus lain atau pelatih.'; end if;
  if p_jumlah is null or p_jumlah <= 0 then raise exception 'Jumlah tidak valid.'; end if;
  if p_jumlah > b.tagihan - b.dibayar then raise exception 'Melebihi sisa tagihan (Rp %).', b.tagihan - b.dibayar; end if;
  update cash_bills set dibayar = dibayar + p_jumlah,
    status = case when dibayar + p_jumlah >= tagihan then 'LUNAS' else 'SEBAGIAN' end where id = b.id;
  insert into transactions (bill_id, user_id, jumlah, metode, catatan, oleh)
  values (b.id, b.user_id, p_jumlah, coalesce(nullif(p_metode,''), 'Tunai'), p_catatan, u.nama);
  return jsonb_build_object('ok', true);
end $function$
;

CREATE OR REPLACE FUNCTION public.public_divisions()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nama', nama) order by nama), '[]') from divisions $function$
;

CREATE OR REPLACE FUNCTION public.remove_event_member(p_device text, p_id bigint, p_nik text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  delete from event_members where event_id = p_id and user_id = (select id from profiles where nik = p_nik);
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.report(p_device text, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
  f date := coalesce(p_from, date_trunc('month', private.jkt_today())::date);
  t date := coalesce(p_to, private.jkt_today());
begin
  return jsonb_build_object('from', f, 'to', t,
    'tagihan',  coalesce((select sum(tagihan) from cash_bills where tanggal between f and t), 0),
    'dibayar',  coalesce((select sum(dibayar) from cash_bills where tanggal between f and t), 0),
    'pemasukan',coalesce((select sum(jumlah) from transactions where (created_at at time zone 'Asia/Jakarta')::date between f and t), 0),
    'saldo',    coalesce((select sum(jumlah) from transactions), 0),
    'metode',   coalesce((select jsonb_object_agg(metode, s) from (select metode, sum(jumlah) s from transactions
                  where (created_at at time zone 'Asia/Jakarta')::date between f and t group by metode) x), '{}'),
    'perHari',  coalesce((select jsonb_agg(x order by x.tanggal desc) from (select tanggal, count(*) hadir, sum(tagihan) tagihan, sum(dibayar) dibayar
                  from cash_bills where tanggal between f and t group by tanggal) x), '[]'),
    'perPeserta', coalesce((select jsonb_agg(x order by (x.tagihan - x.dibayar) desc) from (select p.nik, p.nama, count(*) hadir, sum(b.tagihan) tagihan, sum(b.dibayar) dibayar
                  from cash_bills b join profiles p on p.id = b.user_id where b.tanggal between f and t group by p.nik, p.nama) x), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.report_kehadiran(p_device text, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
  f date := coalesce(p_from, date_trunc('month', private.jkt_today())::date);
  t date := coalesce(p_to, private.jkt_today());
  n int;
begin
  select count(*) into n from sessions where tanggal between f and t;
  return jsonb_build_object(
    'from', f, 'to', t, 'totalSesi', n,
    'hadirTotal', (select count(*) from attendance where tanggal between f and t),

    -- rekap per tanggal sesi (sesi tanpa yang hadir tetap muncul dengan angka 0)
    'perHari', coalesce((select jsonb_agg(x order by x.tanggal desc) from (
        select s.tanggal, s.judul,
               count(*) filter (where p.role = 'pengurus') as pengurus,
               count(*) filter (where p.role = 'peserta')  as peserta
        from sessions s
        left join attendance a on a.session_id = s.id
        left join profiles p on p.id = a.user_id
        where s.tanggal between f and t
        group by s.id, s.tanggal, s.judul) x), '[]'),

    -- rekap per anggota aktif (pengurus & peserta). "sesi" = jumlah sesi dalam periode
    -- yang berlangsung sejak anggota terdaftar, supaya persentase adil untuk anggota baru.
    'perAnggota', coalesce((select jsonb_agg(x order by x.hadir desc, x.nama) from (
        select p.nik, p.nama, p.role, coalesce(d.nama, 'Tanpa Divisi') as divisi,
               (select count(*) from attendance a
                 where a.user_id = p.id and a.tanggal between f and t) as hadir,
               (select count(*) from sessions s
                 where s.tanggal between f and t
                   and s.tanggal >= (p.created_at at time zone 'Asia/Jakarta')::date) as sesi
        from profiles p
        left join divisions d on d.id = p.divisi_id
        where p.role in ('pengurus', 'peserta') and p.active) x), '[]'));
end $function$
;

CREATE OR REPLACE FUNCTION public.review_course(p_device text, p_id bigint, p_aksi text, p_alasan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); kc courses;
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menyetujui atau menolak.'; end if;
  select * into kc from courses where id = p_id for update;
  if not found then raise exception 'Kursus tidak ditemukan.'; end if;
  if kc.status <> 'MENUNGGU' then raise exception 'Kursus ini sudah diproses.'; end if;
  if p_aksi = 'setuju' then update courses set status = 'DISETUJUI', alasan = null, reviewed_by = u.nama, reviewed_at = now() where id = kc.id;
  elsif p_aksi = 'tolak' then update courses set status = 'DITOLAK', alasan = left(nullif(trim(coalesce(p_alasan,'')),''),200), reviewed_by = u.nama, reviewed_at = now() where id = kc.id;
  else raise exception 'Aksi tidak valid.'; end if;
  if p_aksi = 'setuju' then
    perform private.notify_(kc.dibuat_oleh, 'kursus_disetujui', 'Kursus disetujui: '||kc.judul, 'Disetujui oleh '||u.nama, 'kursus', kc.id);
    perform private.notify_course_(kc, array[u.id, kc.dibuat_oleh], 'kursus_baru', 'Kursus baru: '||kc.judul, coalesce(nullif(left(kc.deskripsi,120),''),'Kursus baru dapat diikuti'), 'kursus', kc.id);
  else
    perform private.notify_(kc.dibuat_oleh, 'kursus_ditolak', 'Kursus ditolak: '||kc.judul, coalesce('Alasan: '||nullif(trim(coalesce(p_alasan,'')),''), 'Ditolak oleh '||u.nama), 'kursus', kc.id);
  end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.review_event(p_device text, p_id bigint, p_aksi text, p_alasan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); e events;
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menyetujui atau menolak event.'; end if;
  select * into e from events where id = p_id for update;
  if not found then raise exception 'Event tidak ditemukan.'; end if;
  if e.status <> 'MENUNGGU' then raise exception 'Event ini sudah diproses.'; end if;
  if p_aksi = 'setuju' then
    update events set status = 'DISETUJUI', alasan = null, reviewed_by = u.nama, reviewed_at = now() where id = e.id;
  elsif p_aksi = 'tolak' then
    update events set status = 'DITOLAK', alasan = left(nullif(trim(coalesce(p_alasan,'')),''),200),
           reviewed_by = u.nama, reviewed_at = now() where id = e.id;
  else raise exception 'Aksi tidak valid.'; end if;
  if p_aksi = 'setuju' then
    perform private.notify_(e.dibuat_oleh, 'event_disetujui', 'Event disetujui: '||e.judul, 'Disetujui oleh '||u.nama, 'event', e.id);
    perform private.notify_role_(array['pelatih','pengurus','peserta'], array[u.id, e.dibuat_oleh], 'event_baru', 'Event baru: '||e.judul, 'Mulai '||to_char(e.mulai,'DD-MM-YYYY')||coalesce(' · '||e.lokasi,''), 'event', e.id);
  else
    perform private.notify_(e.dibuat_oleh, 'event_ditolak', 'Event ditolak: '||e.judul, coalesce('Alasan: '||nullif(trim(coalesce(p_alasan,'')),''), 'Ditolak oleh '||u.nama), 'event', e.id);
  end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.review_meeting(p_device text, p_id bigint, p_aksi text, p_alasan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); km course_meetings;
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menyetujui atau menolak.'; end if;
  select * into km from course_meetings where id = p_id for update;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if km.status <> 'MENUNGGU' then raise exception 'Pertemuan ini sudah diproses.'; end if;
  if p_aksi = 'setuju' then update course_meetings set status = 'DISETUJUI', alasan = null, reviewed_by = u.nama, reviewed_at = now() where id = km.id;
  elsif p_aksi = 'tolak' then update course_meetings set status = 'DITOLAK', alasan = left(nullif(trim(coalesce(p_alasan,'')),''),200), reviewed_by = u.nama, reviewed_at = now() where id = km.id;
  else raise exception 'Aksi tidak valid.'; end if;
  declare kc courses; begin
    select * into kc from courses where id = km.course_id;
    if p_aksi = 'setuju' then
      perform private.notify_(km.dibuat_oleh, 'pertemuan_disetujui', 'Pertemuan disetujui: '||kc.judul||' – Pertemuan '||km.nomor, 'Disetujui oleh '||u.nama, 'pertemuan', km.id);
      perform private.notify_course_(kc, array[u.id, km.dibuat_oleh], 'pertemuan_baru', 'Pertemuan baru: '||kc.judul||' – Pertemuan '||km.nomor, km.judul, 'pertemuan', km.id);
    else
      perform private.notify_(km.dibuat_oleh, 'pertemuan_ditolak', 'Pertemuan ditolak: '||kc.judul||' – Pertemuan '||km.nomor, coalesce('Alasan: '||nullif(trim(coalesce(p_alasan,'')),''), 'Ditolak oleh '||u.nama), 'pertemuan', km.id);
    end if;
  end;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.review_registration(p_device text, p_id bigint, p_aksi text, p_angkatan text DEFAULT NULL::text, p_alasan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); r registrations;
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat menyetujui atau menolak pendaftaran.'; end if;
  select * into r from registrations where id = p_id for update;
  if not found then raise exception 'Pendaftaran tidak ditemukan.'; end if;
  if r.status <> 'MENUNGGU' then raise exception 'Pendaftaran ini sudah diproses.'; end if;
  if p_aksi = 'setuju' then
    if coalesce(p_angkatan, '') !~ '^\d{2}$' then raise exception 'Angkatan harus 2 digit angka (mis. 20).'; end if;
    update registrations set status = 'DISETUJUI', angkatan = p_angkatan, reviewed_by = u.nama, reviewed_at = now() where id = r.id;
  elsif p_aksi = 'tolak' then
    update registrations set status = 'DITOLAK', alasan = left(nullif(trim(coalesce(p_alasan,'')), ''), 200),
           reviewed_by = u.nama, reviewed_at = now() where id = r.id;
  else raise exception 'Aksi tidak valid.'; end if;
  if p_aksi = 'setuju' then
    perform private.notify_role_(array['pengurus'], '{}'::uuid[], 'pendaftaran_disetujui', 'Menunggu aktivasi: '||r.nama, 'Disetujui oleh '||u.nama, 'pendaftaran', r.id);
  end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.save_assignment(p_device text, p_meeting bigint, p_judul text, p_instruksi text DEFAULT NULL::text, p_tenggat text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings; v_m bigint; v_t timestamptz;
begin
  v_m := coalesce(p_meeting, (select meeting_id from assignments where id = p_id));
  select * into km from course_meetings where id = v_m;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat mengubah tugas pertemuan ini.'; end if;
  if length(trim(coalesce(p_judul,''))) < 3 or length(p_judul) > 120 then raise exception 'Judul tugas 3–120 karakter.'; end if;
  v_t := case when coalesce(p_tenggat,'') = '' then null else p_tenggat::timestamp at time zone 'Asia/Jakarta' end;
  if p_id is null then
    insert into assignments (meeting_id, judul, instruksi, tenggat)
    values (v_m, trim(p_judul), left(nullif(trim(coalesce(p_instruksi,'')),''),2000), v_t);
  else
    update assignments set judul = trim(p_judul), instruksi = left(nullif(trim(coalesce(p_instruksi,'')),''),2000), tenggat = v_t where id = p_id;
  end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.save_course(p_device text, p_judul text, p_deskripsi text DEFAULT NULL::text, p_divisi bigint DEFAULT NULL::bigint, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); kc courses;
begin
  if length(trim(coalesce(p_judul,''))) < 3 or length(p_judul) > 120 then raise exception 'Nama kursus 3–120 karakter.'; end if;
  if p_divisi is not null and not exists (select 1 from divisions where id = p_divisi) then raise exception 'Divisi tidak ditemukan.'; end if;
  if p_id is null then
    insert into courses (judul, deskripsi, divisi_id, status, dibuat_oleh, dibuat_nama, reviewed_by, reviewed_at)
    values (trim(p_judul), left(nullif(trim(coalesce(p_deskripsi,'')),''),1000), p_divisi,
            case when u.role = 'pelatih' then 'DISETUJUI' else 'MENUNGGU' end, u.id, u.nama,
            case when u.role = 'pelatih' then u.nama end, case when u.role = 'pelatih' then now() end)
    returning * into kc;
    if kc.status = 'MENUNGGU' then
      perform private.notify_role_(array['pelatih'], array[u.id], 'kursus_ajuan', 'Pengajuan kursus: '||kc.judul, 'Diajukan oleh '||u.nama, 'kursus', kc.id);
    else
      perform private.notify_course_(kc, array[u.id], 'kursus_baru', 'Kursus baru: '||kc.judul, coalesce(nullif(left(kc.deskripsi,120),''),'Kursus baru dapat diikuti'), 'kursus', kc.id);
    end if;
    return jsonb_build_object('id', kc.id, 'status', kc.status);
  end if;
  select * into kc from courses where id = p_id for update;
  if not found then raise exception 'Kursus tidak ditemukan.'; end if;
  if not private.can_edit_(u, kc.status, kc.dibuat_oleh) then raise exception 'Anda tidak dapat mengubah kursus ini.'; end if;
  update courses set judul = trim(p_judul), deskripsi = left(nullif(trim(coalesce(p_deskripsi,'')),''),1000), divisi_id = p_divisi,
         status = case when u.role = 'pelatih' then status else 'MENUNGGU' end,
         alasan = case when u.role = 'pelatih' then alasan else null end
   where id = kc.id returning * into kc;
  if u.role <> 'pelatih' then
    perform private.notify_role_(array['pelatih'], array[u.id], 'kursus_ajuan', 'Pengajuan kursus (revisi): '||kc.judul, 'Diajukan oleh '||u.nama, 'kursus', kc.id);
  end if;
  return jsonb_build_object('id', kc.id, 'status', kc.status);
end $function$
;

CREATE OR REPLACE FUNCTION public.save_division(p_device text, p_nama text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device);
begin
  if u.role <> 'pelatih' then raise exception 'Hanya pelatih yang dapat mengelola divisi.'; end if;
  if coalesce(trim(p_nama),'') = '' then raise exception 'Nama divisi wajib diisi.'; end if;
  begin
    if p_id is null then insert into divisions (nama) values (trim(p_nama));
    else update divisions set nama = trim(p_nama) where id = p_id; end if;
  exception when unique_violation then raise exception 'Nama divisi sudah ada.'; end;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.save_event(p_device text, p_judul text, p_mulai date, p_selesai date DEFAULT NULL::date, p_lokasi text DEFAULT NULL::text, p_deskripsi text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); e events;
begin
  if length(trim(coalesce(p_judul,''))) < 3 or length(p_judul) > 120 then raise exception 'Nama event 3–120 karakter.'; end if;
  if p_mulai is null then raise exception 'Tanggal mulai wajib diisi.'; end if;
  if p_selesai is not null and p_selesai < p_mulai then raise exception 'Tanggal selesai tidak boleh sebelum tanggal mulai.'; end if;

  if p_id is null then
    insert into events (judul, deskripsi, lokasi, mulai, selesai, status, dibuat_oleh, dibuat_nama, reviewed_by, reviewed_at)
    values (trim(p_judul), left(nullif(trim(coalesce(p_deskripsi,'')),''),1000), left(nullif(trim(coalesce(p_lokasi,'')),''),150),
            p_mulai, p_selesai,
            case when u.role = 'pelatih' then 'DISETUJUI' else 'MENUNGGU' end,   -- pelatih langsung, pengurus perlu approval
            u.id, u.nama,
            case when u.role = 'pelatih' then u.nama end, case when u.role = 'pelatih' then now() end)
    returning * into e;
    if e.status = 'MENUNGGU' then
      perform private.notify_role_(array['pelatih'], array[u.id], 'event_ajuan', 'Pengajuan event: '||e.judul, 'Diajukan oleh '||u.nama, 'event', e.id);
    else
      perform private.notify_role_(array['pelatih','pengurus','peserta'], array[u.id], 'event_baru', 'Event baru: '||e.judul, 'Mulai '||to_char(e.mulai,'DD-MM-YYYY')||coalesce(' · '||e.lokasi,''), 'event', e.id);
    end if;
    return jsonb_build_object('id', e.id, 'status', e.status);
  end if;

  select * into e from events where id = p_id for update;
  if not found then raise exception 'Event tidak ditemukan.'; end if;
  if u.role <> 'pelatih' and (e.dibuat_oleh is distinct from u.id or e.status = 'DISETUJUI') then
    raise exception 'Anda tidak dapat mengubah event ini.'; end if;
  update events set judul = trim(p_judul), mulai = p_mulai, selesai = p_selesai,
         lokasi = left(nullif(trim(coalesce(p_lokasi,'')),''),150),
         deskripsi = left(nullif(trim(coalesce(p_deskripsi,'')),''),1000),
         status = case when u.role = 'pelatih' then status else 'MENUNGGU' end,   -- revisi pengurus diajukan ulang
         alasan = case when u.role = 'pelatih' then alasan else null end
   where id = e.id returning * into e;
  if u.role <> 'pelatih' then
    perform private.notify_role_(array['pelatih'], array[u.id], 'event_ajuan', 'Pengajuan event (revisi): '||e.judul, 'Diajukan oleh '||u.nama, 'event', e.id);
  end if;
  return jsonb_build_object('id', e.id, 'status', e.status);
end $function$
;

CREATE OR REPLACE FUNCTION public.save_item(p_device text, p_meeting bigint, p_jenis text, p_judul text, p_isi text DEFAULT NULL::text, p_url text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings; v_m bigint;
begin
  v_m := coalesce(p_meeting, (select meeting_id from course_items where id = p_id));
  select * into km from course_meetings where id = v_m;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat mengubah materi pertemuan ini.'; end if;
  if length(trim(coalesce(p_judul,''))) < 2 or length(p_judul) > 120 then raise exception 'Judul materi 2–120 karakter.'; end if;
  if p_jenis = 'TAUTAN' then
    if coalesce(p_url,'') !~ '^https://[^\s]{4,480}$' then raise exception 'Tautan harus diawali https:// dan tanpa spasi.'; end if;
  elsif p_jenis = 'TEKS' then
    if length(trim(coalesce(p_isi,''))) = 0 or length(p_isi) > 5000 then raise exception 'Isi teks wajib diisi (maks. 5000 karakter).'; end if;
  else raise exception 'Jenis materi tidak valid.'; end if;
  if p_id is null then
    insert into course_items (meeting_id, urut, jenis, judul, isi, url)
    values (v_m, (select coalesce(max(urut), 0) + 1 from course_items where meeting_id = v_m), p_jenis, trim(p_judul),
            case when p_jenis = 'TEKS' then trim(p_isi) end, case when p_jenis = 'TAUTAN' then p_url end);
  else
    update course_items set jenis = p_jenis, judul = trim(p_judul),
           isi = case when p_jenis = 'TEKS' then trim(p_isi) end, url = case when p_jenis = 'TAUTAN' then p_url end
     where id = p_id;
  end if;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.save_meeting(p_device text, p_course bigint, p_judul text, p_nomor integer DEFAULT NULL::integer, p_deskripsi text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); km course_meetings; v_course bigint; v_no int;
begin
  if length(trim(coalesce(p_judul,''))) < 3 or length(p_judul) > 120 then raise exception 'Judul pertemuan 3–120 karakter.'; end if;
  if p_nomor is not null and p_nomor < 1 then raise exception 'Nomor pertemuan minimal 1.'; end if;
  if p_id is null then
    if not exists (select 1 from courses where id = p_course) then raise exception 'Kursus tidak ditemukan.'; end if;
    v_no := coalesce(p_nomor, (select coalesce(max(nomor), 0) + 1 from course_meetings where course_id = p_course));
    begin
      insert into course_meetings (course_id, nomor, judul, deskripsi, status, dibuat_oleh, dibuat_nama, reviewed_by, reviewed_at)
      values (p_course, v_no, trim(p_judul), left(nullif(trim(coalesce(p_deskripsi,'')),''),1000),
              case when u.role = 'pelatih' then 'DISETUJUI' else 'MENUNGGU' end, u.id, u.nama,
              case when u.role = 'pelatih' then u.nama end, case when u.role = 'pelatih' then now() end)
      returning * into km;
    exception when unique_violation then raise exception 'Nomor pertemuan % sudah dipakai di kursus ini.', v_no; end;
    declare kc courses; begin
      select * into kc from courses where id = km.course_id;
      if km.status = 'MENUNGGU' then
        perform private.notify_role_(array['pelatih'], array[u.id], 'pertemuan_ajuan', 'Pengajuan pertemuan: '||kc.judul||' – Pertemuan '||km.nomor, 'Diajukan oleh '||u.nama, 'kursus', kc.id);
      else
        perform private.notify_course_(kc, array[u.id], 'pertemuan_baru', 'Pertemuan baru: '||kc.judul||' – Pertemuan '||km.nomor, km.judul, 'pertemuan', km.id);
      end if;
    end;
    return jsonb_build_object('id', km.id, 'status', km.status);
  end if;
  select * into km from course_meetings where id = p_id for update;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if not private.can_edit_(u, km.status, km.dibuat_oleh) then raise exception 'Anda tidak dapat mengubah pertemuan ini.'; end if;
  begin
    update course_meetings set judul = trim(p_judul), deskripsi = left(nullif(trim(coalesce(p_deskripsi,'')),''),1000),
           nomor = coalesce(p_nomor, nomor),
           status = case when u.role = 'pelatih' then status else 'MENUNGGU' end,
           alasan = case when u.role = 'pelatih' then alasan else null end
     where id = km.id returning * into km;
  exception when unique_violation then raise exception 'Nomor pertemuan sudah dipakai di kursus ini.'; end;
  if u.role <> 'pelatih' then
    declare kc courses; begin
      select * into kc from courses where id = km.course_id;
      perform private.notify_role_(array['pelatih'], array[u.id], 'pertemuan_ajuan', 'Pengajuan pertemuan (revisi): '||kc.judul||' – Pertemuan '||km.nomor, 'Diajukan oleh '||u.nama, 'kursus', kc.id);
    end;
  end if;
  return jsonb_build_object('id', km.id, 'status', km.status);
end $function$
;

CREATE OR REPLACE FUNCTION public.save_member(p_device text, p_nama text, p_role text, p_angkatan text DEFAULT NULL::text, p_password text DEFAULT NULL::text, p_divisi bigint DEFAULT NULL::bigint, p_nik text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); x profiles; pw text; pref text; seq int; v_nik text;
begin
  if coalesce(trim(p_nama),'') = '' then raise exception 'Nama wajib diisi.'; end if;
  if p_role not in ('pelatih','pengurus','peserta') then raise exception 'Role tidak valid.'; end if;
  if u.role <> 'pelatih' and p_role <> 'peserta' then raise exception 'Pengurus hanya dapat mengelola peserta.'; end if;
  if p_divisi is not null and not exists (select 1 from divisions where id = p_divisi) then
    raise exception 'Divisi tidak ditemukan.'; end if;

  if p_nik is not null then                                   -- ubah data anggota
    select * into x from profiles where nik = p_nik;
    if not found then raise exception 'Anggota tidak ditemukan.'; end if;
    if u.role <> 'pelatih' and x.role <> 'peserta' then raise exception 'Anda tidak punya akses.'; end if;
    update profiles set nama = trim(p_nama), role = p_role, divisi_id = p_divisi where id = x.id;
    return '{}'::jsonb;
  end if;

  if coalesce(p_angkatan,'') !~ '^\d{2}$' then raise exception 'Angkatan harus 2 digit angka (mis. 20).'; end if;
  perform pg_advisory_xact_lock(hashtext('gen_nik'));         -- cegah NIK kembar saat input bersamaan
  pref := to_char(private.jkt_today(), 'YYYY') || p_angkatan;
  select coalesce(max(substr(nik, length(pref) + 1)::int), 0) + 1 into seq
    from profiles where nik ~ ('^' || pref || '\d{3}$');
  if seq > 999 then raise exception 'Urutan NIK untuk angkatan ini sudah penuh (maks. 999).'; end if;
  v_nik := pref || lpad(seq::text, 3, '0');

  pw := coalesce(nullif(p_password,''), (floor(random()*900000)+100000)::int::text);
  if length(pw) < 6 then raise exception 'Password minimal 6 karakter.'; end if;
  perform private.create_user_(v_nik, trim(p_nama), p_role, pw);
  update profiles set divisi_id = p_divisi where nik = v_nik;
  return jsonb_build_object('nik', v_nik, 'password', pw);
end $function$
;

CREATE OR REPLACE FUNCTION public.set_divisi(p_device text, p_nik text, p_divisi bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.staff_(p_device); x profiles;
begin
  select * into x from profiles where nik = p_nik;
  if not found or (u.role <> 'pelatih' and x.role <> 'peserta') then
    raise exception 'Pengguna tidak ditemukan atau tidak punya akses.'; end if;
  if p_divisi is not null and not exists (select 1 from divisions where id = p_divisi) then
    raise exception 'Divisi tidak ditemukan.'; end if;
  update profiles set divisi_id = p_divisi where id = x.id;
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.submit_assignment(p_device text, p_id bigint, p_link text, p_catatan text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u profiles := private.me_(p_device); ka assignments; km course_meetings; kc courses; v_link text := trim(coalesce(p_link,''));
begin
  if u.role = 'pelatih' then raise exception 'Pelatih tidak mengumpulkan tugas.'; end if;
  select * into ka from assignments where id = p_id;
  if found then select * into km from course_meetings where id = ka.meeting_id; end if;
  if found then select * into kc from courses where id = km.course_id; end if;
  if not found or km.status <> 'DISETUJUI' or kc.status <> 'DISETUJUI' or not private.can_course_(u, kc) then
    raise exception 'Tugas tidak tersedia.'; end if;
  if v_link !~ '^https://(drive\.google\.com/(file/d/|open\?id=|uc\?)|drive\.usercontent\.google\.com/download\?|docs\.google\.com/(document|presentation|spreadsheets|forms)/d/)[^\s]{8,255}$' then
    raise exception 'Gunakan link file Google Drive (bukan folder), contoh: https://drive.google.com/file/d/…/view'; end if;
  if exists (select 1 from submissions where assignment_id = ka.id and user_id = u.id and nilai is not null) then
    raise exception 'Tugas sudah dinilai dan tidak dapat diubah.'; end if;
  insert into submissions (assignment_id, user_id, link, catatan)
  values (ka.id, u.id, v_link, left(nullif(trim(coalesce(p_catatan,'')),''),300))
  on conflict (assignment_id, user_id) do update set link = excluded.link, catatan = excluded.catatan, dikumpulkan_at = now();
  perform private.notify_role_(array['pelatih'], array[u.id], 'tugas_masuk', 'Tugas dikumpulkan: '||ka.judul, u.nama||' · '||kc.judul||' – Pertemuan '||km.nomor, 'tugas', km.id);
  return '{}'::jsonb;
end $function$
;

CREATE OR REPLACE FUNCTION public.submit_registration(p_nama text, p_hp text, p_divisi bigint, p_catatan text DEFAULT NULL::text, p_website text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare hp text := regexp_replace(coalesce(p_hp, ''), '\D', '', 'g');
begin
  if coalesce(p_website, '') <> '' then return jsonb_build_object('ok', true); end if;   -- honeypot anti-bot
  if length(trim(coalesce(p_nama, ''))) < 3 or length(p_nama) > 100 then raise exception 'Nama minimal 3 karakter.'; end if;
  if p_nama ~* '(https?://|www\.|<|>)' then raise exception 'Nama tidak valid.'; end if;
  if coalesce(p_catatan, '') ~* '(https?://|www\.|<|>)' then raise exception 'Catatan tidak boleh berisi tautan.'; end if;
  if hp ~ '^0' then hp := '62' || substr(hp, 2); end if;
  if hp !~ '^62\d{8,13}$' then raise exception 'Nomor WhatsApp tidak valid (contoh: 08123456789).'; end if;
  if p_divisi is null or not exists (select 1 from divisions where id = p_divisi) then raise exception 'Pilih divisi.'; end if;
  if (select count(*) from registrations where status = 'MENUNGGU') >= 300 then
    raise exception 'Pendaftaran sedang penuh. Hubungi pengurus.'; end if;
  perform private.rate_limit_('reg:all', 30, interval '10 minutes', 'Pendaftaran sedang ramai. Coba lagi dalam beberapa menit.');
  perform private.rate_limit_('reg:day', 150, interval '1 day', 'Batas pendaftaran harian tercapai. Coba lagi besok atau hubungi pengurus.');
  if private.client_ip_() is not null then
    perform private.rate_limit_('reg:ip:' || private.client_ip_(), 5, interval '1 hour', 'Terlalu banyak pendaftaran dari jaringan ini. Coba lagi nanti.');
  end if;
  begin
    insert into registrations (nama, hp, divisi_id, catatan)
    values (trim(p_nama), hp, p_divisi, left(nullif(trim(coalesce(p_catatan,'')), ''), 300));
    perform private.notify_role_(array['pelatih'], '{}'::uuid[], 'pendaftaran_baru', 'Pendaftaran baru: '||trim(p_nama), 'Divisi '||coalesce((select nama from divisions where id = p_divisi),'-')||' · WA …'||right(hp,4), 'pendaftaran', null);
  exception when unique_violation then
    raise exception 'Nomor ini sudah terdaftar dan sedang diproses.';
  end;
  return jsonb_build_object('ok', true);
end $function$
;

COMMIT;
