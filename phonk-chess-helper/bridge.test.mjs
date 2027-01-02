import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { Engine, validatePosition, serve } from './bridge.mjs';

const initial = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
test('FEN and UCI input validation', () => {
    assert.equal(validatePosition({ fen: initial }).fen, initial);
    for (const fen of ['startpos', initial + '\nquit', '8/8/8/8/8/8/8/8 w - - 0 1', '8/8/8/8/8/8/8/Kk6 w - - 0 0']) assert.throws(() => validatePosition({ fen }));
    assert.throws(() => validatePosition({ fen: initial, moves: ['e2e4\nquit'] }));
    assert.throws(() => validatePosition({ fen: initial, startFen: 'bad' }));
    assert.equal(validatePosition({ fen: initial, milliseconds: 999999 }).milliseconds, 3000);
});
test('localhost bridge API and request boundaries', async () => {
    const manifest = JSON.parse(await fs.readFile(new URL('./engine.json', import.meta.url), 'utf8'));
    const service = await serve({ port: 0, manifest });
    const base = `http://127.0.0.1:${service.server.address().port}`;
    try {
        const health = await (await fetch(base + '/health')).json();
        assert.equal(health.application, 'rochess-advisor');
        assert.equal((await fetch(base + '/health', { headers: { Origin: 'https://example.com' } })).status, 403);
        assert.equal((await fetch(base + '/analyze', { method: 'POST', body: '{}' })).status, 401);
        const headers = { Authorization: `Bearer ${health.token}`, 'Content-Type': 'application/json' };
        assert.equal((await fetch(base + '/analyze', { method: 'POST', headers, body: JSON.stringify({ fen: 'bad' }) })).status, 400);
        const response = await fetch(base + '/analyze', { method: 'POST', headers, body: JSON.stringify({ fen: initial, full: true, milliseconds: 100 }) });
        assert.equal(response.status, 200);
        const result = await response.json();
        assert.equal(result.engine, health.name);
        assert.equal(result.fen, initial);
        assert.match(result.move, /^[a-h][1-8][a-h][1-8]$/);
    } finally { service.stop(); }
});
test('official engine handshake, full strength, mate, promotion, history, Elo and queue', async () => {
    const manifest = JSON.parse(await fs.readFile(new URL('./engine.json', import.meta.url), 'utf8'));
    const engine = await new Engine(manifest).start();
    try {
        assert.match(engine.name, /^Stockfish 19/);
        assert.ok(engine.options.UCI_Elo.min < engine.options.UCI_Elo.max);
        const mate = await engine.analyze({ fen: '7k/5Q2/6K1/8/8/8/8/8 w - - 0 1', milliseconds: 200 });
        assert.equal(mate.full, true);
        assert.equal(mate.elo, null);
        assert.equal(mate.score.type, 'mate');
        assert.equal(mate.score.value, 1);
        assert.match(mate.move, /^[a-h][1-8][a-h][1-8]$/);
        const promotion = await engine.analyze({ fen: '8/P7/8/8/8/6b1/5k2/7K w - - 0 1', milliseconds: 200 });
        assert.match(promotion.move, /^a7a8[qrbn]$/);
        const limited = await engine.analyze({ fen: initial, full: false, elo: 99999, milliseconds: 100 });
        assert.equal(limited.elo, engine.options.UCI_Elo.max);
        assert.equal(limited.full, false);
        const position = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';
        const history = await engine.analyze({ fen: position, startFen: initial, moves: ['e2e4'], milliseconds: 100 });
        assert.equal(history.fen, position);
        assert.match(history.move, /^[a-h][7-8][a-h][1-8]/);
        const pair = await Promise.all([engine.analyze({ fen: initial, full: false, elo: 1320, milliseconds: 100 }), engine.analyze({ fen: initial, full: true, milliseconds: 100 })]);
        assert.equal(pair[0].elo, 1320);
        assert.equal(pair[1].elo, null);
    } finally { engine.close(); }
});
