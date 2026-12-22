// Checks the account sync as a program (tools/sync-accounts.js; its merge rules have their own scenes in tests-8-sync.lua
// and tests-16-lognight.lua): on invented saved data in a temporary folder, never on the game's. A copy of the tool runs with a
// small file loaded before it that plays the game being started, a file changing or a locked file at the right moment.
//   node tools/check-sync.js
const fs = require('fs'), path = require('path'), os = require('os'), { spawnSync } = require('child_process');
let FENGARI = path.join(__dirname, '..', '..', 'warlock-sim-addon', 'tools', 'node_modules', 'fengari');
if (!fs.existsSync(FENGARI)) FENGARI = 'C:/Claude/warlock-sim-addon/tools/node_modules/fengari'; // from a worktree
if (!fs.existsSync(FENGARI)) { console.log('SKIPPED: fengari not found at ' + FENGARI); process.exit(0); }
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(FENGARI);
let pass = 0; const failed = [];
const check = (title, ok, detail) => { if (ok) pass++; else failed.push('FAIL ' + title + (detail ? '\n  ' + detail : '')); };

// [[ invented data ]] three accounts: differing copies of the same logs, odd names, texts and numbers
const T0 = 1790000000;
function text(v) {
  if (typeof v === 'string') return '"' + v.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';
  if (Array.isArray(v)) return '{\n' + v.map(x => text(x) + ',\n').join('') + '}';
  if (typeof v === 'object') return '{\n' + Object.keys(v).filter(k => v[k] !== undefined).map(k => '["' + k + '"] = ' + text(v[k]) + ',\n').join('') + '}';
  return String(v);
}
const log = n => ({ id: 'log' + n, started: T0 + n * 200000, stopped: T0 + n * 200000 + 10800, by: n % 2 ? 'Xn Xn' : 'Ïneffective Hölyshock',
  zone: 'Hyjal "Summit"', team: n % 3 ? 'Xn raid' : undefined, kills: 1,
  bosses: [{ name: 'Böss, one', id: 3001, pulls: 2, tries: [{ s: 1, e: 2.5 }, { s: 3, e: 4.123456789012, k: true }], reps: [1] }],
  reps: [{ boss: 'Böss, one', dur: 120.55, kill: true, t: 12345678901.75,
    players: { 'Äbc Def': { d: 811111 + n * 7919, h: 0.1 + n, x: -3 }, Zed: { d: 1e15, h: 123456789012 } } }],
  loot: [{ item: 30000, name: 'Robe\nof\\Unseen', q: 4, who: 'Zed', link: '|cnIQ4:|Hitem:1::|h[x]|h|r' }],
  att: { Zed: { c: 'MAGE', m: 12, k: 1 }, 'Äbc Def': { c: 'PRIEST', m: 3 } } });
function accounts(wtf) {
  const a = {}, b = {}, c = {};
  for (let n = 0; n < 4; n++) { a['log' + n] = log(n); if (n) b['log' + n] = log(n); }
  b.log1.team = 'Alt raid'; b.log1.loot.push({ item: 2, name: 'B' });
  c.other = Object.assign(log(3), { id: 'other', stopped: T0 + 3 * 200000 + 10850 });
  delete a.log2.stopped;
  [[a, ['Xn raid', 'PUG']], [b, ['Xn raid', 'Alt raid']], [c, []]].forEach(([logs, teamNames], i) => {
    const dir = path.join(wtf, 'Account', 'ACC' + i, 'SavedVariables');
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'XNRT.lua'), '\nXNRTDB = ' + text({ version: 3, settings: { x: 0.30000000000000004, on: false }, teamNames, logs,
      active: i === 0 ? 'log2' : undefined, chars: { ['Char' + i]: { t: 100 + i, locks: [{ raid: 'H', ends: 2e9, done: 1 }] } } }) + '\n');
  });
}

// [[ running the tool ]]
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'xnrt-check-sync-'));
let count = 0;
// before = code that runs in the tool's process first; it has fs, state = {n: 0}, FILE(i) and GAME (a list of answers to "is
// the game running", the last one stays)
function runTool(before, args) {
  const dir = path.join(root, 'run' + ++count), wtf = path.join(dir, 'WTF');
  fs.mkdirSync(path.join(dir, 'tools'), { recursive: true });
  fs.mkdirSync(path.join(dir, 'private'));
  for (const f of ['sync-accounts.js', 'sync-accounts.lua']) fs.copyFileSync(path.join(__dirname, f), path.join(dir, 'tools', f));
  fs.writeFileSync(path.join(dir, 'private', 'sync-accounts.json'), JSON.stringify({ wtf }));
  accounts(wtf);
  const file = i => path.join(wtf, 'Account', 'ACC' + i, 'SavedVariables', 'XNRT.lua');
  const old = [0, 1, 2].map(i => fs.readFileSync(file(i), 'utf8'));
  fs.writeFileSync(path.join(dir, 'before.js'), `const fs = require('fs'), state = { n: 0 }, GAME = [false];
const FILE = i => ${JSON.stringify(wtf)} + '/Account/ACC' + i + '/SavedVariables/XNRT.lua';
require('child_process').execSync = () => (GAME.length > 1 ? GAME.shift() : GAME[0]) ? 'Wow.exe  1 Console' : 'INFO: No tasks';
Atomics.wait = () => 'timed-out'; // no real waiting
${before || ''}`);
  const r = spawnSync(process.execPath, ['-r', path.join(dir, 'before.js'), path.join(dir, 'tools', 'sync-accounts.js'), ...(args || [])], { encoding: 'utf8' });
  const now = [0, 1, 2].map(i => fs.readFileSync(file(i), 'utf8'));
  return { code: r.status, out: r.stdout + r.stderr, now, old, same: now.every((t, i) => t === old[i]),
    left: [0, 1, 2].some(i => fs.existsSync(file(i) + '.xnrt-sync')), backups: fs.existsSync(path.join(dir, 'private', 'backups')), dir };
}
const plain = r => !/\n\s+at /.test(r.out) && !/Error:/.test(r.out);

try {
  // [[ the merge ]] the fingerprints saved by earlier versions (these were written by v0.3.7) must come out again, by the fast way
  // in the tool and by the Lua one, else the next sync takes every log for changed
  const first = runTool();
  check('a normal run', first.code === 0 && /Done\. Backups/.test(first.out), first.out);
  check('says how many logs, that it takes time and not to start the game', /Joining the 8 raid logs of 3 accounts\. This can take a few minutes\. Please do not start the game/.test(first.out), first.out);
  check('no new file left over', !first.left);
  const prints = [...first.now[1].matchAll(/\["(game:[^"]+)"\] = "([^"]+)"/g)].map(m => m[1] + ' ' + m[2]).join('\n');
  const V037 = GOLDEN();
  check('the fingerprints are those of v0.3.7', prints === V037, prints);
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const run = code => {
    if (lauxlib.luaL_loadstring(L, to_luastring(code)) || lua.lua_pcall(L, 0, 1, 0)) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
    const v = lua.lua_isnil(L, -1) ? null : to_jsstring(lua.lua_tolstring(L, -1)); lua.lua_pop(L, 1); return v;
  };
  run('ACCTS = {}');
  first.old.forEach((t, i) => run('do ' + t + ' end ACCTS[' + (i + 1) + '] = {label = "ACC' + i + '", db = XNRTDB}'));
  run('NOW = 1');
  run(fs.readFileSync(path.join(__dirname, 'sync-accounts.lua'), 'utf8'));
  const noTime = t => t.replace(/\["at"\] = \d+/, '');
  first.now.forEach((t, i) => check('account ' + i + ': the same file without the fast fingerprints', noTime(run('return SYNC.out[' + (i + 1) + ']')) === noTime(t)));

  // [[ a file saved while the merge runs ]] starts over with it: nothing is lost
  const raid = '\nXNRTDB.logs.newraid = {id = "newraid", started = 1799000000, stopped = 1799010000, by = "Xn Xn", bosses = {}, loot = {}, att = {}, reps = {}}\n';
  const race = runTool(`const w = fs.writeFileSync;
fs.writeFileSync = (f, ...a) => { if (String(f).endsWith('.xnrt-sync') && state.n++ === 0) fs.appendFileSync(FILE(0), ${JSON.stringify(raid)}); return w(f, ...a); };`);
  check('a file changed meanwhile: it starts over', race.code === 0 && /ACC0 changed meanwhile: nothing written yet, starting over/.test(race.out), race.out);
  check('and the new raid is on every account', race.now.every(t => t.includes('1799000000')));

  // [[ the game started while the merge runs ]] calls: at the start, right before writing, ...
  const game = runTool('GAME.splice(0, 1, false, true, true, true, false);', ['--wait']);
  check('the game started meanwhile (--wait): waits, then starts over', game.code === 0 && /The game was started meanwhile: nothing written yet/.test(game.out) &&
    /Waiting for every game window to close/.test(game.out) && /Done\./.test(game.out), game.out);
  const game2 = runTool('GAME.splice(0, 1, false, true);');
  check('without --wait: stops, nothing changed', game2.code === 1 && game2.same && !game2.left && !game2.backups && /The game was started meanwhile\. Nothing changed/.test(game2.out), game2.out);

  // [[ files that cannot be written ]]
  const locked = runTool('fs.chmodSync(FILE(1), 0o444);');
  fs.chmodSync(path.join(locked.dir, 'WTF/Account/ACC1/SavedVariables/XNRT.lua'), 0o666);
  check('a write-protected file: nothing changes on any account', locked.code === 1 && locked.same && !locked.left, locked.out);
  check('and it says which one, in plain words', plain(locked) && /nothing changed on any account/.test(locked.out) && /ACC1/.test(locked.out) && /write-protected/.test(locked.out), locked.out);
  const half = runTool(`const r = fs.renameSync;
fs.renameSync = (a, b) => { if (String(b).includes('ACC1')) throw Object.assign(new Error('EBUSY'), { code: 'EBUSY' }); return r(a, b); };`);
  check('a file locked at the last step: the account already written goes back', half.code === 1 && half.same && !half.left, half.out);
  check('and it says so', plain(half) && /Every account is as it was before/.test(half.out), half.out);
} finally { fs.rmSync(root, { recursive: true, force: true }); }

function GOLDEN() {
  return [
    'game:1790000000|Ïneffective Hölyshock 6f584-b49daf-553',
    'game:1790200000|Xn Xn cb529a-f81082-573',
    'game:1790400000|Ïneffective Hölyshock d3ab75-60e5c7-568',
    'game:1790600000|Xn Xn 7a1830-cbb58-535'
  ].join('\n');
}
console.log((failed.length ? failed.join('\n') + '\nFAIL' : 'OK') + ': ' + pass + ' account sync checks passed, ' + failed.length + ' failed');
process.exit(failed.length ? 1 : 0);
