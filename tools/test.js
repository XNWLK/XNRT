// Plays XNRT outside the game: tools/world.lua is a stand-in for the client and server in which several players each
// run their own copy of the addon; tools/tests.lua holds the scenes (a raid team syncing, sorting groups, a raid with
// bosses and loot, ...). Needs fengari (a Lua VM in JavaScript, test tool only), taken from the Warlock Sim addon's
// tools folder next to this project.
//   node tools/test.js            all scenes
//   node tools/test.js sync       only scenes whose title contains "sync"
//   node tools/test.js --part=2/4 every fourth scene, from the second on (check-all.js runs all four parts side by side)
const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..');
let FENGARI = path.join(ROOT, '..', 'warlock-sim-addon', 'tools', 'node_modules', 'fengari');
if (!fs.existsSync(FENGARI)) FENGARI = 'C:/Claude/warlock-sim-addon/tools/node_modules/fengari'; // from a worktree
if (!fs.existsSync(FENGARI)) { console.log('SKIPPED: fengari not found at ' + FENGARI); process.exit(0); }
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(FENGARI);

const toc = fs.readFileSync(path.join(ROOT, 'XNRT', 'XNRT.toc'), 'utf8');
const files = toc.split(/\r?\n/).map(l => l.trim()).filter(l => l && !l.startsWith('#') && l.endsWith('.lua'));

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
function run(code, name) {
  if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(name)) !== lua.LUA_OK || lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
    const msg = to_jsstring(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); throw new Error(msg);
  }
  const v = lua.lua_isnil(L, -1) ? null : to_jsstring(lua.lua_tolstring(L, -1)); lua.lua_pop(L, 1); return v;
}
function setString(name, value) { lua.lua_pushstring(L, to_luastring(value)); lua.lua_setglobal(L, to_luastring(name)); }

// the game's Lua is 5.1: at most 60 upvalues per function (fengari does not enforce it). Counted at the end by walking
// every function reachable from the players' addon tables, globals and frames, and the upvalues of those functions.
run(`HOSTUP = {max = 0, where = ""}
function HOSTUP.walk()
  local seen = {}
  local function visit(v, depth)
    if depth > 12 or seen[v] then return end
    local kind = type(v)
    if kind == "table" then
      seen[v] = true
      for k, x in pairs(v) do visit(k, depth + 1) visit(x, depth + 1) end
    elseif kind == "function" then
      seen[v] = true
      local i = debug.getinfo(v, "uS")
      if i.what == "Lua" and i.source:sub(1, 1) == "@" and not i.source:find("world") and not i.source:find("tests") then
        if i.nups > HOSTUP.max then HOSTUP.max = i.nups HOSTUP.where = i.short_src .. ":" .. i.linedefined end
        for u = 1, i.nups do local _, x = debug.getupvalue(v, u) visit(x, depth + 1) end
      end
    end
  end
  for _, p in pairs(W.players) do visit(p.X, 0) visit(p.env, 0) for _, f in ipairs(p.frames) do visit(f.scripts, 0) end end
end`, '=host');
run(fs.readFileSync(path.join(__dirname, 'world.lua'), 'utf8'), '@world.lua');
// additions to the stand-in world, one file per area (world-loot.lua, ...)
for (const f of fs.readdirSync(__dirname).filter(f => /^world-.*\.lua$/.test(f)).sort())
  run(fs.readFileSync(path.join(__dirname, f), 'utf8'), '@' + f);
for (const f of files) { setString('__src', fs.readFileSync(path.join(ROOT, 'XNRT', f), 'utf8')); run(`W.source(${JSON.stringify(f)}, __src)`, '=src'); }
run(`W.addonFiles({${files.map(f => JSON.stringify(f)).join(',')}})`, '=files');
const args = process.argv.slice(2), part = (args.find(a => a.startsWith('--part=')) || '--part=1/1').match(/=(\d+)\/(\d+)$/);
if (!part || +part[1] < 1 || +part[1] > +part[2]) { console.log('--part needs a number like 2/4'); process.exit(1); }
setString('FILTER', args.find(a => !a.startsWith('--')) || '');
run('PART, PARTS, SCENES, PLAYED = ' + part[1] + ', ' + part[2] + ', 0, 0', '=part');
// a raid log code made by Xn's WCL analyzer page from a made-up Warcraft Logs report (tests-6-wcl.lua); XNRT_WCL_CODE = another file
const WCL = process.env.XNRT_WCL_CODE || path.join(__dirname, 'fixtures', 'wcl-raid.txt');
if (fs.existsSync(WCL)) setString('WCL_CODE', fs.readFileSync(WCL, 'utf8').trim());
setString('DEMO_SRC', fs.readFileSync(path.join(ROOT, 'web', 'demo.lua'), 'utf8')); // the preview's demo raid, for checks of it
for (const f of fs.readdirSync(__dirname).filter(f => /^tests.*\.lua$/.test(f)).sort())
  run(fs.readFileSync(path.join(__dirname, f), 'utf8'), '@' + f);
const out = run('return T.report()', '=report');
const dbg = run('return DBG and table.concat(DBG, "\\n") or nil', '=dbg'); // a scene may leave notes in DBG
if (dbg) console.log(dbg);
console.log(out);
run('HOSTUP.walk()', '=walk');
const ups = Number(run('return HOSTUP.max', '=up')), where = run('return HOSTUP.where', '=up');
// fengari counts the globals table (_ENV) as one upvalue; the game's Lua does not
console.log('Most upvalues in one function: ' + ups + ' (limit in the game: 60) at ' + where + (ups > 58 ? '  <-- TOO MANY' : ''));
console.log('Scenes played: ' + run('return PLAYED .. " of " .. SCENES', '=scenes'));
process.exit(/FAIL/.test(out) || ups > 58 ? 1 : 0);
