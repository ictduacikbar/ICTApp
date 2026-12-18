/**
 * ICT App - Cloudflare Worker proxy v2.5.1 (hardened) — PATCHED: website dinamis (fase 2)
 *
 * Perubahan pada patch ini (ditandai komentar "PATCH:"):
 *   1. RPC website ditambahkan ke RPC_ALLOW (6 fungsi) dan RPC_PUBLIC (3 fungsi publik).
 *   2. Endpoint upload media  : POST   /api/website/upload   (JWT + device + role pengurus/pelatih, R2 binding MEDIA).
 *   3. Endpoint hapus media   : DELETE /api/website/media    (JWT + device, key divalidasi regex ketat).
 *   4. Rate limit upload khusus: maksimum 20 upload per IP per jam (selain batas umum yang sudah ada).
 *
 * Variabel (Settings > Variables and Secrets) — sama seperti versi produksi sebelumnya:
 *   SUPABASE_URL      mis. https://pmcvcymtexbenufozqys.supabase.co   (Secret)
 *   SUPABASE_KEY      publishable/anon key                              (Secret)
 *   ALLOWED_ORIGINS   mis. https://namauser.github.io  (pisahkan koma; kosong = tidak dibatasi)
 * PATCH: variabel baru opsional untuk basis URL publik media R2:
 *   MEDIA_BASE_URL    mis. https://media.ictclubsmkn2cikbar.web.id    (fallback ke konstanta bila kosong)
 * Opsional: binding "RATE_LIMITER" (Workers Rate Limiting) bila ingin batas lintas-isolate.
 * PATCH: binding baru yang wajib ada untuk upload/hapus media:
 *   MEDIA             R2 bucket binding -> bucket "ictclub-website-media"
 */
const PLACEHOLDER = 'public-anon-key-placeholder';
const RPC_ALLOW = new Set(['activate_registration', 'add_event_members', 'change_password', 'claim_device', 'close_gate', 'course_detail', 'delete_assignment', 'delete_course', 'delete_division', 'delete_event', 'delete_item', 'delete_meeting', 'delete_notifications', 'do_absen', 'event_candidates', 'event_choice', 'event_detail', 'events_range', 'get_state', 'grade_submission', 'group_by_divisi', 'group_games', 'list_attendance', 'list_courses', 'list_divisions', 'list_events', 'list_members', 'list_notifications', 'list_registrations', 'list_submissions', 'list_unpaid', 'live_status', 'mark_meeting_done', 'mark_notifications_read', 'meeting_detail', 'member_action', 'my_bills', 'my_grades', 'open_gate', 'pay_bill', 'public_divisions', 'remove_event_member', 'report', 'report_kehadiran', 'review_course', 'review_event', 'review_meeting', 'review_registration', 'save_assignment', 'save_course', 'save_division', 'save_event', 'save_item', 'save_meeting', 'save_member', 'set_divisi', 'submit_assignment', 'submit_registration',
  // PATCH: RPC website dinamis (6 fungsi) — dipanggil dari ICTApp (admin) maupun website publik.
  'website_public_positions', 'website_public_gallery', 'website_public_categories', 'website_admin_list', 'website_admin_save', 'website_admin_delete']);
const RPC_PUBLIC = new Set(['public_divisions', 'submit_registration',
  // PATCH: RPC website publik — boleh tanpa login, seperti public_divisions.
  'website_public_positions', 'website_public_gallery', 'website_public_categories']);
const AUTH_ALLOW = new Set(['/auth/v1/token', '/auth/v1/logout', '/auth/v1/user']);
const MAX_BODY = 40000;
const mem = new Map();

// PATCH: konstanta endpoint media website.
const MEDIA_BASE_URL_FALLBACK = 'https://media.ictclubsmkn2cikbar.web.id'; // dipakai bila env.MEDIA_BASE_URL tidak diisi
const MAX_UPLOAD_BYTES = 2 * 1024 * 1024;                                   // 2 MB setelah diterima Worker
const UPLOAD_LIMIT_PER_HOUR = 20;                                          // maksimum upload per IP per jam
// PATCH: tipe file yang diizinkan, dipetakan ke ekstensi dan magic bytes awal body.
const IMAGE_TYPES = {
  'image/jpeg': { ext: 'jpg', magic: [0xFF, 0xD8] },
  'image/png':  { ext: 'png', magic: [0x89, 0x50, 0x4E, 0x47] },
  'image/webp': { ext: 'webp', magic: [0x52, 0x49, 0x46, 0x46] }            // "RIFF" (header container WebP)
};
// PATCH: whitelist prefix object key R2 dan regex validasi key untuk hapus media.
const MEDIA_PREFIXES = { pengurus: 'pengurus', galeri: 'galeri' };
const MEDIA_KEY_RE = /^(pengurus|galeri)\/[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+$/;

const json = (o, status, extra = {}) => new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store', ...extra } });

async function allow(env, key, limit, sec) {
  if (env.RATE_LIMITER) { try { const { success } = await env.RATE_LIMITER.limit({ key }); if (!success) return false } catch (e) { } }
  const now = Date.now(), e = mem.get(key);
  if (!e || now > e.t) { mem.set(key, { n: 1, t: now + sec * 1000 }); if (mem.size > 5000) for (const [k, v] of mem) if (now > v.t) mem.delete(k); return true }
  return ++e.n <= limit;
}
function jwtSub(auth) { try { const p = auth.replace(/^Bearer\s+/i, '').split('.')[1]; return JSON.parse(atob(p.replace(/-/g, '+').replace(/_/g, '/'))).sub || null } catch (e) { return null } }

// PATCH: parse JWT dan pastikan token masih berlaku (exp > sekarang). Menolak token placeholder/kedaluwarsa.
function jwtPayload(auth) {
  try {
    const p = auth.replace(/^Bearer\s+/i, '').split('.')[1];
    const pad = p.replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(pad + '='.repeat((4 - pad.length % 4) % 4)));
  } catch (e) { return null }
}
function jwtValid(auth) {
  if (!auth || auth.includes(PLACEHOLDER)) return null;
  const payload = jwtPayload(auth);
  if (!payload || typeof payload.exp !== 'number' || payload.exp * 1000 < Date.now()) return null;
  return payload;
}

// PATCH: verifikasi otorisasi admin website di server: panggil RPC admin Supabase dengan JWT
// dan p_device milik klien. website_admin_list menolak anon/peserta/perangkat salah melalui
// private.website_ helper (SECURITY DEFINER), sehingga respons 2xx berarti akun aktif berperan
// pengurus/pelatih dengan perangkat terikat. Tidak ada service-role key yang dipakai di sini.
async function verifyWebsiteAdmin(cfg, auth, device, cors) {
  const payload = jwtValid(auth);
  if (!payload) return { error: json({ message: 'Sesi tidak valid.' }, 401, cors) };
  if (!device || device.length > 200) return { error: json({ message: 'Perangkat tidak valid.' }, 400, cors) };
  const h = new Headers();
  h.set('content-type', 'application/json');
  h.set('apikey', cfg.key);
  h.set('authorization', auth);                 // identitas pengguna diteruskan apa adanya, bukan akun istimewa
  try {
    const res = await fetch(cfg.url + '/rest/v1/rpc/website_admin_list', {
      method: 'POST', headers: h,
      body: JSON.stringify({ p_device: device, p_resource: 'categories', p_limit: 1, p_offset: 0 })
    });
    if (res.status !== 200) return { error: json({ message: 'Tidak diizinkan.' }, res.status === 403 || res.status === 401 ? 403 : 502, cors) };
    return {};
  } catch (e) {
    return { error: json({ message: 'Gagal memverifikasi akses.' }, 502, cors) };
  }
}

export default {
  async fetch(request, env) {
    const cfg = { url: (env.SUPABASE_URL || '').replace(/\/$/, ''), key: env.SUPABASE_KEY || '', origins: (env.ALLOWED_ORIGINS || '').split(',').map(s => s.trim()).filter(Boolean),
      // PATCH: basis URL publik media (bisa dioverride lewat variabel MEDIA_BASE_URL).
      mediaBase: (env.MEDIA_BASE_URL || MEDIA_BASE_URL_FALLBACK).replace(/\/$/, '') };
    const origin = request.headers.get('Origin') || '';
    const cors = {
      'Access-Control-Allow-Origin': cfg.origins.length ? (cfg.origins.includes(origin) ? origin : cfg.origins[0]) : '*', 'Vary': 'Origin',
      'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info, prefer, accept-profile, content-profile, x-supabase-api-version',
      'Access-Control-Allow-Methods': 'POST, GET, DELETE, OPTIONS', 'Access-Control-Max-Age': '86400'
    };
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (cfg.origins.length && !cfg.origins.includes(origin)) return json({ message: 'Not found' }, 404, cors);

    const url = new URL(request.url), path = url.pathname, ip = request.headers.get('CF-Connecting-IP') || '';

    // PATCH: endpoint media website — ditangani sebelum allowlist RPC karena bukan proxy Supabase.
    if (path === '/api/website/upload' || path === '/api/website/media') {
      if (!env.MEDIA) return json({ message: 'Not found' }, 404, cors);

      // PATCH: rate limit upload: 20 upload per IP per jam (berlaku untuk POST /api/website/upload).
      if (path === '/api/website/upload' && request.method === 'POST') {
        if (!(await allow(env, 'upload:' + ip, UPLOAD_LIMIT_PER_HOUR, 3600))) return json({ message: 'Terlalu banyak unggahan dari jaringan ini. Coba lagi nanti.' }, 429, { ...cors, 'Retry-After': '3600' });
      }

      // PATCH: verifikasi admin di server untuk kedua operasi media (upload dan hapus).
      // Device dibaca dari header x-device (dipakai ICTApp) atau query param ?device= sebagai cadangan.
      const auth = request.headers.get('Authorization') || '';
      const device = request.headers.get('x-device') || url.searchParams.get('device') || '';
      const verdict = await verifyWebsiteAdmin(cfg, auth, device, cors);
      if (verdict.error) return verdict.error;

      // PATCH: POST /api/website/upload — terima multipart/form-data berisi field "file".
      if (path === '/api/website/upload') {
        if (request.method !== 'POST') return json({ message: 'Not found' }, 404, cors);
        const contentType = (request.headers.get('content-type') || '').toLowerCase();
        if (!contentType.includes('multipart/form-data')) return json({ message: 'Kirim file sebagai multipart/form-data dengan field "file".' }, 400, cors);
        const prefixRaw = url.searchParams.get('prefix') || '';
        const prefix = MEDIA_PREFIXES[prefixRaw];
        if (!prefix) return json({ message: 'Prefix tidak valid. Gunakan ?prefix=pengurus atau ?prefix=galeri.' }, 400, cors);

        let form;
        try { form = await request.formData() } catch (e) { return json({ message: 'Body multipart tidak valid.' }, 400, cors) }
        const file = form.get('file');
        if (!file || typeof file === 'string') return json({ message: 'Field "file" wajib berisi file.' }, 400, cors);

        // PATCH: validasi jenis file dari Content-Type header DAN magic bytes awal body.
        const declaredType = (file.type || '').toLowerCase();
        const spec = IMAGE_TYPES[declaredType];
        if (!spec) return json({ message: 'Jenis file tidak didukung. Gunakan JPEG, PNG, atau WebP.' }, 415, cors);
        const bytes = new Uint8Array(await file.arrayBuffer());
        if (bytes.length === 0) return json({ message: 'File kosong.' }, 400, cors);
        if (bytes.length > MAX_UPLOAD_BYTES) return json({ message: 'Ukuran file melebihi 2 MB.' }, 413, cors);
        for (let i = 0; i < spec.magic.length; i++) if (bytes[i] !== spec.magic[i]) return json({ message: 'Isi file tidak sesuai jenis yang dinyatakan.' }, 415, cors);

        // PATCH: object key dibuat acak di server (UUID + slug dari nama file yang disanitasi),
        // bukan dari input pengguna secara langsung.
        const slug = String(form.get('slug') || file.name || 'foto').toLowerCase()
          .replace(/\.[a-z0-9]+$/, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40);
        const key = `${prefix}/${crypto.randomUUID()}${slug ? '-' + slug : ''}.${spec.ext}`;

        // PATCH: simpan ke R2 dengan httpMetadata Content-Type sesuai isi file yang sudah divalidasi.
        await env.MEDIA.put(key, bytes, { httpMetadata: { contentType: declaredType } });
        return json({ key, url: cfg.mediaBase + '/' + key }, 200, cors);
      }

      // PATCH: DELETE /api/website/media — body JSON {"key": "pengurus/xxx.jpg"}.
      if (request.method !== 'DELETE') return json({ message: 'Not found' }, 404, cors);
      let key = '';
      try { key = String((JSON.parse(await request.text()) || {}).key || '') } catch (e) { return json({ message: 'Body JSON tidak valid.' }, 400, cors) }
      // PATCH: hanya prefix pengurus/ atau galeri/ dan format key ketat yang boleh dihapus —
      // endpoint ini tidak dapat dipakai menghapus path R2 arbitrer.
      if (!MEDIA_KEY_RE.test(key)) return json({ message: 'Key media tidak valid.' }, 400, cors);
      await env.MEDIA.delete(key);
      return new Response(null, { status: 204, headers: cors });
    }

    const rpc = path.startsWith('/rest/v1/rpc/') ? path.slice('/rest/v1/rpc/'.length) : null;
    const isAuth = AUTH_ALLOW.has(path);
    // Hanya RPC dalam allowlist + endpoint auth tertentu. Root OpenAPI (/rest/v1/), tabel, storage, realtime: semua 404.
    if (!((rpc && RPC_ALLOW.has(rpc) && request.method === 'POST') || (isAuth && (request.method === 'POST' || (path === '/auth/v1/user' && request.method === 'GET'))))) return json({ message: 'Not found' }, 404, cors);

    const len = parseInt(request.headers.get('content-length') || '0', 10);
    if (len > MAX_BODY) return json({ message: 'Permintaan terlalu besar.' }, 413, cors);

    const tooMany = () => json({ message: 'Terlalu banyak permintaan. Coba lagi sebentar.' }, 429, { ...cors, 'Retry-After': '60' });
    let body = null;
    if (request.method === 'POST') body = await request.text();
    if (body && body.length > MAX_BODY) return json({ message: 'Permintaan terlalu besar.' }, 413, cors);

    if (!(await allow(env, 'ip:' + ip, 240, 60))) return tooMany();           // semua lalu lintas per IP
    const auth = request.headers.get('Authorization') || '';
    const sub = auth && !auth.includes(PLACEHOLDER) ? jwtSub(auth) : null;
    if (sub && !(await allow(env, 'u:' + sub, 120, 60))) return tooMany();    // per akun
    if (rpc === 'submit_registration' && !(await allow(env, 'reg:' + ip, 6, 3600))) return json({ message: 'Terlalu banyak pendaftaran dari jaringan ini. Coba lagi nanti.' }, 429, cors);
    if (path === '/auth/v1/token' && body) {
      let id = ''; try { id = String(JSON.parse(body).email || '').toLowerCase().slice(0, 80) } catch (e) { }
      if (!(await allow(env, 'login:ip:' + ip, 20, 300))) return tooMany();
      if (id && !(await allow(env, 'login:id:' + id, 8, 300))) return tooMany();
    }

    const h = new Headers();
    h.set('content-type', request.headers.get('content-type') || 'application/json');
    h.set('apikey', cfg.key);
    h.set('authorization', auth && !auth.includes(PLACEHOLDER) ? auth : 'Bearer ' + cfg.key);
    if (ip) h.set('x-client-ip', ip);           // dipakai batas pendaftaran per-IP di database
    if (rpc) { const p = request.headers.get('prefer'); if (p) h.set('prefer', p) }
    const res = await fetch(cfg.url + path + url.search, { method: request.method, headers: h, body });
    const out = new Headers(cors);
    out.set('content-type', res.headers.get('content-type') || 'application/json');
    out.set('cache-control', 'no-store'); out.set('x-content-type-options', 'nosniff');
    return new Response(res.body, { status: res.status, headers: out });
  }
};
