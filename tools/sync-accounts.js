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
// Every file is backed up first to private/backups/sync-<date>/ (the last 10 are kept; with --wtf: <folder>/XNRT-sync-backups). If any file cannot be read,
// nothing is written.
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

// a dry run only reads: the game may stay open
if (!wtfArg && !dry && gameRunning()) {
  if (!wait) { console.log('The game is running: close every game window first (or use --wait). Nothing changed.'); process.exit(1); }
  console.log('Waiting for every game window to close ...');
  while (gameRunning()) sleep(5000);
  sleep(5000); // the game writes its files while closing
}

// accounts = folders with a SavedVariables folder (the "SavedVariables" folder next to them is not an account)
const ACC = path.join(WTF, 'Account');
if (!fs.existsSync(ACC)) { console.log('No account folder at ' + ACC + '. Nothing changed.'); process.exit(1); }
const accounts = fs.readdirSync(ACC).filter(n => n !== 'SavedVariables' && fs.existsSync(path.join(ACC, n, 'SavedVariables'))).sort();
if (accounts.length < 2) { console.log('Only ' + accounts.length + ' account found in ' + ACC + ': nothing to join.'); process.exit(0); }

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
function run(code, name) {
  if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(name)) !== lua.LUA_OK || lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
    const msg = to_jsstring(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); throw new Error(msg);
  }
  const v = lua.lua_isnil(L, -1) ? null : to_jsstring(lua.lua_tolstring(L, -1)); lua.lua_pop(L, 1); return v;
}
function setString(name, value) { lua.lua_pushstring(L, to_luastring(value)); lua.lua_setglobal(L, to_luastring(name)); }
const fileOf = acct => path.join(ACC, acct, 'SavedVariables', 'XNRT.lua');

// read every account first; one that cannot be read stops everything before anything is written
try {
  run('ACCTS = {}', '=init');
  accounts.forEach(acct => {
    const file = fileOf(acct), label = labels[acct] || acct;
    setString('__label', label);
    if (fs.existsSync(file)) {
      setString('__src', fs.readFileSync(file, 'utf8'));
      run('local env = {} local f = assert(load(__src, "=" .. __label, "t", env)) f() ' +
        'assert(type(env.XNRTDB) == "table", __label .. ": XNRT.lua holds no XNRTDB table") ' +
        'ACCTS[#ACCTS + 1] = {label = __label, db = env.XNRTDB}', '=load');
      const n = run('local n = 0 for _ in pairs(type(ACCTS[#ACCTS].db.logs) == "table" and ACCTS[#ACCTS].db.logs or {}) do n = n + 1 end ' +
        'return n .. " logs, version " .. tostring(ACCTS[#ACCTS].db.version or 1)', '=count');
      console.log(label + ': XNRT data read (' + fs.statSync(file).size + ' bytes, ' + n + ')');
    } else {
      run('ACCTS[#ACCTS + 1] = {label = __label}', '=load');
      console.log(label + ': no XNRT data yet (gets the other accounts\' logs now)');
    }
  });
  run('NOW = ' + Math.floor(Date.now() / 1000), '=now');
  run(fs.readFileSync(path.join(__dirname, 'sync-accounts.lua'), 'utf8'), '@sync-accounts.lua');
} catch (e) {
  console.log('STOPPED, nothing written: ' + e.message);
  process.exit(1);
}
console.log(run('return table.concat(SYNC.report, "\\n")', '=report'));
if (dry) { console.log('dry run: nothing written'); process.exit(0); }

// every new text must load again before anything replaces a file
const texts = accounts.map((acct, i) => {
  const text = run('return SYNC.out[' + (i + 1) + ']', '=out');
  setString('__chk', text);
  run('local env = {} assert(load(__chk, "=check", "t", env))() assert(type(env.XNRTDB) == "table" and env.XNRTDB.version == 3)', '=check');
  return text;
});
// backups of a test copy (--wtf) go next to that copy, so they never push the real ones out of the last 10
const backups = wtfArg ? path.join(WTF, 'XNRT-sync-backups') : path.join(ROOT, 'private', 'backups');
// one folder per run (to the second; never reused, so a second run cannot overwrite the first one's backups)
const stamp = new Date().toISOString().replace(/[:T]/g, '-').slice(0, 19);
let backup = path.join(backups, 'sync-' + stamp);
for (let n = 2; fs.existsSync(backup); n++) backup = path.join(backups, 'sync-' + stamp + '-' + n);
fs.mkdirSync(backup, { recursive: true });
accounts.forEach(acct => {
  if (fs.existsSync(fileOf(acct))) fs.copyFileSync(fileOf(acct), path.join(backup, acct.replace(/[^\w-]/g, '_') + '.XNRT.lua'));
});
accounts.forEach((acct, i) => fs.writeFileSync(fileOf(acct), texts[i]));
// keep the last 10 backups
fs.readdirSync(backups).filter(n => n.startsWith('sync-')).sort().slice(0, -10)
  .forEach(n => fs.rmSync(path.join(backups, n), { recursive: true, force: true }));
console.log('Done. Backups: ' + backup);
