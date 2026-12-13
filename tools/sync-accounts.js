// Joins the XNRT data of all your WoW accounts on this PC: every account then has every raid log of every account
// (Raid and History tabs), the team names, and the lockouts of all your characters. The rules are at the top of
// tools/sync-accounts.lua. Run it while the game is CLOSED (the game writes its saved data when it closes and would
// undo the merge). Xn starts it with the desktop shortcut "XNRT Sync accounts" -> "Sync accounts.cmd" (--wait).
//   node tools/sync-accounts.js           merge now (stops if the game is running)
//   node tools/sync-accounts.js --wait    wait until every game window is closed, then merge
//   node tools/sync-accounts.js --dry     show what would happen, write nothing
//   node tools/sync-accounts.js --wtf=<folder>   another WTF folder (a copy, for testing: a running game does not matter)
// Optional private/sync-accounts.json: {"wtf": "path to the WTF folder", "labels": {"ACCOUNTFOLDER": "short name"}}.
// Every file is backed up first to private/backups/sync-<date>/ (the last 10 are kept; with --wtf: <folder>/XNRT-sync-backups). If any file cannot be read,
// nothing is written.
const fs = require('fs'), path = require('path'), { execSync } = require('child_process');
const ROOT = path.join(__dirname, '..');
let FENGARI = path.join(ROOT, '..', 'warlock-sim-addon', 'tools', 'node_modules', 'fengari');
if (!fs.existsSync(FENGARI)) FENGARI = 'C:/Claude/warlock-sim-addon/tools/node_modules/fengari'; // from a worktree
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(FENGARI);
const args = process.argv.slice(2), dry = args.includes('--dry'), wait = args.includes('--wait');

let conf = {};
const confFile = path.join(ROOT, 'private', 'sync-accounts.json');
if (fs.existsSync(confFile)) conf = JSON.parse(fs.readFileSync(confFile, 'utf8'));
const wtfArg = (args.find(a => a.startsWith('--wtf=')) || '').slice(6);
const WTF = wtfArg || conf.wtf || 'C:\\Program Files (x86)\\World of Warcraft\\_forever_\\WTF';
const labels = conf.labels || {};

function gameRunning() {
  try { return /Wow\.exe/i.test(execSync('tasklist /FI "IMAGENAME eq Wow.exe" /NH', { encoding: 'utf8' })); }
  catch (e) { return false; }
}
function sleep(ms) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms); }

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
