#!/usr/bin/env bash
set -u

if ! command -v curl >/dev/null 2>&1; then
  printf 'Error: curl belum terpasang.\n' >&2
  exit 1
fi

url=${1:-}
if [[ -z "$url" ]]; then
  read -r -p 'URL Worker tes (https://...workers.dev/): ' url
fi
if [[ ! "$url" =~ ^https://[a-zA-Z0-9.-]+\.workers\.dev(/.*)?$ ]]; then
  printf 'Error: gunakan URL HTTPS workers.dev milik Worker tes.\n' >&2
  exit 1
fi

if [[ ! -t 0 ]]; then
  printf 'Error: jalankan script dari terminal interaktif.\n' >&2
  exit 1
fi
printf 'Masukkan TEST_SECRET, lalu tekan Enter: '
IFS= read -r -s secret
printf '\n'
if [[ -z "$secret" ]]; then
  printf 'Error: secret tidak boleh kosong.\n' >&2
  exit 1
fi

printf 'Menjalankan tes R2...\n'
curl --silent --show-error --max-time 20 --fail-with-body \
  -X POST "$url" -H "Authorization: Bearer $secret"
status=$?
unset secret
printf '\n'
if [[ $status -ne 0 ]]; then
  printf 'Tes gagal (kode curl: %s). Periksa URL, secret, binding, dan log Worker.\n' "$status" >&2
  exit "$status"
fi
