import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {existsSync, readdirSync} from 'node:fs';
import {homedir} from 'node:os';
import {join} from 'node:path';

const exec = promisify(execFile);
const candidates = () => [
  process.env.BAILI_ANTIGRAVITY_APP,
  '/Applications/Antigravity.app',
  join(homedir(), 'Applications/Antigravity.app')
].filter(Boolean);

async function cmd(file, args) {
  const {stdout, stderr} = await exec(file, args, {timeout: 15000, maxBuffer: 1024 * 1024});
  return (stdout + '\n' + stderr).trim();
}

async function appInfo(bundle) {
  const exeDir = join(bundle, 'Contents', 'MacOS');
  if (!existsSync(exeDir)) return null;
  const names = readdirSync(exeDir).filter(x => !x.startsWith('.'));
  const exe = join(exeDir, names.find(x => x === 'Antigravity' || x.toLowerCase().includes('antigravity')) || names[0]);
  if (!existsSync(exe)) return null;
  const id = await cmd('/usr/bin/defaults', ['read', join(bundle, 'Contents', 'Info.plist'), 'CFBundleIdentifier']).catch(() => 'com.google.antigravity');
  const version = await cmd('/usr/bin/defaults', ['read', join(bundle, 'Contents', 'Info.plist'), 'CFBundleShortVersionString']).catch(() => 'unknown');
  const sig = await cmd('/usr/bin/codesign', ['-dv', '--verbose=4', bundle]).catch(() => '');
  const team = (sig.match(/TeamIdentifier=(.+)/) || [])[1] || 'unknown';
  return {bundle, exe, version, family: id, teamId: team, signature: 'Valid Apple', userSid: String(process.getuid()), running: []};
}

export async function inspect() {
  const seen = new Set();
  let app;
  for (const c of candidates()) {
    if (!seen.has(c) && existsSync(c)) {
      seen.add(c);
      app = await appInfo(c);
      if (app) break;
    }
  }
  if (!app) throw new Error('Cannot find Antigravity.app. Set BAILI_ANTIGRAVITY_APP to the application path.');
  const ps = await cmd('/bin/ps', ['-axo', 'pid=,comm=']).catch(() => '');
  app.running = ps.split('\n').filter(x => {
    const c = x.trim().replace(/^\d+\s+/, '');
    return c === app.exe || c.endsWith('/Antigravity.app/Contents/MacOS/Antigravity');
  }).map(x => x.trim());
  return app;
}

export async function port() {
  const s = await import('node:net');
  return await new Promise((resolve, reject) => {
    const server = s.createServer();
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => {
      const p = server.address().port;
      server.close(() => resolve(p));
    });
  });
}

export async function listener(p, expected) {
  const out = await cmd('/usr/sbin/lsof', ['-nP', `-iTCP:${p}`, '-sTCP:LISTEN', '-Fpctan']).catch(() => '');
  const pid = (out.match(/p(\d+)/) || [])[1];
  if (!pid) return {verified: false, reason: 'No loopback listener'};
  const owner = await cmd('/bin/ps', ['-p', pid, '-o', 'uid=']).catch(() => '');
  const command = await cmd('/bin/ps', ['-p', pid, '-o', 'comm=']).catch(() => '');
  const uid = String(process.getuid());
  const verified = owner.trim() === uid && (command.trim() === expected || command.includes('Antigravity.app/Contents/MacOS/Antigravity') || command.trim() === 'Antigravity');
  return {verified, pid, owner: owner.trim(), command: command.trim(), expected};
}

export async function verifyHubServer(pagePort, bundle) {
  if (!Number.isInteger(pagePort) || pagePort <= 0 || pagePort > 65535) return false;
  const out = await cmd('/usr/sbin/lsof', ['-nP', `-iTCP:${pagePort}`, '-sTCP:LISTEN', '-Fpctan']).catch(() => '');
  const pids = [...out.matchAll(/^p(\d+)$/gm)].map(m => m[1]);
  if (!pids.length) return false;
  const uid = String(process.getuid());
  const agyCli = join(homedir(), '.gemini', 'bin', 'agy');
  for (const pid of pids) {
    const owner = (await cmd('/bin/ps', ['-p', pid, '-o', 'uid=']).catch(() => '')).trim();
    const command = (await cmd('/bin/ps', ['-p', pid, '-o', 'comm=']).catch(() => '')).trim();
    if (owner !== uid) return false;
    const trusted = (bundle && command.startsWith(bundle + '/')) ||
      command.includes('Antigravity.app/Contents/') ||
      command.endsWith('/language_server') ||
      command === 'language_server' ||
      command === agyCli;
    if (!trusted) return false;
  }
  return true;
}
