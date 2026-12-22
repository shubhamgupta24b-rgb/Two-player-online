const test = require('node:test');
const assert = require('node:assert');
const { createServer } = require('../src/index');
const { Accounts } = require('../src/accounts/service');
const { MemoryAccountStore } = require('../src/accounts/store');
const contest = require('../src/accounts/contest');

const BEFORE_END = Date.parse('2026-12-20T12:00:00Z');
const pw = 'goodpass123';
let clock = BEFORE_END;
const mk = () => new Accounts({ store: new MemoryAccountStore(), secret: 'test-secret-'.repeat(4), rounds: 4, now: () => clock });
const win = (id, over = {}) => ({ game: 'checkers', players: 2, durationMs: 60_000, ...over });

test('Bot wins: one win each, any player count 2-6, shown on the leaderboard', async () => {
  clock = BEFORE_END;
  const a = mk();
  const x = (await a.register('alpha', pw)).user.id;
  for (const players of [2, 3, 4, 5, 6]) {
    clock += 11_000;
    assert.deepStrictEqual(await a.recordBotWin(x, win(x, { players, game: 'game' + players })), { counted: true }, `${players} players`);
  }
  const b = await a.leaderboard({ meId: x });
  assert.strictEqual(b.me.wins, 5);
  assert.strictEqual(b.me.rank, 1);
  assert.deepStrictEqual(b.mine, { online: 0, bots: 5 });
  assert.strictEqual(b.features.botWins, true);
  assert.strictEqual(b.top[0].wins, 5);
});

test('Bot wins: online wins and bot wins add up in one win count', async () => {
  clock = BEFORE_END;
  const a = mk();
  const x = (await a.register('alpha', pw)).user.id, y = (await a.register('bravo', pw)).user.id;
  const room = { gameType: 'memory', players: [{ userId: x, accountId: x }, { userId: y, accountId: y }] };
  await a.recordMatch(room, { gameType: 'memory', winners: [x] });
  await a.recordBotWin(x, win(x));
  const b = await a.leaderboard({ meId: x });
  assert.strictEqual(b.me.wins, 2);
  assert.deepStrictEqual(b.mine, { online: 1, bots: 1 });
});

test('Bot wins: sanity checks (game id, players, duration, pace, daily caps)', async () => {
  clock = BEFORE_END;
  const a = mk();
  const x = (await a.register('alpha', pw)).user.id;
  const why = async o => (await a.recordBotWin(x, o)).reason;
  assert.strictEqual(await why(win(x, { game: 'Bad Game!' })), 'INVALID_GAME');
  assert.strictEqual(await why(win(x, { game: 5 })), 'INVALID_GAME');
  assert.strictEqual(await why(win(x, { players: 0 })), 'INVALID_PLAYERS');
  assert.strictEqual(await why(win(x, { players: 7 })), 'INVALID_PLAYERS');
  assert.strictEqual(await why(win(x, { players: '2' })), 'INVALID_PLAYERS');
  assert.strictEqual(await why(win(x, { durationMs: 3000 })), 'TOO_SHORT');
  assert.strictEqual(await why(win(x, { durationMs: NaN })), 'TOO_SHORT');
  assert.strictEqual(await why(undefined), 'INVALID_GAME');
  assert.strictEqual((await a.recordBotWin(x, win(x))).counted, true);
  assert.strictEqual(await why(win(x)), 'TOO_FAST', 'two wins within seconds');
  // Per game: 5 a day.
  for (let i = 0; i < 4; i++) { clock += 11_000; assert.strictEqual((await a.recordBotWin(x, win(x))).counted, true); }
  clock += 11_000;
  assert.strictEqual(await why(win(x)), 'DAILY_LIMIT_GAME');
  // Total: 20 a day across games.
  for (let i = 0; i < 15; i++) { clock += 11_000; assert.strictEqual((await a.recordBotWin(x, win(x, { game: 'g' + i }))).counted, true, 'win ' + i); }
  clock += 11_000;
  assert.strictEqual(await why(win(x, { game: 'another_game' })), 'DAILY_LIMIT');
  assert.strictEqual((await a.leaderboard({ meId: x })).me.wins, 20);
  // The next IST day the caps reset.
  clock += 24 * 3600_000;
  assert.strictEqual((await a.recordBotWin(x, win(x))).counted, true);
  // No contest end: bot wins still count years later.
  clock = Date.parse('2030-06-01T00:00:00.000Z');
  assert.strictEqual((await a.recordBotWin(x, win(x, { game: 'late' }))).counted, true);
});

test('Bot wins over HTTP: needs sign-in, always answers 200 with counted, rate limited', async () => {
  clock = BEFORE_END;
  const accounts = mk();
  const srv = createServer({ accounts });
  await new Promise(r => srv.httpServer.listen(0, r));
  const url = `http://127.0.0.1:${srv.httpServer.address().port}`;
  const call = (method, path, body, token) => fetch(url + path, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  }).then(async r => ({ status: r.status, body: await r.json().catch(() => null) }));
  try {
    assert.strictEqual((await call('POST', '/api/wins/bot', win())).status, 401, 'guests are not ranked');
    assert.strictEqual((await call('POST', '/api/wins/bot', win(), 'not.a.token')).status, 401);
    const reg = await call('POST', '/api/auth/register', { username: 'httpuser', password: pw });
    const token = reg.body.token;
    const ok = await call('POST', '/api/wins/bot', win(), token);
    assert.strictEqual(ok.status, 200);
    assert.deepStrictEqual({ counted: ok.body.counted, wins: ok.body.wins }, { counted: true, wins: 1 });
    const short = await call('POST', '/api/wins/bot', win(null, { durationMs: 100 }), token);
    assert.deepStrictEqual({ s: short.status, c: short.body.counted, r: short.body.reason }, { s: 200, c: false, r: 'TOO_SHORT' });
    const board = await call('GET', '/api/leaderboard', undefined, token);
    assert.strictEqual(board.body.me.wins, 1);
    assert.strictEqual(board.body.features.botWins, true);
    let limited = 0;
    for (let i = 0; i < 20; i++) if ((await call('POST', '/api/wins/bot', win(), token)).status === 429) limited++;
    assert.ok(limited > 0, 'per-account rate limit');
  } finally { await new Promise(r => { srv.io.close(); srv.httpServer.close(() => r()); }); }
});

test('Bot wins: deleting the account removes its caps and wins', async () => {
  clock = BEFORE_END;
  const a = mk();
  const x = (await a.register('alpha', pw)).user.id;
  await a.recordBotWin(x, win(x));
  await a.deleteAccount(x, pw);
  assert.strictEqual((await a.leaderboard()).top.length, 0);
  await assert.rejects(a.recordBotWin(x, win(x)), e => e.code === 'UNAUTHORIZED');
});