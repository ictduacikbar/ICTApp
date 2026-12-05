export default {
  async fetch(request, env) {
    if (request.method !== 'POST') {
      return new Response('Gunakan POST untuk menjalankan tes.', { status: 405 });
    }

    const expected = env.TEST_SECRET;
    const supplied = request.headers.get('Authorization') || '';
    if (!expected || supplied !== `Bearer ${expected}`) {
      return new Response('Tidak diizinkan.', { status: 401 });
    }

    const key = `fase0-test/${crypto.randomUUID()}.txt`;
    const content = 'Tes koneksi R2 ICTApp';
    let created = false;
    try {
      await env.MEDIA.put(key, content, {
        httpMetadata: { contentType: 'text/plain; charset=utf-8' },
      });
      created = true;
      const object = await env.MEDIA.get(key);
      if (!object || (await object.text()) !== content) {
        throw new Error('Hasil pembacaan tidak sesuai.');
      }
      await env.MEDIA.delete(key);
      created = false;
      return new Response('Tes R2 berhasil: tulis, baca, dan hapus.', {
        headers: { 'Cache-Control': 'no-store' },
      });
    } catch (error) {
      console.error('Tes R2 gagal:', error);
      if (created) {
        try {
          await env.MEDIA.delete(key);
        } catch (cleanupError) {
          console.error('Gagal menghapus objek tes:', key, cleanupError);
        }
      }
      return new Response('Tes gagal. Periksa binding dan log Worker.', {
        status: 500,
        headers: { 'Cache-Control': 'no-store' },
      });
    }
  },
};
