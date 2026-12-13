// Pictures of the browser preview (needs `node tools/serve.js` running): Edge headless opens the preview at a person
// and a tab (see web/preview.js, "the address can pick ...") and saves docs/screenshots/<name>.png at 1280 x 760.
//   node tools/shots.js
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const OUT = path.join(__dirname, '..', 'docs', 'screenshots');
const BASE = 'http://localhost:8780/';
const SHOTS = [
  ['01-team-leader', 'xn-team-bare'],
  ['02-team-layout', 'xn-team-bare~View: the raid now~Layout: Thursday groups'],
  ['03-team-split', 'xn-team-bare~View: the raid now~Layout: Split'],
  ['04-team-raider', 'tor-team-bare'],
  ['05-raid-log', 'xn-raid-bare'],
  ['06-fight-report', 'xn-raid-bare~report'],
  ['07-wipe-report', 'xn-raid-bare~2 reports~Wipe 1'],
  ['08-raid-log-assist', 'ann-raid-bare'],
  ['09-loot-leader', 'xn-loot-bare'],
  ['10-loot-popup-raider', 'tor-loot-bare'],
  ['11-history-raids', 'xn-history-bare'],
  ['12-history-players', 'xn-history-bare~Players~Gorak'],
  ['13-tools-checks', 'xn-tools-bare'],
  ['14-tools-timers-marks', 'xn-tools-bare~Timers & marks'],
  ['15-tools-ground-markers', 'xn-tools-bare~Ground markers'],
  ['16-tools-loot-rules', 'xn-tools-bare~Loot rules'],
  ['17-tools-lockouts', 'xn-tools-bare~Lockouts'],
  ['18-tools-who-has-xnrt', 'xn-tools-bare~Who has XNRT'],
  ['19-test', 'xn-test-bare'],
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
