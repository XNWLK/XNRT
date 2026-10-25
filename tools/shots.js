// Pictures of the browser preview (needs `node tools/serve.js` running): Edge headless opens the preview at a person
// and a tab (see web/preview.js, "the address can pick ...") and saves docs/screenshots/<name>.png at 1280 x 760.
//   node tools/shots.js
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const OUT = path.join(__dirname, '..', 'docs', 'screenshots');
const BASE = 'http://localhost:8780/';
const SHOTS = [
  ['1-roster-leader', 'xn-roster-bare'],
  ['2-assignments-leader', 'xn-assign-bare'],
  ['3-raid-log', 'xn-raid-bare'],
  ['4-fight-report', 'xn-raid-bare~report'],
  ['5-history-raids', 'xn-history-bare~Onyxia'],
  ['5-history-players', 'xn-history-bare~Players~Gorak'],
  ['6-tools', 'xn-tools-bare'],
  ['7-team-roles', 'xn-team-bare'],
  ['10-split-layout', 'xn-roster-bare~View: the raid now~Layout: Split'],
  ['11-loot-rules', 'xn-tools-bare~Loot rules'],
  ['12-wipe-report', 'xn-raid-bare~2 reports~Wipe 1'],
  ['13-reserves', 'xn-reserves-bare'],
  ['14-lockouts', 'xn-tools-bare~Lockouts'],
  ['15-raider-reminder-gotit', 'ann-closed-bare'],
  ['8-raider-assignments', 'tor-assign-bare'],
  ['9-raider-reminder', 'tor-closed-bare'],
];
fs.mkdirSync(OUT, { recursive: true });
const wait = ms => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
for (const [name, hash] of SHOTS) {
  const out = path.join(OUT, name + '.png');
  if (fs.existsSync(out)) fs.unlinkSync(out);
  execFileSync(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
    '--user-data-dir=' + path.join(os.tmpdir(), 'xnrt-shots-edge'), '--window-size=1280,760', '--virtual-time-budget=20000',
    '--screenshot=' + out, BASE + '#' + hash], { stdio: 'ignore' });
  for (let i = 0; i < 150 && !fs.existsSync(out); i++) wait(200);
  wait(300);
  console.log(name + ': ' + (fs.existsSync(out) ? fs.statSync(out).size + ' bytes' : 'MISSING'));
}
