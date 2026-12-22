// Joins the XNRT data of all your WoW accounts on this PC: every account then has every raid log of every account
// (Raid and History tabs), the team names, and the lockouts of all your characters. The rules are at the top of
// tools/sync-accounts.lua. Run it while the game is CLOSED (the game writes its saved data when it closes and would
// undo the merge). Xn starts it with the desktop shortcut "XNRT Sync accounts" -> "Sync accounts.cmd" (--wait); other
// players get it as XNRT-Sync-X.Y.Z.zip from the releases (built by tools/release.js, with the Lua runner in it).
//   node tools/sync-accounts.js           merge now (stops if the game is running)
//   node tools/sync-accounts.js --wait    wait until every game window is closed, then merge
//   node tools/sync-accounts.js --dry     show what would happen, write no saved data (the game may run meanwhile)
//   node tools/sync-accounts.js --ask     ask for the WoW folder again (and remember the answer)
//   node tools/sync-accounts.js --wtf=<folder>   another WTF folder (a copy, for testing: a running game does not matter)
// Optional private/sync-accounts.json: {"wtf": "path to the WTF folder", "labels": {"ACCOUNTFOLDER": "short name"}}.
// When the WoW folder is not at the usual place and neither --wtf=<folder> nor that file names one, it asks once and
// saves the answer there.
// Every file is backed up first to private/backups/sync-<date>/ (the last 10 are kept; with --wtf: <folder>/XNRT-sync-backups).
// All or nothing: if a file cannot be read or written, no account changes. Right before writing it looks again whether
// the game was started or a file changed since it was read; then the merge starts over with the new files.
const fs = require('fs'), path = require('path'), { execSync } = require('child_process');
const ROOT = path.join(__dirname, '..');
// the Lua runner: in the download it sits next to "Sync accounts.cmd" (node_modules\fengari); else beside this
// program; else Xn's own setup (the sim addon's copy; the fixed path is for a worktree)
const FENGARI = [path.join(ROOT, 'node_modules', 'fengari'), path.join(__dirname, 'node_modules', 'fengari'),
  path.join(ROOT, '..', 'warlock-sim-addon', 'tools', 'node_modules', 'fengari'),
  'C:/Claude/warlock-sim-addon/tools/node_modules/fengari']
  .find(p => fs.existsSync(path.join(p, 'package.json')));
if (!FENGARI) {
  console.log('A part of this program is missing: the folder "node_modules" should be next to "Sync accounts.cmd".\n' +
    'Download XNRT-Sync-x.y.z.zip again from the XNRT releases page and unzip ALL of it.\n' +
    'Nothing changed.');
  process.exit(1);
}
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(FENGARI);
// written at once: the merge keeps the program busy, console.log may show its text only afterwards
function say(text) { try { fs.writeSync(1, text + '\n'); } catch (e) { console.log(text); } }
const args = process.argv.slice(2), dry = args.includes('--dry'), wait = args.includes('--wait');

let conf = {};
const confFile = path.join(ROOT, 'private', 'sync-accounts.json');
if (fs.existsSync(confFile)) conf = JSON.parse(fs.readFileSync(confFile, 'utf8'));
const wtfArg = (args.find(a => a.startsWith('--wtf=')) || '').slice(6);
const DEFAULT_WTF = 'C:\\Program Files (x86)\\World of Warcraft\\_forever_\\WTF';
let WTF = wtfArg || (!args.includes('--ask') && conf.wtf) || DEFAULT_WTF;
const labels = conf.labels || {};

function gameRunning() {
  try { return /Wow\.exe/i.test(execSync('tasklist /FI "IMAGENAME eq Wow.exe" /NH', { encoding: 'utf8' })); }
  catch (e) { return false; }
}
function sleep(ms) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms); }

// a WTF folder holds Account\<account>\SavedVariables
function hasAccounts(wtf) {
  try {
    const acc = path.join(wtf, 'Account');
    return fs.readdirSync(acc).some(n => n !== 'SavedVariables' && fs.existsSync(path.join(acc, n, 'SavedVariables')));
  } catch (e) { return false; }
}
// the WTF folder from what was typed: the World of Warcraft folder, its _forever_ folder or the WTF folder itself
function wtfOf(text) {
  const p = path.resolve(text.trim().replace(/^"(.*)"$/, '$1').trim());
  const tries = [p, path.join(p, '_forever_', 'WTF'), path.join(p, 'WTF')];
  if (/^account$/i.test(path.basename(p))) tries.push(path.dirname(p));
  return tries.find(hasAccounts) || null;
}
// one line from the console (or from a pipe); null at the end of the input
function readLine() {
  const one = Buffer.alloc(1), bytes = [];
  for (;;) {
    let n;
    try { n = fs.readSync(0, one, 0, 1, null); }
    catch (e) { if (e.code === 'EAGAIN') { sleep(50); continue; } if (e.code === 'EOF') n = 0; else throw e; }
    if (n === 0) return bytes.length ? Buffer.from(bytes).toString('utf8') : null;
    if (one[0] === 10) return Buffer.from(bytes).toString('utf8').replace(/\r$/, '');
    bytes.push(one[0]);
  }
}
if (!wtfArg && (args.includes('--ask') || !hasAccounts(WTF))) {
  if (args.includes('--ask')) console.log('Which WoW folder should be synced?');
  else if (conf.wtf) console.log('The WoW folder saved in private\\sync-accounts.json has no account data (any more):\n  ' + conf.wtf);
  else console.log('Your WoW folder is not at the usual place:\n  ' + DEFAULT_WTF);
  let found = null;
  while (!found) {
    console.log('Type or paste the path of your World of Warcraft folder (or its _forever_ folder, or its WTF folder),\n' +
      'then press Enter. Enter alone = stop.');
    const line = readLine();
    if (line === null || !line.trim()) { console.log('No WoW folder given. Nothing changed.'); process.exit(1); }
    found = wtfOf(line);
    if (!found) console.log('No WoW account data found there (it is in WTF\\Account\\<your account>\\SavedVariables). Try again.');
  }
  WTF = conf.wtf = found;
  fs.mkdirSync(path.dirname(confFile), { recursive: true });
  fs.writeFileSync(confFile, JSON.stringify(conf, null, 2) + '\n');
  console.log('WoW folder: ' + WTF + '\n(remembered in private\\sync-accounts.json; to change it, delete that file or use --ask)');
}

// accounts = folders with a SavedVariables folder (the "SavedVariables" folder next to them is not an account)
const ACC = path.join(WTF, 'Account');
if (!fs.existsSync(ACC)) { say('No account folder at ' + ACC + '. Nothing changed.'); process.exit(1); }
const accounts = fs.readdirSync(ACC).filter(n => n !== 'SavedVariables' && fs.existsSync(path.join(ACC, n, 'SavedVariables'))).sort();
if (accounts.length < 2) { say('Only ' + accounts.length + ' account found in ' + ACC + ': nothing to join.'); process.exit(0); }
const fileOf = acct => path.join(ACC, acct, 'SavedVariables', 'XNRT.lua');
const newFileOf = acct => fileOf(acct) + '.xnrt-sync'; // the new text until it takes the old file's place
const checkGame = !wtfArg && !dry; // a dry run only reads: the game may stay open

function stop(text) { say(text); process.exit(1); }
function waitForGame() {
  if (!checkGame || !gameRunning()) return;
  if (!wait) stop('The game is running: close every game window first (or use --wait). Nothing changed.');
  say('Waiting for every game window to close ...');
  while (gameRunning()) sleep(5000);
  sleep(5000); // the game writes its files while closing
}
// size and time of a file, to see whether anything wrote it since
function stampOf(file) {
  try { const s = fs.statSync(file); return s.size + ' ' + s.mtimeMs; } catch (e) { return 'none'; }
}

// the same text as fingerprint() in sync-accounts.lua, many times faster: the log is walked here and its characters go
// straight into the two sums (a big log is a text of 100,000 letters)
function hostFingerprint(L) {
  let a = 0, b = 0, n = 0;
  // whole numbers of this Lua have 32 bits: the second sum runs over and starts again below zero, and so must this one
  const put = c => {
    n++; a = (a * 31 + c) % 16777213;
    b = ((b * 131 + c + n) | 0) % 16777199; if (b < 0) b += 16777199;
  };
  const putText = t => { for (let i = 0; i < t.length; i++) put(t.charCodeAt(i)); };
  const putValue = (at, top) => { // at = its place on the Lua stack
    const type = lua.lua_type(L, at);
    if (type === lua.LUA_TNUMBER) putText(String(Number(lua.lua_tonumber(L, at).toPrecision(10)))); // "%.10g"
    else if (type === lua.LUA_TSTRING) { put(115); for (const c of lua.lua_tostring(L, at)) put(c); }
    else if (type === lua.LUA_TBOOLEAN) putText(lua.lua_toboolean(L, at) ? 'btrue' : 'bfalse');
    else if (type === lua.LUA_TTABLE) {
      put(123);
      const base = lua.lua_gettop(L), keys = [];
      lua.lua_pushnil(L);
      for (;;) {
        lauxlib.luaL_checkstack(L, 4, null);
        if (!lua.lua_next(L, at)) break;
        const place = lua.lua_gettop(L), num = lua.lua_type(L, place - 1) === lua.LUA_TNUMBER;
        keys.push({ num, place, key: num ? lua.lua_tonumber(L, place - 1) : Buffer.from(lua.lua_tostring(L, place - 1)).toString('latin1') });
        lua.lua_pushvalue(L, place - 1); // the next lua_next takes this copy, the pair stays on the stack
      }
      keys.sort((x, y) => x.num !== y.num ? (x.num ? -1 : 1) : x.key < y.key ? -1 : 1);
      for (const k of keys) {
        if (top && k.key === 'id') continue;
        putValue(k.place - 1); put(61); putValue(k.place); put(44);
      }
      lua.lua_settop(L, base);
      put(125);
    }
  };
  putValue(1, true);
  lua.lua_pushstring(L, to_luastring(a.toString(16) + '-' + b.toString(16) + '-' + n));
  return 1;
}

// reads and joins every account's data: {texts, stamps}; nothing is written here
function merge() {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  function run(code, name) {
    if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(name)) !== lua.LUA_OK || lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
      const msg = to_jsstring(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); throw new Error(msg);
    }
    const v = lua.lua_isnil(L, -1) ? null : lua.lua_tolstring(L, -1).slice(); lua.lua_pop(L, 1); return v;
  }
  const runText = (code, name) => to_jsstring(run(code, name));
  // file texts go in and out as bytes, so nothing in them is ever re-spelled
  function setString(name, value) { lua.lua_pushstring(L, typeof value === 'string' ? to_luastring(value) : value); lua.lua_setglobal(L, to_luastring(name)); }
  lua.lua_register(L, to_luastring('HOST_FINGERPRINT'), hostFingerprint);

  // read every account first; one that cannot be read stops everything before anything is written
  run('ACCTS = {}', '=init');
  let logs = 0;
  const stamps = accounts.map(acct => {
    const file = fileOf(acct), label = labels[acct] || acct, stamp = stampOf(file);
    setString('__label', label);
    if (stamp !== 'none') {
      setString('__src', new Uint8Array(fs.readFileSync(file)));
      run('local env = {} local f = assert(load(__src, "=" .. __label, "t", env)) f() ' +
        'assert(type(env.XNRTDB) == "table", __label .. ": XNRT.lua holds no XNRTDB table") ' +
        'ACCTS[#ACCTS + 1] = {label = __label, db = env.XNRTDB} __src = nil', '=load');
      const [n, version] = runText('local n = 0 for _ in pairs(type(ACCTS[#ACCTS].db.logs) == "table" and ACCTS[#ACCTS].db.logs or {}) do n = n + 1 end ' +
        'return n .. " " .. tostring(ACCTS[#ACCTS].db.version or 1)', '=count').split(' ');
      logs += Number(n);
      say(label + ': XNRT data read (' + fs.statSync(file).size + ' bytes, ' + n + ' logs, version ' + version + ')');
    } else {
      run('ACCTS[#ACCTS + 1] = {label = __label}', '=load');
      say(label + ': no XNRT data yet (gets the other accounts\' logs now)');
    }
    return stamp;
  });
  say('Joining the ' + logs + ' raid logs of ' + accounts.length + ' accounts. This can take a few minutes.' +
    (dry ? '' : ' Please do not start the game before it says "Done".'));
  run('NOW = ' + Math.floor(Date.now() / 1000), '=now');
  run(fs.readFileSync(path.join(__dirname, 'sync-accounts.lua'), 'utf8'), '@sync-accounts.lua');
  // every new text must load again before anything replaces a file
  const texts = dry ? [] : accounts.map((acct, i) => {
    const text = run('__chk = SYNC.out[' + (i + 1) + '] SYNC.out[' + (i + 1) + '] = "" return __chk', '=out');
    run('local env = {} assert(load(__chk, "=check", "t", env))() assert(type(env.XNRTDB) == "table" and env.XNRTDB.version == 3) __chk = nil', '=check');
    return text;
  });
  return { texts, stamps, report: runText('return table.concat(SYNC.report, "\\n")', '=report') };
}

// why the files cannot be written now ("the game was started", ...), or null
function changedSince(stamps) {
  if (checkGame && gameRunning()) return 'The game was started meanwhile';
  const i = accounts.findIndex((acct, n) => stampOf(fileOf(acct)) !== stamps[n]);
  return i < 0 ? null : 'The XNRT data of ' + (labels[accounts[i]] || accounts[i]) + ' changed meanwhile';
}
// a virus scanner or a backup program may hold a file for a moment
function patiently(fn) {
  for (let n = 1; ; n++) {
    try { return fn(); } catch (e) { if (n >= 5 || !['EPERM', 'EACCES', 'EBUSY'].includes(e.code)) throw e; sleep(300); }
  }
}
// (one that stays behind does no harm: the game does not read it, the next run replaces it)
function dropNewFiles() { for (const acct of accounts) try { fs.rmSync(newFileOf(acct), { force: true }); } catch (e) { /* see above */ } }
const whyNot = e => e.code === 'ENOSPC' ? 'the disk is full' : ['EPERM', 'EACCES'].includes(e.code) ? 'it is write-protected, or another program uses it'
  : e.code === 'EBUSY' ? 'another program uses it' : e.message;

let done;
for (let round = 1; ; round++) {
  waitForGame();
  try { done = merge(); }
  catch (e) { stop('STOPPED, nothing written: ' + e.message); }
  if (dry) { say(done.report); say('dry run: nothing written'); process.exit(0); }
  // the new texts first go into files of their own, next to the old ones
  accounts.forEach((acct, i) => {
    const file = fileOf(acct);
    try {
      if (done.stamps[i] !== 'none') fs.accessSync(file, fs.constants.W_OK);
      patiently(() => fs.writeFileSync(newFileOf(acct), done.texts[i], { flush: true }));
    } catch (e) {
      dropNewFiles();
      stop('STOPPED, nothing changed on any account. This file cannot be written:\n  ' + file + '\n  (' + whyNot(e) + ')\n' +
        'If it is write-protected: right-click it > Properties > take the tick off "Read-only". Then start this again.');
    }
  });
  const why = changedSince(done.stamps);
  if (!why) break;
  dropNewFiles();
  if (checkGame && !wait && gameRunning()) stop(why + '. Nothing changed: close every game window and start this again.');
  if (round >= 5) stop(why + ', again and again. Nothing changed: close the game and start this again.');
  say(why + ': nothing written yet, starting over with the new data.');
}

// backups of a test copy (--wtf) go next to that copy, so they never push the real ones out of the last 10
const backups = wtfArg ? path.join(WTF, 'XNRT-sync-backups') : path.join(ROOT, 'private', 'backups');
// one folder per run (to the second; never reused, so a second run cannot overwrite the first one's backups)
const stamp = new Date().toISOString().replace(/[:T]/g, '-').slice(0, 19);
let backup = path.join(backups, 'sync-' + stamp);
for (let n = 2; fs.existsSync(backup); n++) backup = path.join(backups, 'sync-' + stamp + '-' + n);
const backupOf = acct => path.join(backup, acct.replace(/[^\w-]/g, '_') + '.XNRT.lua');
try {
  fs.mkdirSync(backup, { recursive: true });
  accounts.forEach((acct, i) => { if (done.stamps[i] !== 'none') fs.copyFileSync(fileOf(acct), backupOf(acct)); });
} catch (e) {
  dropNewFiles();
  stop('STOPPED, nothing changed on any account: the backups cannot be written to\n  ' + backup + '\n  (' + whyNot(e) + ')');
}
const written = [];
try {
  accounts.forEach(acct => { patiently(() => fs.renameSync(newFileOf(acct), fileOf(acct))); written.push(acct); });
} catch (e) {
  // the accounts already done go back to what they were
  const failed = labels[accounts[written.length]] || accounts[written.length], left = [];
  for (const acct of written) {
    try { if (fs.existsSync(backupOf(acct))) patiently(() => fs.copyFileSync(backupOf(acct), fileOf(acct))); else fs.rmSync(fileOf(acct)); }
    catch (e2) { left.push(labels[acct] || acct); }
  }
  dropNewFiles();
  stop('STOPPED: the XNRT data of ' + failed + ' cannot be written (' + whyNot(e) + ').\n' +
    (left.length ? 'These accounts have the joined data already: ' + left.join(', ') + '. The others are as before; running this again finishes it.'
      : 'Every account is as it was before.') + '\nBackups: ' + backup);
}
// keep the last 10 backups
fs.readdirSync(backups).filter(n => n.startsWith('sync-')).sort().slice(0, -10)
  .forEach(n => fs.rmSync(path.join(backups, n), { recursive: true, force: true }));
say(done.report);
say('Done. Backups: ' + backup);
