// Runs every check: Lua 5.1 syntax and upvalues, the Forever API lists, the account sync program, and the scenes in the stand-in
// world. The scenes are split into parts that run side by side, at low priority so that the computer stays usable.
//   node tools/check-all.js
const { spawn } = require('child_process'), path = require('path'), os = require('os');
const PARTS = 4;
const jobs = [['check-lua51.js'], ['check-api.js'], ['check-sync.js']];
for (let i = 1; i <= PARTS; i++) jobs.push(['test.js', '--part=' + i + '/' + PARTS]);
function start(job) {
  return new Promise(done => {
    const p = spawn(process.execPath, [path.join(__dirname, job[0]), ...job.slice(1)]);
    try { os.setPriority(p.pid, os.constants.priority.PRIORITY_LOW); } catch (e) { /* finished already */ }
    let out = '';
    p.stdout.on('data', d => { out += d; });
    p.stderr.on('data', d => { out += d; });
    p.on('close', code => done({ name: job.join(' '), ok: code === 0, out: out.trim() }));
  });
}
(async () => {
  const results = [], queue = jobs.map((job, i) => ({ job, i })).reverse(); // the long ones first
  await Promise.all(Array.from({ length: PARTS }, async () => {
    while (queue.length) { const { job, i } = queue.shift(); results[i] = await start(job); }
  }));
  let failed = 0, passed = 0, played = 0, scenes = 0;
  for (const r of results) {
    const m = r.out.match(/(\d+) checks passed/), s = r.out.match(/Scenes played: (\d+) of (\d+)/);
    if (r.name.startsWith('test.js')) { passed += m ? +m[1] : 0; if (s) { played += +s[1]; scenes = Math.max(scenes, +s[2]); } }
    console.log('--- ' + r.name + '\n' + (r.ok ? r.out.split('\n').slice(-3).join('\n') : r.out));
    if (!r.ok) failed++;
  }
  if (played !== scenes) { console.log('Only ' + played + ' of ' + scenes + ' scenes were played'); failed++; }
  console.log(failed ? 'FAIL: ' + failed + ' check(s) failed' : 'ALL OK (' + scenes + ' scenes, ' + passed + ' checks)');
  process.exit(failed ? 1 : 0);
})();
