// Makes the GitHub release for the newest version in CHANGELOG.md: the tag vX.Y.Z on the pushed commit, that
// version's notes as its text, XNRT-X.Y.Z.zip (the addon's folder, ready to unzip into the game's AddOns folder) and
// XNRT-Sync-X.Y.Z.zip (the "Sync accounts" program on its own, for anyone with Node.js and several WoW accounts: the
// program files, the Lua runner it needs with its license files, and a README.txt).
// Needs git and the GitHub command line tool (gh), signed in.
//   node tools/release.js --dry   shows the tag, the commit, the notes and both zips with their file lists (built from
//                                 the commit into a temp folder and deleted again); says what a real run would refuse;
//                                 changes nothing, on GitHub or here
//   node tools/release.js         makes the release
//   node tools/release.js --sync-zip=<folder>   only builds XNRT-Sync-X.Y.Z.zip from the files as they are now (not
//                                 the commit) into that folder, for testing; no git checks, nothing on GitHub
// Run it AFTER `git push`: it refuses unless GitHub's main is the local HEAD, the addon's .toc carries that version, and
// the tag is still free (a push without a new "## vX.Y.Z" entry in CHANGELOG.md gets no release).
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const ROOT = path.join(__dirname, '..'), REPO = 'XNWLK/XNRT';
const dry = process.argv.includes('--dry');
const sh = (cmd, args) => execFileSync(cmd, args, { cwd: ROOT, encoding: 'utf8' }).trim();

const notes = fs.readFileSync(path.join(ROOT, 'CHANGELOG.md'), 'utf8').replace(/\r\n/g, '\n');
const m = /^## (v\d+\.\d+\.\d+)\n([\s\S]*?)(?=^## v\d+\.\d+\.\d+\n|(?![\s\S]))/m.exec(notes);
if (!m) throw new Error('No "## vX.Y.Z" entry found in CHANGELOG.md');
const tag = m[1], version = tag.slice(1);

// ---- the "Sync accounts" download ----
// The program files, as they lie in the repository (the .cmd runs tools\sync-accounts.js, which runs
// tools\sync-accounts.lua; its config and backups go to private\ inside the unzipped folder).
const SYNC_FILES = ['LICENSE', 'Sync accounts.cmd', 'tools/sync-accounts.js', 'tools/sync-accounts.lua'];
const SYNC_TOP = 'XNRT-Sync';
// the Lua runner (fengari) and its dependencies are copied into node_modules\ at the top, where sync-accounts.js
// looks first; fengari's tests and pictures are left out
const RUNNER_SKIP = { fengari: ['test', 'logo.png', 'logo.sketch', 'eslint.config.mjs', '.github'] };
function runnerFolder() {
  const found = [path.join(ROOT, 'node_modules'), path.join(ROOT, 'tools', 'node_modules'),
    path.join(ROOT, '..', 'warlock-sim-addon', 'tools', 'node_modules'), 'C:/Claude/warlock-sim-addon/tools/node_modules']
    .find(d => fs.existsSync(path.join(d, 'fengari', 'package.json')));
  if (!found) throw new Error('fengari not found (node_modules, tools/node_modules or ../warlock-sim-addon/tools/node_modules)');
  return found;
}
function readMe() {
  return [
    'XNRT - Sync accounts ' + version,
    '',
    'For players with several WoW accounts on one PC. It joins the XNRT data of all of them: every',
    'account then has the raid logs of every account (Raid and History tabs), the team names, and the',
    'raid lockouts of all your characters. Before it changes anything it backs up every file.',
    '',
    'How to use it',
    '1. Install Node.js once, the LTS version, from https://nodejs.org. Nothing else is needed.',
    '2. Unzip this folder anywhere (for example into Documents). Keep everything in it together.',
    '3. Close the game, then double-click "Sync accounts.cmd". Leave the window open until it says',
    '   "Done", then press a key to close it.',
    '',
    'If the game is still running, it waits until every game window is closed and then does the work',
    '(the game saves its data when it closes and would undo the sync otherwise).',
    '',
    'Your WoW folder: it looks in C:\\Program Files (x86)\\World of Warcraft\\_forever_\\WTF. If your game',
    'is somewhere else, it asks once: type or paste the path of your World of Warcraft folder (or its',
    '_forever_ folder) and press Enter. The answer is kept in private\\sync-accounts.json in this folder.',
    '',
    'Deleted logs: a raid log you deleted on one account is deleted on all of them and does not come',
    'back. A log that is still being recorded is left alone until you stop it.',
    '',
    'Backups: in this folder, under private\\backups, one folder per run (the last 10 are kept). Each file',
    'there is named after its account: to undo a sync, close the game and copy it back as',
    'XNRT.lua into WTF\\Account\\<that account>\\SavedVariables.',
    '',
    'Run it again whenever you want the other accounts to be up to date (for example after a raid on',
    'another account): close the game and double-click "Sync accounts.cmd" again.',
    '',
    'The folder node_modules holds the Lua runner this program uses, each part with its license file.',
    '',
    'XNRT: https://github.com/' + REPO,
    ''
  ].join('\r\n');
}
// builds XNRT-Sync-<version>.zip into outDir; read(file) gives a repository file's bytes (from the commit or the disk);
// gives the zip's path and the files in it ([name, bytes])
function buildSyncZip(outDir, read) {
  const stage = fs.mkdtempSync(path.join(os.tmpdir(), 'xnrt-sync-')), top = path.join(stage, SYNC_TOP);
  try {
    for (const f of SYNC_FILES) {
      let data = read(f);
      // the .cmd needs Windows line ends (cmd.exe misreads some lines without them)
      if (/\.cmd$/.test(f)) data = Buffer.from(data.toString('utf8').replace(/\r?\n/g, '\r\n'), 'utf8');
      fs.mkdirSync(path.dirname(path.join(top, f)), { recursive: true });
      fs.writeFileSync(path.join(top, f), data);
    }
    fs.writeFileSync(path.join(top, 'README.txt'), readMe());
    // fengari and everything it needs (read from each package.json), each with its license
    const src = runnerFolder(), done = new Set(), todo = ['fengari'];
    while (todo.length) {
      const name = todo.shift();
      if (done.has(name)) continue;
      done.add(name);
      const from = path.join(src, name), pkg = path.join(from, 'package.json');
      if (!fs.existsSync(pkg)) throw new Error('fengari needs "' + name + '", not found in ' + src);
      const skip = RUNNER_SKIP[name] || [];
      fs.cpSync(from, path.join(top, 'node_modules', name), { recursive: true,
        filter: p => !skip.includes(path.relative(from, p).split(path.sep)[0]) });
      if (!fs.readdirSync(from).some(n => /^licen[cs]e/i.test(n))) throw new Error(name + ' has no license file');
      todo.push(...Object.keys(JSON.parse(fs.readFileSync(pkg, 'utf8')).dependencies || {}));
    }
    const files = [];
    (function walk(d) {
      for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : 1)) {
        const p = path.join(d, e.name);
        if (e.isDirectory()) walk(p); else files.push([path.relative(stage, p).split(path.sep).join('/'), fs.statSync(p).size]);
      }
    })(top);
    fs.mkdirSync(outDir, { recursive: true });
    const zip = path.join(outDir, 'XNRT-Sync-' + version + '.zip');
    if (fs.existsSync(zip)) fs.unlinkSync(zip);
    // .NET's zip writer (through PowerShell), file by file so the names inside use '/' (Windows PowerShell's own
    // Compress-Archive and CreateFromDirectory write '\', which some unzip programs do not take as folders);
    // one folder XNRT-Sync at the top
    execFileSync('powershell', ['-NoProfile', '-NonInteractive', '-Command',
      'Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem; ' +
      '$b = (Get-Item -LiteralPath $env:XNRT_SYNC_SRC).Parent.FullName; ' +
      '$z = [IO.Compression.ZipFile]::Open($env:XNRT_SYNC_ZIP, [IO.Compression.ZipArchiveMode]::Create); ' +
      'try { Get-ChildItem -LiteralPath $env:XNRT_SYNC_SRC -Recurse -File -Force | ForEach-Object { ' +
      '$n = $_.FullName.Substring($b.Length + 1).Replace([char]92, [char]47); ' +
      '[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $_.FullName, $n, ' +
      '[IO.Compression.CompressionLevel]::Optimal) } } finally { $z.Dispose() }'],
      { env: Object.assign({}, process.env, { XNRT_SYNC_SRC: top, XNRT_SYNC_ZIP: zip }), stdio: 'inherit' });
    return { zip, files };
  } finally { fs.rmSync(stage, { recursive: true, force: true }); }
}
const syncArg = process.argv.find(a => a.startsWith('--sync-zip='));
if (syncArg) {
  const { zip, files } = buildSyncZip(path.resolve(syncArg.slice(11)), f => fs.readFileSync(path.join(ROOT, f)));
  console.log('built ' + zip + ' (' + fs.statSync(zip).size + ' bytes, ' + files.length + ' files, from the files on disk)');
  process.exit(0);
}

// GitHub shows every line break of a release text, so wrapped lines are joined to their bullet.
const body = m[2].trim().split('\n').reduce((out, line) => {
  if (/^\s+\S/.test(line) && out.length && !/^\s*[-*] /.test(line)) out[out.length - 1] += ' ' + line.trim(); else out.push(line);
  return out;
}, []).join('\n') +
  '\n\n**Install:** unzip `XNRT-' + version + '.zip` into `World of Warcraft\\_forever_\\Interface\\AddOns` (over the old folder, if there is one), restart the game, type `/xnrt`.' +
  ' · [Full changelog](https://github.com/' + REPO + '/blob/main/CHANGELOG.md)\n' +
  '\n**Several WoW accounts:** `XNRT-Sync-' + version + '.zip` joins the raid logs, team names and lockouts of all your accounts on one PC. Install Node.js (LTS) once, unzip it anywhere, close the game and double-click `Sync accounts.cmd` (more in its `README.txt`).\n';

// a real run stops at the first problem; a dry run lists them and goes on
const problems = [];
const refuse = msg => { if (!dry) throw new Error(msg); problems.push(msg); };
const head = sh('git', ['rev-parse', 'HEAD']);
const remote = sh('git', ['ls-remote', 'origin', 'refs/heads/main']).split(/\s+/)[0];
if (head !== remote) refuse('GitHub main (' + (remote || 'none').slice(0, 7) + ') is not the local HEAD (' + head.slice(0, 7) + '): push first.');
const toc = (sh('git', ['show', head + ':XNRT/XNRT.toc']).match(/^## Version:\s*(\S+)/m) || [])[1];
if (toc !== version) refuse('CHANGELOG.md says ' + version + ', the addon\'s .toc says ' + toc + '.');
if (sh('git', ['ls-remote', '--tags', 'origin', 'refs/tags/' + tag])) refuse('Tag ' + tag + ' exists on GitHub already: nothing to do (a new release needs a new "## vX.Y.Z" entry in CHANGELOG.md).');

console.log('tag     ' + tag + '\ncommit  ' + head.slice(0, 7) + '\n--- notes ---\n' + body + '-------------');
// both zips from the commit's files: the addon's folder XNRT/... and the sync program XNRT-Sync/...
const fromHead = f => execFileSync('git', ['show', head + ':' + f], { cwd: ROOT, maxBuffer: 64 << 20 });
const out = fs.mkdtempSync(path.join(os.tmpdir(), 'xnrt-release-'));
const zip = path.join(out, 'XNRT-' + version + '.zip'), file = path.join(out, 'xnrt-release-notes.md');
try {
  sh('git', ['archive', '--format=zip', '--prefix=XNRT/', '-o', zip, head + ':XNRT']);
  const sync = buildSyncZip(out, fromHead), syncZip = sync.zip;
  const addonFiles = execFileSync('git', ['ls-tree', '-r', '-l', head + ':XNRT'], { cwd: ROOT, encoding: 'utf8' })
    .trim().split('\n').map(l => { const t = /^\S+ \S+ \S+\s+(\d+)\t(.*)$/.exec(l); return ['XNRT/' + t[2], +t[1]]; });
  const list = (name, size, files) => console.log(name + ' (' + size + ' bytes, ' + files.length + ' files)\n' +
    files.map(([n, b]) => '  ' + n + '  ' + b).join('\n'));
  if (dry) {
    console.log('would upload:');
    list(path.basename(zip), fs.statSync(zip).size, addonFiles);
    list(path.basename(syncZip), fs.statSync(syncZip).size, sync.files);
    if (problems.length) console.log('a real run would refuse:\n  ' + problems.join('\n  '));
    console.log('dry run: nothing created (both zips were built in the temp folder and deleted again)');
  } else {
    fs.writeFileSync(file, body);
    console.log(sh('gh', ['release', 'create', tag, zip, syncZip, '-R', REPO, '--target', head, '--title', 'XNRT ' + version, '--notes-file', file]));
    console.log('with ' + path.basename(zip) + ' (' + fs.statSync(zip).size + ' bytes) and ' + path.basename(syncZip) + ' (' + fs.statSync(syncZip).size + ' bytes)');
  }
} finally { fs.rmSync(out, { recursive: true, force: true }); }
if (!dry) {
  sh('git', ['fetch', '--tags', 'origin']);
  console.log('local tag: ' + sh('git', ['tag', '--list', tag]));
}
