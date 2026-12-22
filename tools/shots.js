// Pictures of the browser preview (it starts a server of its own for them): Edge headless opens the preview at a person
// and a tab (see web/preview.js, "the address can pick ...") and saves docs/screenshots/<name>.png at 1280 x 760.
//   node tools/shots.js [part of a name, e.g. loot]
const fs = require('fs'), path = require('path'), os = require('os'), { spawn } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const OUT = path.join(__dirname, '..', 'docs', 'screenshots');
const PORT = 8789, BASE = 'http://localhost:' + PORT + '/';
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
  // the Loot tab with many items (ten fake drops from the Test tab), with "Hide assigned", as an assist, Pass all's question
  ['20-loot-many', 'xn-test-bare' + '~Fake item drop'.repeat(10) + '~Loot'],
  ['21-loot-hide-assigned', 'xn-test-bare' + '~Fake item drop'.repeat(10) + '~Loot~Hide assigned'],
  ['22-loot-assist', 'ann-loot-bare'],
  ['23-loot-pass-all-question', 'tor-loot-bare~Pass all', 3500], // (the question goes back to Pass all after 5 s)
  ['24-tools-settings', 'xn-tools-bare~Settings'],
  ['25-raid-stopped', 'xn-raid-bare~Stop log'],
  ['26-team-delete-question', 'xn-team-bare~View: the raid now~Layout: Thursday groups~Delete'],
];
fs.mkdirSync(OUT, { recursive: true });
const wait = ms => new Promise(r => setTimeout(r, ms));
const queue = SHOTS.filter(([n]) => !process.argv[2] || n.includes(process.argv[2]));
async function shoot(worker) {
  while (queue.length) {
    const [name, hash, budget] = queue.shift(), out = path.join(OUT, name + '.png');
    if (fs.existsSync(out)) fs.unlinkSync(out);
    await new Promise(done => spawn(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
      '--user-data-dir=' + path.join(os.tmpdir(), 'xnrt-shots-edge-' + worker), '--window-size=1280,760', '--virtual-time-budget=' + (budget || 20000),
      '--screenshot=' + out, BASE + '#' + hash], { stdio: 'ignore' }).on('close', done));
    for (let i = 0; i < 150 && !fs.existsSync(out); i++) await wait(200);
    await wait(300);
    console.log(name + ': ' + (fs.existsSync(out) ? fs.statSync(out).size + ' bytes' : 'MISSING'));
  }
}
(async () => {
  const server = spawn(process.execPath, [path.join(__dirname, 'serve.js')], { env: { ...process.env, PORT: String(PORT) }, stdio: 'ignore' });
  await wait(1000);
  await Promise.all([1, 2, 3].map(shoot));
  server.kill();
})();
