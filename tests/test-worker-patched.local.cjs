// Run from repo root: node --test tests/test-worker-patched.local.cjs
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { readFile } = require('node:fs/promises');
const { webcrypto } = require('node:crypto');

const originalFetch = globalThis.fetch;
const originalCrypto = globalThis.crypto;
let calls = [];
let upstreamStatus = 200;
let upstreamError = false;
globalThis.fetch = async (url, options) => {
  calls.push({ url, ...options });
  if (upstreamError) throw new Error('upstream unavailable');
  return new Response(upstreamStatus === 204 ? null : JSON.stringify({ upstream: true }), {
    status: upstreamStatus, headers: { 'content-type': 'application/json' },
  });
};
if (!globalThis.crypto) globalThis.crypto = webcrypto;
after(() => { globalThis.fetch = originalFetch; globalThis.crypto = originalCrypto; });

const workerPromise = readFile(require('node:path').join(__dirname, '..', 'scripts', 'worker-patched.js'), 'utf8')
  .then(source => import('data:text/javascript;base64,' + Buffer.from(source).toString('base64')))
  .then(module => module.default);
const token = 'Bearer x.' + Buffer.from(JSON.stringify({ sub: 'test-user', exp: Math.floor(Date.now() / 1000) + 3600 })).toString('base64url') + '.x';
let ip = 0;
function fixture() {
  calls = [];
  upstreamStatus = 200;
  upstreamError = false;
  const puts = [], deletes = [];
  const env = {
    SUPABASE_URL: 'https://supabase.invalid', SUPABASE_KEY: 'test-key',
    MEDIA_BASE_URL: 'https://media.invalid/', ALLOWED_ORIGINS: 'https://app.invalid',
    MEDIA: { async put(...args) { puts.push(args); }, async delete(...args) { deletes.push(args); } },
  };
  const headers = { origin: 'https://app.invalid', authorization: token, 'x-device': 'device-1', 'cf-connecting-ip': `192.0.2.${++ip}` };
  return { env, headers, puts, deletes };
}
async function run(path, init, env) {
  return (await workerPromise).fetch(new Request('https://worker.invalid' + path, init), env);
}
function form(bytes, type = 'image/png') {
  const data = new FormData();
  data.append('file', new Blob([new Uint8Array(bytes)], { type }), 'My Photo.png');
  return data;
}

test('delete media dinonaktifkan setelah otorisasi, tanpa operasi R2', async () => {
  const f = fixture();
  const res = await run('/api/website/media?key=galeri/example.png', { method: 'DELETE', headers: f.headers }, f.env);
  assert.equal(res.status, 503);
  assert.match((await res.json()).message, /dinonaktifkan/);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://supabase.invalid/rest/v1/rpc/website_admin_list');
  assert.deepEqual(JSON.parse(calls[0].body), { p_device: 'device-1', p_resource: 'categories', p_limit: 1, p_offset: 0 });
  assert.equal(calls[0].headers.get('authorization'), token);
  assert.equal(calls[0].headers.get('apikey'), 'test-key');
  assert.equal(res.headers.get('cache-control'), 'no-store');
  assert.equal(res.headers.get('access-control-allow-origin'), 'https://app.invalid');
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('delete selalu gagal aman untuk metode dan key apa pun setelah otorisasi', async () => {
  const f = fixture();
  const attempts = [
    ['DELETE', '/api/website/media'],
    ['DELETE', '/api/website/media?key=galeri/example.png'],
    ['DELETE', '/api/website/media?key=../../private/secret.png'],
    ['DELETE', '/api/website/media?key=https%3A%2F%2Fmedia.invalid%2Fgaleri%2Fexample.png'],
    ['GET', '/api/website/media?key=galeri/example.png'],
    ['POST', '/api/website/media', new URLSearchParams({ key: 'galeri/example.png' }).toString()],
    ['PUT', '/api/website/media', 'galeri/example.png'],
    ['PATCH', '/api/website/media', '{"key":"galeri/example.png"}'],
  ];
  for (const [method, path, body] of attempts) {
    const res = await run(path, { method, headers: f.headers, body }, f.env);
    assert.equal(res.status, 503, `${method} ${path}`);
    assert.match((await res.json()).message, /dinonaktifkan/);
  }
  assert.equal(calls.length, attempts.length);
  for (const call of calls) {
    assert.equal(call.url, 'https://supabase.invalid/rest/v1/rpc/website_admin_list');
    assert.equal(call.method, 'POST');
  }
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('delete tanpa sesi valid atau dengan akses ditolak tidak menyentuh R2', async () => {
  const f = fixture();
  let res = await run('/api/website/media', { method: 'DELETE', headers: { ...f.headers, authorization: 'Bearer invalid' } }, f.env);
  assert.equal(res.status, 401);
  assert.equal(calls.length, 0);
  upstreamStatus = 403;
  res = await run('/api/website/media', { method: 'DELETE', headers: f.headers }, f.env);
  assert.equal(res.status, 403);
  assert.equal(calls.length, 1);
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('delete menolak sesi dan perangkat tidak valid sebelum memanggil upstream', async () => {
  const f = fixture();
  const expired = 'Bearer x.' + Buffer.from(JSON.stringify({ sub: 'test-user', exp: 1 })).toString('base64url') + '.x';
  const cases = [
    [{ ...f.headers, authorization: '' }, 401],
    [{ ...f.headers, authorization: 'Bearer public-anon-key-placeholder' }, 401],
    [{ ...f.headers, authorization: expired }, 401],
    [{ ...f.headers, 'x-device': '' }, 400],
    [{ ...f.headers, 'x-device': 'x'.repeat(201) }, 400],
  ];
  for (const [headers, status] of cases) {
    const res = await run('/api/website/media?key=galeri/example.png', { method: 'DELETE', headers }, f.env);
    assert.equal(res.status, status);
  }
  assert.deepEqual(calls, []);
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('delete gagal aman saat otorisasi upstream gagal atau tidak tersedia', async () => {
  const f = fixture();
  for (const [status, expected] of [[401, 403], [403, 403], [500, 502], [204, 502]]) {
    upstreamStatus = status;
    const res = await run('/api/website/media?key=galeri/example.png', { method: 'DELETE', headers: f.headers }, f.env);
    assert.equal(res.status, expected, `upstream ${status}`);
  }
  upstreamError = true;
  const res = await run('/api/website/media?key=galeri/example.png', { method: 'DELETE', headers: f.headers }, f.env);
  assert.equal(res.status, 502);
  assert.equal(calls.length, 5);
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('delete menolak origin asing dan binding hilang; preflight tidak menghapus', async () => {
  const f = fixture();
  let res = await run('/api/website/media?key=galeri/example.png', { method: 'DELETE', headers: { ...f.headers, origin: 'https://evil.invalid' } }, f.env);
  assert.equal(res.status, 404);
  res = await run('/api/website/media', { method: 'OPTIONS', headers: f.headers }, f.env);
  assert.equal(res.status, 204);
  assert.match(res.headers.get('access-control-allow-methods'), /DELETE/);
  res = await run('/api/website/media', { method: 'DELETE', headers: f.headers }, { ...f.env, MEDIA: undefined });
  assert.equal(res.status, 404);
  assert.deepEqual(calls, []);
  assert.deepEqual(f.deletes, []);
  assert.deepEqual(f.puts, []);
});

test('upload PNG valid tetap menyimpan bytes dan metadata', async () => {
  const f = fixture();
  const bytes = [0x89, 0x50, 0x4e, 0x47, 1, 2];
  const res = await run('/api/website/upload?prefix=galeri', { method: 'POST', headers: f.headers, body: form(bytes) }, f.env);
  assert.equal(res.status, 200);
  const result = await res.json();
  assert.match(result.key, /^galeri\/[a-f0-9-]+-my-photo\.png$/);
  assert.equal(result.url, 'https://media.invalid/' + result.key);
  assert.equal(f.puts.length, 1);
  assert.equal(f.puts[0][0], result.key);
  assert.deepEqual([...f.puts[0][1]], bytes);
  assert.deepEqual(f.puts[0][2], { httpMetadata: { contentType: 'image/png' } });
  assert.deepEqual(f.deletes, []);
  assert.equal(calls.length, 1);
});

test('upload menolak isi palsu dan prefix tidak valid tanpa menulis R2', async () => {
  const f = fixture();
  let res = await run('/api/website/upload?prefix=galeri', { method: 'POST', headers: f.headers, body: form([1, 2, 3]) }, f.env);
  assert.equal(res.status, 415);
  res = await run('/api/website/upload?prefix=lain', { method: 'POST', headers: f.headers, body: form([0x89, 0x50, 0x4e, 0x47]) }, f.env);
  assert.equal(res.status, 400);
  assert.deepEqual(f.puts, []);
});

test('proxy RPC publik meneruskan request dan membatasi respons', async () => {
  const f = fixture();
  const headers = { ...f.headers, authorization: 'Bearer public-anon-key-placeholder', 'content-type': 'application/json', prefer: 'return=representation' };
  const res = await run('/rest/v1/rpc/website_public_gallery?select=*', { method: 'POST', headers, body: '{"x":1}' }, f.env);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { upstream: true });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://supabase.invalid/rest/v1/rpc/website_public_gallery?select=*');
  assert.equal(calls[0].method, 'POST');
  assert.equal(calls[0].body, '{"x":1}');
  assert.equal(calls[0].headers.get('apikey'), 'test-key');
  assert.equal(calls[0].headers.get('authorization'), 'Bearer test-key');
  assert.equal(calls[0].headers.get('prefer'), 'return=representation');
  assert.equal(calls[0].headers.get('x-client-ip'), f.headers['cf-connecting-ip']);
  assert.equal(res.headers.get('cache-control'), 'no-store');
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(res.headers.get('access-control-allow-origin'), 'https://app.invalid');
});

test('tujuh RPC voting diteruskan dengan identitas dan body; metode lain ditolak', async () => {
  const f = fixture();
  const names = ['voting_list', 'voting_detail', 'voting_save', 'voting_cast', 'voting_close', 'voting_delete', 'voting_named_ballots'];
  const body = JSON.stringify({ p_device: 'device-1', p_id: 42 });
  for (const name of names) {
    const path = '/rest/v1/rpc/' + name;
    const res = await run(path, { method: 'POST', headers: f.headers, body }, f.env);
    assert.equal(res.status, 200, name);
    const call = calls.at(-1);
    assert.equal(call.url, 'https://supabase.invalid' + path);
    assert.equal(call.method, 'POST');
    assert.equal(call.body, body);
    assert.equal(call.headers.get('authorization'), token);
    assert.equal(call.headers.get('apikey'), 'test-key');
    const rejected = await run(path, { method: 'GET', headers: f.headers }, f.env);
    assert.equal(rejected.status, 404, name);
  }
  assert.equal(calls.length, names.length);
});

test('proxy menolak endpoint tidak diizinkan dan origin asing tanpa fetch', async () => {
  const f = fixture();
  let res = await run('/rest/v1/private_table', { headers: f.headers }, f.env);
  assert.equal(res.status, 404);
  res = await run('/rest/v1/rpc/website_public_gallery', { method: 'POST', headers: { ...f.headers, origin: 'https://evil.invalid' } }, f.env);
  assert.equal(res.status, 404);
  assert.equal(calls.length, 0);
});
