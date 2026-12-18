// Local isolated tests: only built-in Node modules; no network or application writes.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const section = html.slice(html.indexOf('    const VOTING_ENABLED ='), html.indexOf('    let cy = null'));
assert.ok(section.startsWith('    const VOTING_ENABLED =') && section.includes('function votingDelete'));
const escapeLine = html.match(/esc = s => String\(s \?\? ''\).*?(?=, rp =)/)?.[0];
assert.ok(escapeLine, 'application escape helper not found');

function setup(enabled = false, role = 'pengurus') {
  const main = { innerHTML: '' };
  const calls = [], messages = [], responses = {};
  let overlay = null;
  const context = {
    S: { user: { role } }, tab: 'voting', dev: 'local-device',
    $: selector => selector === '#main' ? main : selector === '#ov' ? overlay : null,
    rpc: async (name, args) => { calls.push({ name, args }); return typeof responses[name] === 'function' ? responses[name]() : responses[name]; },
    sb: { rpc: async (name, args) => { calls.push({ name, args }); return { error: null }; }, auth: { signOut: async () => {} } },
    modal: content => { if (overlay) overlay.isConnected = false; overlay = { innerHTML: content, isConnected: true, querySelector: () => null, querySelectorAll: () => [] }; },
    closeM: () => { if (overlay) overlay.isConnected = false; overlay = null; },
    toast: (...args) => messages.push(args), busy: () => {}, confirm: () => true, lbl: x => x,
  };
  vm.createContext(context);
  const source = enabled ? section.replace('const VOTING_ENABLED = false;', 'const VOTING_ENABLED = true;') : section.replace('const VOTING_ENABLED = true;', 'const VOTING_ENABLED = false;');
  vm.runInContext(`const ${escapeLine};\n${source}`, context);
  return { context, main, calls, messages, responses, get overlay() { return overlay; } };
}
const detail = (overrides = {}) => ({ id: 7, question: '<img src=x onerror="x">', starts_at: '2026-01-01T00:00:00Z', ends_at: '2027-01-01T00:00:00Z', max_choices: 1, status: 'open', privacy_mode: 'bernama', has_votes: false, my_version: 1, my_options: [3], options: [{ id: 3, label: '</textarea><script>x</script>', count: 2 }], ...overrides });

test('feature flag default disables voting calls and navigation guard exists', async () => {
  assert.match(section, /const VOTING_ENABLED = true;/);
  assert.match(html, /filter\(k => k !== 'voting' \|\| VOTING_ENABLED\)/);
  assert.match(html, /if \(k === 'voting' && !VOTING_ENABLED\) return;/);
  const h = setup();
  await h.context.vVoting(h.main);
  await h.context.votingOpen(7);
  h.context.votingForm();
  assert.equal(h.calls.length, 0);
  assert.equal(h.main.innerHTML, '');
  assert.equal(h.overlay, null);
});

test('list escapes question, limits ids to numbers and shows manager controls', async () => {
  const h = setup(true);
  h.responses.voting_list = [detail({ id: '7);alert(1)//' })];
  await h.context.vVoting(h.main);
  assert.ok(h.main.innerHTML.includes('&lt;img src=x onerror=&quot;x&quot;&gt;'));
  assert.ok(!h.main.innerHTML.includes('<img src=x'));
  assert.ok(h.main.innerHTML.includes('votingOpen(NaN)'));
  assert.ok(h.main.innerHTML.includes('Buat voting'));
});

test('detail and edit form escape untrusted text; participant has no manager controls', async () => {
  const h = setup(true, 'peserta');
  h.responses.voting_detail = detail();
  await h.context.votingOpen(7);
  assert.ok(h.overlay.innerHTML.includes('&lt;img src=x onerror=&quot;x&quot;&gt;'));
  assert.ok(h.overlay.innerHTML.includes('&lt;/textarea&gt;&lt;script&gt;x&lt;/script&gt;'));
  assert.ok(!h.overlay.innerHTML.includes('<script>'));
  assert.ok(h.overlay.innerHTML.includes('checked'));
  assert.ok(!h.overlay.innerHTML.includes('Lihat detail pemilih'));
  const manager = setup(true);
  manager.responses.voting_detail = detail();
  await manager.context.votingOpen(7);
  assert.ok(manager.overlay.innerHTML.includes('Lihat detail pemilih'));
  vm.runInContext('votingForm(votingDetail)', manager.context);
  assert.ok(manager.overlay.innerHTML.includes('&lt;/textarea&gt;&lt;script&gt;x&lt;/script&gt;'));
  assert.ok(manager.overlay.innerHTML.includes('&quot;x&quot;'));
});

test('list failures and stale responses do not overwrite current page', async () => {
  const h = setup(true);
  h.responses.voting_list = null;
  await h.context.vVoting(h.main);
  assert.match(h.main.innerHTML, /Voting tidak dapat dimuat/);
  let resolve;
  h.responses.voting_list = () => new Promise(r => { resolve = r; });
  const pending = h.context.vVoting(h.main);
  h.context.tab = 'home';
  h.main.innerHTML = 'home';
  resolve([detail()]);
  await pending;
  assert.equal(h.main.innerHTML, 'home');
});

test('first ballot sends null expected version', async () => {
  const h = setup(true, 'peserta');
  h.responses.voting_detail = detail({ my_version: null, my_options: [] });
  await h.context.votingOpen(7);
  h.overlay.querySelectorAll = () => [{ value: '3' }];
  await h.context.votingCast();
  assert.equal(h.calls.find(x => x.name === 'voting_cast').args.p_expected_version, null);
});

test('cast validates choices and sends only mocked mutation, then reloads detail', async () => {
  const h = setup(true, 'peserta');
  h.responses.voting_detail = detail();
  await h.context.votingOpen(7);
  await h.context.votingCast();
  assert.equal(h.calls.filter(x => x.name === 'voting_cast').length, 0);
  assert.match(h.messages.at(-1)[0], /Pilih minimal satu/);
  h.overlay.querySelectorAll = () => [{ value: '3' }];
  await h.context.votingCast();
  const mutation = h.calls.find(x => x.name === 'voting_cast');
  assert.equal(JSON.stringify(mutation.args), JSON.stringify({ p_device: 'local-device', p_id: 7, p_options: [3], p_expected_version: 1 }));
  assert.equal(h.calls.filter(x => x.name === 'voting_detail').length, 2);
});
