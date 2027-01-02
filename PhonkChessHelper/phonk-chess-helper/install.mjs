import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { createHash } from 'node:crypto';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
const run = promisify(execFile);
export const root = path.dirname(fileURLToPath(import.meta.url));
const headers = { 'User-Agent': 'PhonkChess-Helper', Accept: 'application/vnd.github+json' };

async function findExe(dir) {
    for (const entry of await fs.readdir(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isFile() && /^stockfish.*\.exe$/i.test(entry.name)) return full;
        if (entry.isDirectory()) { const found = await findExe(full); if (found) return found; }
    }
}

export async function install({ offlineFallback = true } = {}) {
    const manifestPath = path.join(root, 'engine.json');
    let previous;
    try { previous = JSON.parse(await fs.readFile(manifestPath, 'utf8')); await fs.access(previous.executable); } catch { previous = undefined; }
    let release;
    try {
        const response = await fetch('https://api.github.com/repos/official-stockfish/Stockfish/releases/latest', { headers, signal: AbortSignal.timeout(12000) });
        if (!response.ok) throw new Error(`Release check: HTTP ${response.status}`);
        release = await response.json();
    } catch (error) {
        if (previous && offlineFallback) return { ...previous, updateWarning: error.message };
        throw error;
    }
    if (previous?.tag === release.tag_name) return previous;
    if (os.platform() !== 'win32') throw new Error('This launcher currently requires Windows.');
    const arch = os.arch() === 'arm64' ? 'arm64' : 'x86-64';
    const asset = release.assets.find(a => a.name === `stockfish-windows-${arch}-universal.zip`);
    if (!asset || !/^https:\/\/github\.com\/official-stockfish\/Stockfish\/releases\/download\//.test(asset.browser_download_url)) throw new Error('Official Windows universal build missing.');
    const target = path.join(root, 'engine', release.tag_name.replace(/[^a-zA-Z0-9_.-]/g, '_'));
    await fs.mkdir(target, { recursive: true });
    const archive = path.join(target, 'release.zip');
    let bytes;
    try { bytes = await fs.readFile(archive); } catch {}
    if (!bytes || bytes.length !== asset.size || asset.digest && asset.digest !== `sha256:${createHash('sha256').update(bytes).digest('hex')}`) {
        const download = await fetch(asset.browser_download_url, { headers, signal: AbortSignal.timeout(180000) });
        if (!download.ok) throw new Error(`Engine download: HTTP ${download.status}`);
        bytes = Buffer.from(await download.arrayBuffer());
    }
    if (bytes.length !== asset.size) throw new Error('Incomplete engine download.');
    const digest = createHash('sha256').update(bytes).digest('hex');
    if (asset.digest && asset.digest !== `sha256:${digest}`) throw new Error('Official download checksum did not match.');
    await fs.writeFile(archive, bytes);
    await run('tar.exe', ['-xf', archive, '-C', target], { windowsHide: true, timeout: 120000 });
    const executable = await findExe(target);
    if (!executable) throw new Error('Stockfish executable not found after extraction.');
    const manifest = { tag: release.tag_name, release: release.html_url, executable, sha256: digest, checkedAt: new Date().toISOString() };
    await fs.writeFile(manifestPath, JSON.stringify(manifest, null, 2));
    return manifest;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    install({ offlineFallback: false }).then(value => console.log(JSON.stringify(value))).catch(error => { console.error(error.message); process.exitCode = 1; });
}
