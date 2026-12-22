const test = require('node:test');
const assert = require('node:assert');
const { createServer } = require('../src/index');
const { Accounts } = require('../src/accounts/service');
const { MemoryAccountStore } = require('../src/accounts/store');
const coins = require('../src/accounts/coins');

const NOW = Date.parse('2026-12-20T12:00:00Z');
const pw = 'goodpass123';
const mk = (clock = { t: NOW }) => new Accounts({ store: new MemoryAccountStore(), secret: 'test-secret-'.repeat(4), rounds: 4, now: () => clock.t });

async function boot(accounts = mk()) {
  const srv = createServer({ accounts });
  await new Promise(r => srv.httpServer.listen(0, r));
  const url = `http://127.0.0.1:${srv.httpServer.address().port}`;
  const call = (method, path, body, token) => fetch(url + path, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : (typeof body === 'string' ? body : JSON.stringify(body)),
  }).then(async r => ({ status: r.status, body: await r.json().catch(() => null) }));
  const close = () => new Promise(r => { srv.io.close(); srv.httpServer.close(() => r()); });
  return { call, close, accounts };
}
const views = (n, prefix = 'view', at = NOW, kind = 'interstitial') =>
  Array.from({ length: n }, (_, i) => ({ id: `${prefix}${String(i).padStart(6, '0')}`, kind, at }));

test('Coins: constants are the agreed rate and minimum', () => {
  assert.strictEqual(coins.COINS_PER_WIN, 1);
  assert.strictEqual(coins.COINS_PER_RUPEE, 100);
  assert.strictEqual(coins.MIN_WITHDRAW_COINS, 1000);
  assert.strictEqual(coins.WIN_COIN_DAILY_CAP, 200);
});

test('Coins: each Online Win the server records (against the computer or a solo goal) adds 1 coin', async () => {
  const clock = { t: NOW };
  const a = mk(clock);
  const { user } = await a.register('Coiner', pw);
  let r = await a.recordBotWin(user.id, { game: 'chess', players: 2, durationMs: 60000 });
  assert.strictEqual(r.counted, true);
  clock.t += 11000;
  r = await a.recordBotWin(user.id, { game: 'sudoku', players: 1, durationMs: 60000 });   // solo goal reached
  assert.strictEqual(r.counted, true);
  const w = await a.coins.wallet(user.id);
  assert.deepStrictEqual([w.coins, w.onlineWins, w.coinsFromWins], [2, 2, 2]);
});

test('Coins: a refused win report adds no coin', async () => {
  const a = mk();
  const { user } = await a.register('Coiner', pw);
  assert.strictEqual((await a.recordBotWin(user.id, { game: 'sudoku', players: 1, durationMs: 3000 })).counted, false);
  assert.strictEqual((await a.recordBotWin(user.id, { game: 'sudoku', players: 0, durationMs: 60000 })).counted, false);
  const w = await a.coins.wallet(user.id);
  assert.deepStrictEqual([w.coins, w.onlineWins], [0, 0]);
});

test('Coins: ad views no longer earn coins (old app batches are acknowledged, balance unchanged)', async () => {
  const a = mk();
  const { user } = await a.register('Coiner', pw);
  await a.store.addAdCoins(user.id, 7, 7);          // coins earned from ads before the change stay
  const r = await a.coins.recordAdViews(user.id, views(5));
  assert.strictEqual(r.credited, 0);
  assert.strictEqual(r.accepted.length, 5);
  assert.strictEqual(r.coins, 7);
  await assert.rejects(a.coins.recordAdViews(user.id, []), e => e.code === 'INVALID_PAYLOAD');
  await assert.rejects(a.coins.recordAdViews(user.id, views(51)), e => e.code === 'INVALID_PAYLOAD');
});

test('Coins: at most 200 coins a day from Online Wins (IST day)', async () => {
  const clock = { t: NOW };
  const a = mk(clock);
  const { user } = await a.register('Coiner', pw);
  for (let i = 0; i < coins.WIN_COIN_DAILY_CAP + 3; i++) assert.strictEqual(await a.coins.creditWin(user.id), i < coins.WIN_COIN_DAILY_CAP);
  let w = await a.coins.wallet(user.id);
  assert.strictEqual(w.coins, coins.WIN_COIN_DAILY_CAP);
  clock.t += 864e5;
  assert.strictEqual(await a.coins.creditWin(user.id), true);
  w = await a.coins.wallet(user.id);
  assert.strictEqual(w.coins, coins.WIN_COIN_DAILY_CAP + 1);
});

test('Coins: withdrawal needs 1000+ coins, a UPI ID, holds the coins once', async () => {
  const a = mk();
  const { user } = await a.register('Payee', pw);
  await a.store.addAdCoins(user.id, 1250, 1250);
  const ok = { coins: 1200, upi: 'payee.name@okaxis', requestId: 'req00000001' };
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, coins: 900 }), e => e.code === 'INVALID_AMOUNT');
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, coins: 1050 }), e => e.code === 'INVALID_AMOUNT');
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, coins: '1200' }), e => e.code === 'INVALID_AMOUNT');
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, coins: 1300 }), e => e.code === 'NOT_ENOUGH_COINS');
  for (const upi of ['', 'noatsign', '@okaxis', 'a@', 'name@ok axis', 'x'.repeat(100) + '@ok', 42])
    await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, upi }), e => e.code === 'INVALID_UPI', String(upi));
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, requestId: 'x' }), e => e.code === 'INVALID_PAYLOAD');
  const r = await a.coins.requestWithdrawal(user.id, ok);
  assert.strictEqual(r.repeated, false);
  assert.deepStrictEqual([r.coins, r.withdrawal.coins, r.withdrawal.rupees, r.withdrawal.status], [50, 1200, 12, 'pending']);
  assert.strictEqual(r.withdrawal.upi, 'pa********@okaxis');
  const again = await a.coins.requestWithdrawal(user.id, ok);   // a retried tap
  assert.strictEqual(again.repeated, true);
  assert.strictEqual(again.withdrawal.id, r.withdrawal.id);
  assert.strictEqual(again.coins, 50);
  await assert.rejects(a.coins.requestWithdrawal(user.id, { ...ok, requestId: 'req00000002', coins: 1000 }), e => e.code === 'NOT_ENOUGH_COINS');
  const w = await a.coins.wallet(user.id);
  assert.deepStrictEqual([w.coins, w.coinsRequested, w.withdrawals.length], [50, 1200, 1]);
  assert.ok(!JSON.stringify(w).includes('payee.name'), 'full UPI ID never sent back');
  assert.strictEqual(a.store.withdrawals[0].upi, 'payee.name@okaxis', 'stored in full for the payout');
});

test('Coins HTTP: own auth only, validation, deletion clears data', async () => {
  const s = await boot();
  try {
    for (const [m, p] of [['GET', '/api/coins'], ['POST', '/api/coins/ads'], ['POST', '/api/coins/withdraw']]) {
      assert.strictEqual((await s.call(m, p, m === 'GET' ? undefined : {})).status, 401, p);
      assert.strictEqual((await s.call(m, p, m === 'GET' ? undefined : {}, 'not.a.validtoken')).status, 401, p);
    }
    const me = (await s.call('POST', '/api/auth/register', { username: 'Alice', password: pw })).body;
    const other = (await s.call('POST', '/api/auth/register', { username: 'Bobby', password: pw })).body;
    let r = await s.call('POST', '/api/coins/ads', { views: views(4) }, me.token);
    assert.strictEqual(r.status, 200);
    assert.deepStrictEqual([r.body.credited, r.body.coins], [0, 0], 'ads earn no coins');
    await s.accounts.recordBotWin(me.user.id, { game: 'chess', players: 2, durationMs: 60000 });
    r = await s.call('GET', '/api/coins', undefined, me.token);
    assert.deepStrictEqual([r.body.coins, r.body.onlineWins, r.body.rules.minWithdrawCoins, r.body.rules.coinsPerWin], [1, 1, 1000, 1]);
    assert.strictEqual((await s.call('GET', '/api/coins', undefined, other.token)).body.coins, 0);
    assert.strictEqual((await s.call('POST', '/api/coins/ads', { views: 'x' }, me.token)).status, 400);
    assert.strictEqual((await s.call('POST', '/api/coins/ads', '{bad json', me.token)).status, 400);
    r = await s.call('POST', '/api/coins/withdraw', { coins: 1000, upi: 'alice@ybl', requestId: 'abcdefgh1' }, me.token);
    assert.strictEqual(r.status, 400);
    assert.strictEqual(r.body.error, 'NOT_ENOUGH_COINS');
    await s.accounts.store.addAdCoins(me.user.id, 0, 1000);
    r = await s.call('POST', '/api/coins/withdraw', { coins: 1000, upi: 'alice@ybl', requestId: 'abcdefgh1' }, me.token);
    assert.strictEqual(r.status, 201);
    assert.deepStrictEqual([r.body.coins, r.body.withdrawal.rupees], [1, 10]);
    assert.strictEqual((await s.call('DELETE', '/api/account', { password: pw }, me.token)).status, 200);
    assert.strictEqual(s.accounts.store.withdrawals.length, 0);
    assert.ok(![...s.accounts.store.adViews].some(k => k.startsWith(me.user.id)));
  } finally { await s.close(); }
});
