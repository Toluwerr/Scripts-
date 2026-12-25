import http from 'node:http';
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import readline from 'node:readline';
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { install, root } from './install.mjs';

export function validatePosition(input) {
    if (!input || typeof input.fen !== 'string' || input.fen.length > 200) throw new Error('Invalid FEN.');
    const validate = fen => {
        if (typeof fen !== 'string' || !/^[prnbqkPRNBQK1-8/]+ [wb] [KQkqA-Ha-h-]+ (?:[a-h][36]|-) \d{1,5} [1-9]\d{0,5}$/.test(fen)) throw new Error('Invalid FEN.');
        const board = fen.split(' ')[0];
        const ranks = board.split('/');
        if (ranks.length !== 8 || ranks.some(r => [...r].reduce((n, c) => n + (/\d/.test(c) ? Number(c) : 1), 0) !== 8)) throw new Error('Invalid board dimensions.');
        if ((board.match(/K/g) || []).length !== 1 || (board.match(/k/g) || []).length !== 1) throw new Error('Position needs both kings.');
        if (/[pP]/.test(ranks[0] + ranks[7])) throw new Error('Invalid pawn rank.');
        return fen;
    };
    const fen = validate(input.fen);
    const startFen = input.startFen ? validate(input.startFen) : fen;
    const moves = input.moves ?? [];
    if (!Array.isArray(moves) || moves.length > 2000 || moves.some(m => typeof m !== 'string' || !/^[a-h][1-8][a-h][1-8][qrbn]?$/.test(m))) throw new Error('Invalid move history.');
    return { fen, startFen, moves, full: input.full !== false, elo: Number(input.elo), milliseconds: Math.max(100, Math.min(3000, Number(input.milliseconds) || 700)), chess960: input.chess960 === true };
}

export class Engine {
    constructor(manifest) {
        this.manifest = manifest;
        this.waiters = new Set();
        this.options = {};
        this.queue = Promise.resolve();
        this.pending = 0;
    }
    async start() {
        this.dead = false;
        this.process = spawn(this.manifest.executable, [], { cwd: path.dirname(this.manifest.executable), windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
        const child = this.process;
        this.lines = readline.createInterface({ input: this.process.stdout });
        this.lines.on('line', line => {
            if (line.startsWith('id name ')) this.name = line.slice(8);
            const option = line.match(/^option name (.+?) type spin default (-?\d+) min (-?\d+) max (-?\d+)/);
            if (option) this.options[option[1]] = { default: +option[2], min: +option[3], max: +option[4] };
            if (line.startsWith('info ') && /\bpv /.test(line) && !/\bmultipv [2-9]/.test(line)) this.info = line;
            for (const waiter of [...this.waiters]) if (waiter.predicate(line)) waiter.resolve(line);
        });
        this.process.stderr.on('data', data => { this.lastStderr = String(data).slice(-1000); });
        const failed = error => {
            if (this.process !== child) return;
            this.dead = true;
            for (const waiter of [...this.waiters]) waiter.reject(error instanceof Error ? error : new Error('Stockfish stopped.'));
        };
        this.process.on('error', failed);
        this.process.stdin.on('error', failed);
        this.process.on('exit', code => failed(new Error(`Stockfish exited (${code}).`)));
        await this.commandUntil('uci', line => line === 'uciok', 20000);
        this.send(`setoption name Threads value ${Math.max(1, Math.min(4, Math.floor(os.availableParallelism() / 2)))}`);
        this.send('setoption name Hash value 64');
        this.send('setoption name Ponder value false');
        this.send('setoption name MultiPV value 1');
        await this.commandUntil('isready', line => line === 'readyok');
        return this;
    }
    send(command) { if (this.dead) throw new Error('Stockfish is not running.'); this.process.stdin.write(command + '\n'); }
    commandUntil(command, predicate, timeout = 6000) {
        return new Promise((resolve, reject) => {
            const finish = fn => value => { clearTimeout(timer); this.waiters.delete(waiter); fn(value); };
            const waiter = { predicate, resolve: finish(resolve), reject: finish(reject) };
            const timer = setTimeout(() => waiter.reject(new Error('Stockfish response timed out.')), timeout);
            this.waiters.add(waiter);
            try { this.send(command); } catch (error) { waiter.reject(error); }
        });
    }
    analyze(input, signal) {
        const position = validatePosition(input);
        if (this.pending >= 6) return Promise.reject(new Error('Engine queue is full.'));
        this.pending += 1;
        const task = this.queue.then(async () => {
            if (signal?.aborted) throw new Error('Request cancelled.');
            if (this.dead) await this.start();
            const range = this.options.UCI_Elo;
            const elo = Math.round(Math.max(range.min, Math.min(range.max, position.elo || range.max)));
            this.send(`setoption name UCI_Chess960 value ${position.chess960}`);
            this.send(`setoption name UCI_LimitStrength value ${!position.full}`);
            this.send('setoption name Skill Level value 20');
            this.send(`setoption name UCI_Elo value ${elo}`);
            this.send(`position fen ${position.startFen}${position.moves.length ? ' moves ' + position.moves.join(' ') : ''}`);
            await this.commandUntil('isready', line => line === 'readyok');
            this.info = '';
            const cancel = () => { if (!this.dead) this.send('stop'); };
            signal?.addEventListener('abort', cancel, { once: true });
            let best;
            try { best = await this.commandUntil(`go movetime ${Math.round(position.milliseconds)}`, line => line.startsWith('bestmove '), position.milliseconds + 10000); }
            catch (error) { this.process.kill(); throw error; }
            finally { signal?.removeEventListener('abort', cancel); }
            const move = best.split(' ')[1];
            const score = this.info.match(/\bscore (cp|mate) (-?\d+)/);
            const depth = this.info.match(/\bdepth (\d+)/);
            const pv = this.info.split(' pv ')[1]?.split(' ') || [];
            return { fen: position.fen, move: /^[a-h][1-8][a-h][1-8][qrbn]?$/.test(move) ? move : null, score: score ? { type: score[1], value: +score[2] } : null, depth: depth ? +depth[1] : null, pv: pv.slice(0, 12), engine: this.name, full: position.full, elo: position.full ? null : elo };
        });
        this.queue = task.catch(() => {});
        return task.finally(() => { this.pending -= 1; });
    }
    close() { if (!this.dead) { try { this.send('quit'); } catch {} this.process.kill(); } }
}

export async function serve({ port = 24819, manifest } = {}) {
    manifest ??= await install({ offlineFallback: true });
    const engine = await new Engine(manifest).start();
    const token = randomBytes(24).toString('hex');
    const server = http.createServer(async (req, res) => {
        const reply = (status, data) => { if (!res.destroyed) { res.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' }); res.end(JSON.stringify(data)); } };
        if (req.headers.origin || !['127.0.0.1', '::ffff:127.0.0.1', '::1'].includes(req.socket.remoteAddress)) return reply(403, { error: 'Local executor requests only.' });
        if (req.headers.host !== `127.0.0.1:${port}` && req.headers.host !== `localhost:${port}`) return reply(403, { error: 'Invalid host.' });
        if (req.method === 'GET' && req.url === '/health') return reply(200, { application: 'rochess-advisor', ready: !engine.dead, name: engine.name, tag: manifest.tag, elo: engine.options.UCI_Elo, fullStrength: true, token, warning: manifest.updateWarning || null });
        if (req.method === 'POST' && req.url === '/shutdown' && req.headers.authorization === `Bearer ${token}`) { reply(200, { stopped: true }); setImmediate(stop); return; }
        if (req.method !== 'POST' || req.url !== '/analyze') return reply(404, { error: 'Not found.' });
        if (req.headers.authorization !== `Bearer ${token}`) return reply(401, { error: 'Reconnect advisor to helper.' });
        const controller = new AbortController();
        res.on('close', () => { if (!res.writableEnded) controller.abort(); });
        const timer = setTimeout(() => controller.abort(), 15000);
        try {
            let body = '';
            for await (const chunk of req) { body += chunk; if (body.length > 20000) throw new Error('Request is too large.'); }
            const result = await engine.analyze(JSON.parse(body), controller.signal);
            reply(200, result);
        } catch (error) { reply(400, { error: error.message }); }
        finally { clearTimeout(timer); }
    });
    try { await new Promise((resolve, reject) => { server.once('error', reject); server.listen(port, '127.0.0.1', resolve); }); }
    catch (error) { engine.close(); throw error; }
    port = server.address().port;
    const stop = () => { server.close(); engine.close(); };
    process.once('SIGINT', stop);
    process.once('SIGTERM', stop);
    console.log(JSON.stringify({ listening: `http://127.0.0.1:${port}`, engine: engine.name, elo: engine.options.UCI_Elo }));
    return { server, engine, stop };
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    serve().catch(error => { console.error(error.message); process.exitCode = 1; });
}
