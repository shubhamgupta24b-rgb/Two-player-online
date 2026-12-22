const test = require('node:test');
const assert = require('node:assert');
const { io } = require('socket.io-client');
const { createServer } = require('../src/index');
const { Accounts } = require('../src/accounts/service');
const { MemoryAccountStore } = require('../src/accounts/store');
const contest = require('../src/accounts/contest');

const BEFORE_END = Date.parse('2026-12-20T12:00:00Z');
const mk = (now = () => BEFORE_END) => new Accounts({ store: new MemoryAccountStore(), secret: 'test-secret-'.repeat(4), rounds: 4, now });
const pw = 'goodpass123';

async function boot(accounts = mk()) {
  const srv = createServer({ accounts });
  await new Promise(r => srv.httpServer.listen(0, r));
  const url = `http://127.0.0.1:${srv.httpServer.address().port}`;
  const call = (method, path, body, token) => fetch(url + path, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : (typeof body === 'string' ? body : JSON.stringify(body)),
  }).then(async r => ({ status: r.status, body: await r.json().catch(() => null), headers: r.headers }));
  const close = () => new Promise(r => { srv.io.close(); srv.httpServer.close(() => r()); });
  return { srv, url, call, close, accounts };
}

/** Plays a server-run Memory game to the end with [winner] taking the last pair. */
function finishMemory(rm, hostId, winnerId) {
  const room = rm.roomOf(hostId);
  const s = room.game;
  s.cards.forEach(c => { c.matched = true; });
  const pair = s.cards.filter(c => c.value === s.cards[0].value);
  pair.forEach(c => { c.matched = false; });
  s.turn = winnerId; s.phase = 'turn'; s.picks = [];
  s.scores[winnerId] = 10;
  rm.gameAction(winnerId, { type: 'memory:flip', payload: { id: pair[0].id }, seq: 100 });
  rm.gameAction(winnerId, { type: 'memory:flip', payload: { id: pair[1].id }, seq: 101 });
  assert.strictEqual(room.status, 'finished');
}
const settle = () => new Promise(r => setTimeout(r, 20));

test('Accounts: sign up, sign in, validation, unique usernames (any case)', async () => {
  const a = mk();
  const r = await a.register('Shubham_1', pw);
  assert.match(r.token, /^[\w-]+\.[\w-]+\.[\w-]+$/);
  assert.match(r.user.id, /^acct_/);
  assert.strictEqual(r.user.username, 'Shubham_1');
  assert.ok(!JSON.stringify(r).includes(pw), 'password never returned');
  await assert.rejects(a.register('shubham_1', pw), e => e.code === 'USERNAME_TAKEN');
  await assert.rejects(a.register('ab', pw), e => e.code === 'INVALID_USERNAME');
  await assert.rejects(a.register('1abc', pw), e => e.code === 'INVALID_USERNAME');
  await assert.rejects(a.register('bad name', pw), e => e.code === 'INVALID_USERNAME');
  await assert.rejects(a.register('admin', pw), e => e.code === 'USERNAME_TAKEN');
  await assert.rejects(a.register('Okname', 'short1'), e => e.code === 'WEAK_PASSWORD');
  await assert.rejects(a.register('Okname', 'onlyletters'), e => e.code === 'WEAK_PASSWORD');
  await assert.rejects(a.register('Okname', 'x'.repeat(73) + '1'), e => e.code === 'WEAK_PASSWORD');
  await assert.rejects(a.register('Okname', 'okname1234'), e => e.code === 'WEAK_PASSWORD', 'contains username');
  await assert.rejects(a.register('Okname', 12345678), e => e.code === 'WEAK_PASSWORD');
  const l = await a.login('SHUBHAM_1', pw);
  assert.strictEqual(l.user.id, r.user.id);
  await assert.rejects(a.login('Shubham_1', 'wrongpass1'), e => e.code === 'INVALID_CREDENTIALS');
  await assert.rejects(a.login('nobody_here', pw), e => e.code === 'INVALID_CREDENTIALS', 'same error for unknown user');
  await assert.rejects(a.login({}, pw), e => e.code === 'INVALID_CREDENTIALS');
});

test('Accounts: passwords are stored only as bcrypt hashes', async () => {
  const a = mk();
  await a.register('hashme', pw);
  const raw = [...a.store.byId.values()][0];
  assert.match(raw.passwordHash, /^\$2[aby]\$04\$/);
  assert.ok(!JSON.stringify(raw).includes(pw));
});

test('Accounts: tokens die after sign-out everywhere and after deletion', async () => {
  const a = mk();
  const { token, user } = await a.register('tokens', pw);
  assert.strictEqual((await a.verify(token)).id, user.id);
  await assert.rejects(a.verify(token + 'x'), e => e.code === 'UNAUTHORIZED');
  await a.logoutEverywhere(user.id);
  await assert.rejects(a.verify(token), e => e.code === 'UNAUTHORIZED');
  const t2 = (await a.login('tokens', pw)).token;
  await assert.rejects(a.deleteAccount(user.id, 'wrongpass1'), e => e.code === 'INVALID_CREDENTIALS');
  assert.ok(await a.deleteAccount(user.id, pw));
  await assert.rejects(a.verify(t2), e => e.code === 'UNAUTHORIZED');
  await assert.rejects(a.login('tokens', pw), e => e.code === 'INVALID_CREDENTIALS');
  // The name is free again.
  await a.register('tokens', pw);
});

test('Wins: only sole winners of server-run games between signed-in accounts count', async () => {
  const a = mk();
  const x = (await a.register('xplayer', pw)).user.id, y = (await a.register('yplayer', pw)).user.id;
  const room = (gameType, players) => ({ gameType, players });
  const P = (userId, accountId) => ({ userId, accountId });
  const win = (gameType, winners) => ({ gameType, winners });
  assert.strictEqual(await a.recordMatch(room('memory', [P(x, x), P(y, y)]), win('memory', [x])), x);
  assert.strictEqual(await a.recordMatch(room('ludo', [P(x, x), P(y, y)]), win('ludo', [x])), x, 'relay games count too');
  assert.strictEqual(await a.recordMatch(room('nitro_knockout', [P(x, x), P(y, y)]), win('nitro_knockout', [x])), x);
  assert.strictEqual(await a.recordMatch(room('memory', [P(x, x), P(y, y)]), win('memory', [x, y])), null, 'tie');
  assert.strictEqual(await a.recordMatch(room('memory', [P(x, x), P('g1')]), win('memory', [x])), null, 'vs guest only');
  assert.strictEqual(await a.recordMatch(room('memory', [P('g1'), P(y, y)]), win('memory', ['g1'])), null, 'guest winner');
  assert.strictEqual(await a.recordMatch(room('memory', [P(x, x)]), win('memory', [x])), null, 'solo');
  assert.strictEqual((await a.store.findById(x)).wins, 3);
  assert.strictEqual((await a.store.findById(y)).wins, 0);
});

test('Wins: daily caps against the same opponents and in total', async () => {
  const a = mk();
  const ids = [];
  for (const n of ['capa', 'capb', 'capc']) ids.push((await a.register(n, pw)).user.id);
  const [x, y, z] = ids;
  const m = opp => a.recordMatch({ gameType: 'memory', players: [{ userId: x, accountId: x }, { userId: opp, accountId: opp }] }, { gameType: 'memory', winners: [x] });
  for (let i = 0; i < contest.DAILY_CAP_SAME_OPPONENTS; i++) assert.strictEqual(await m(y), x);
  assert.strictEqual(await m(y), null, 'capped vs y today');
  assert.strictEqual(await m(z), x, 'a different opponent still counts');
  assert.strictEqual((await a.store.findById(x)).wins, contest.DAILY_CAP_SAME_OPPONENTS + 1);
});

test('Leaderboard: no end date, wins keep counting after 1 Jan 2027 and the board never freezes', async () => {
  let now = Date.parse('2026-12-31T18:29:59.999Z');
  const a = mk(() => now);
  const x = (await a.register('lastmin', pw)).user.id, y = (await a.register('other', pw)).user.id;
  const m = () => a.recordMatch({ gameType: 'guess_who', players: [{ userId: x, accountId: x }, { userId: y, accountId: y }] }, { gameType: 'guess_who', winners: [x] });
  assert.strictEqual(await m(), x);
  now = Date.parse('2026-12-31T18:30:00.000Z');
  assert.strictEqual(await m(), x, 'counts at the old end time');
  now = Date.parse('2030-06-01T00:00:00.000Z');
  assert.strictEqual(await m(), x, 'counts years later');
  const b = await a.leaderboard({ meId: x });
  assert.strictEqual(b.contest.frozen, false);
  assert.strictEqual(b.contest.endsAt, undefined);
  assert.deepStrictEqual(b.top, [{ rank: 1, username: 'lastmin', wins: 3 }]);
  assert.deepStrictEqual(b.me, { username: 'lastmin', wins: 3, rank: 1 });
});

test('Leaderboard: most wins first, equal wins ranked by who got there first, plus my rank', async () => {
  let now = BEFORE_END;
  const a = mk(() => now);
  const id = {};
  for (const n of ['alpha', 'bravo', 'charlie', 'delta', 'echo']) id[n] = (await a.register(n, pw)).user.id;
  const give = async (n, k) => { for (let i = 0; i < k; i++) { now += 1000; await a.store.addWin(id[n], now); } };
  await give('bravo', 2); await give('alpha', 3); await give('charlie', 2); await give('delta', 1);
  const b = await a.leaderboard({ limit: 3, meId: id.delta });
  assert.deepStrictEqual(b.top.map(r => [r.rank, r.username, r.wins]), [[1, 'alpha', 3], [2, 'bravo', 2], [3, 'charlie', 2]]);
  assert.deepStrictEqual(b.me, { username: 'delta', wins: 1, rank: 4 });
  assert.deepStrictEqual((await a.leaderboard({ meId: id.echo })).me, { username: 'echo', wins: 0, rank: null }, 'no wins: unranked');
  assert.strictEqual(b.contest.prizeRanks, undefined, 'no prize ranks any more');
  assert.strictEqual(b.contest.timeZone, 'Asia/Kolkata');
  assert.strictEqual((await a.leaderboard({ limit: 999 })).top.length, 4, 'clamped, zero-win accounts hidden');
});

test('HTTP: register, login, me, leaderboard, delete; errors and pages', async () => {
  const { call, url, close } = await boot();
  const reg = await call('POST', '/api/auth/register', { username: 'webuser', password: pw });
  assert.strictEqual(reg.status, 201);
  assert.ok(reg.body.ok && reg.body.token && reg.body.user.id.startsWith('acct_'));
  assert.strictEqual((await call('POST', '/api/auth/register', { username: 'WEBUSER', password: pw })).status, 409);
  assert.strictEqual((await call('POST', '/api/auth/register', { username: 'x', password: pw })).body.error, 'INVALID_USERNAME');
  const login = await call('POST', '/api/auth/login', { username: 'webuser', password: pw });
  assert.strictEqual(login.status, 200);
  const bad = await call('POST', '/api/auth/login', { username: 'webuser', password: 'nopenope1' });
  assert.deepStrictEqual([bad.status, bad.body.error], [401, 'INVALID_CREDENTIALS']);
  assert.strictEqual((await call('POST', '/api/auth/login', '{not json')).status, 400);
  assert.strictEqual((await call('POST', '/api/auth/login', { username: 'a', password: 'b'.repeat(5000) })).status, 413);
  const me = await call('GET', '/api/account/me', undefined, login.body.token);
  assert.deepStrictEqual(me.body.user, { id: reg.body.user.id, username: 'webuser', wins: 0 });
  assert.strictEqual((await call('GET', '/api/account/me')).status, 401);
  const board = await call('GET', '/api/leaderboard?limit=5', undefined, login.body.token);
  assert.strictEqual(board.status, 200);
  assert.strictEqual(board.body.contest.endsAt, undefined);
  assert.strictEqual(board.body.contest.frozen, false);
  assert.deepStrictEqual(board.body.me, { username: 'webuser', wins: 0, rank: null });
  assert.strictEqual((await call('GET', '/api/leaderboard?limit=abc')).status, 200);
  assert.strictEqual((await call('DELETE', '/api/account', { password: 'wrongpass1' }, login.body.token)).status, 401);
  const del = await call('DELETE', '/api/account', { password: pw }, login.body.token);
  assert.deepStrictEqual(del.body, { ok: true, deleted: true });
  assert.strictEqual((await call('GET', '/api/account/me', undefined, login.body.token)).status, 401);
  // Web deletion with username + password.
  await call('POST', '/api/auth/register', { username: 'webuser2', password: pw });
  assert.strictEqual((await call('POST', '/api/account/delete', { username: 'webuser2', password: 'wrongpass1' })).status, 401);
  assert.strictEqual((await call('POST', '/api/account/delete', { username: 'webuser2', password: pw })).body.deleted, true);
  const rules = await (await fetch(url + '/rules')).text();
  for (const s of ['Google is not a sponsor of or involved in this contest', 'No purchase necessary', 'Void where prohibited',
    'Online Wins', 'solo game you finish by reaching its goal', 'Who can enter', 'Organiser'])
    assert.ok(rules.includes(s), s);
  for (const s of ['T-shirt', 'Prize', 'prize', 'How winners are contacted', 'Top 3', 'top 3',
    '1 January 2027', '1 Jan 2027', 'Final results', 'Dates and time zone']) assert.ok(!rules.includes(s), 'no prize or end-date text: ' + s);
  assert.ok((await (await fetch(url + '/delete-account')).text()).includes('Delete my account'));
  const privacy = await (await fetch(url + '/privacy')).text();
  for (const s of ['bcrypt hash', '/delete-account', 'Google AdMob', '/rules']) assert.ok(privacy.includes(s), s);
  await close();
});

test('HTTP: failed logins for one username are rate limited', async () => {
  const { call, close } = await boot();
  await call('POST', '/api/auth/register', { username: 'target', password: pw });
  let last;
  for (let i = 0; i < 9; i++) last = await call('POST', '/api/auth/login', { username: 'target', password: 'wrongpass' + i });
  assert.strictEqual(last.status, 429);
  assert.ok(Number(last.headers.get('retry-after')) > 0);
  const blocked = await call('POST', '/api/auth/login', { username: 'target', password: pw });
  assert.strictEqual(blocked.status, 429, 'even the right password waits');
  await close();
});

test('HTTP: sign-ups per IP are rate limited', async () => {
  const { call, close } = await boot();
  const codes = [];
  for (let i = 0; i < 6; i++) codes.push((await call('POST', '/api/auth/register', { username: 'spam' + i, password: pw })).status);
  assert.deepStrictEqual(codes, [201, 201, 201, 201, 201, 429]);
  await close();
});

test('Server: accounts disabled answer 503 and nothing is counted', async () => {
  const a = new Accounts({ store: new MemoryAccountStore(), rounds: 4, enabled: false });
  const { call, close } = await boot(a);
  const r = await call('POST', '/api/auth/register', { username: 'nobody', password: pw });
  assert.deepStrictEqual([r.status, r.body.error], [503, 'ACCOUNTS_DISABLED']);
  assert.strictEqual((await call('GET', '/api/leaderboard')).body.top.length, 0);
  await close();
});

test('Sockets: account tokens connect as the account; guests cannot claim account ids', async () => {
  const { url, close, accounts } = await boot();
  const { token, user } = await accounts.register('sockuser', pw);
  const connect = t => new Promise(res => {
    const c = io(url, { auth: { token: t }, transports: ['websocket'], reconnection: false });
    c.on('connect', () => res({ ok: true, c }));
    c.on('connect_error', e => { c.close(); res({ ok: false, err: e.message }); });
  });
  const good = await connect(`jwt:${user.id}:${token}`);
  assert.ok(good.ok);
  const room = await new Promise(r => good.c.emit('create_room', { gameType: 'memory', maxPlayers: 2 }, r));
  assert.strictEqual(room.room.players[0].username, 'sockuser');
  assert.strictEqual(room.room.players[0].userId, user.id);
  assert.ok(!('accountId' in room.room.players[0]), 'not exposed');
  good.c.close();
  assert.strictEqual((await connect(`jwt:acct_someoneelse:${token}`)).ok, false, 'id must match the token');
  assert.strictEqual((await connect(`jwt:${user.id}:not.a.token`)).ok, false);
  assert.strictEqual((await connect(`dev:${user.id}:Faker`)).ok, false, 'guest cannot take an account id');
  const guest = await connect('dev:guest123:Guest');
  assert.ok(guest.ok, 'guests still play');
  guest.c.close();
  await close();
});

test('Rooms: a finished game (server-run or relay) credits the signed-in winner; guests do not', async () => {
  const { srv, close, accounts } = await boot();
  const rm = srv.rooms;
  const x = (await accounts.register('roomx', pw)).user, y = (await accounts.register('roomy', pw)).user;
  const ux = { userId: x.id, username: 'roomx', accountId: x.id }, uy = { userId: y.id, username: 'roomy', accountId: y.id };
  rm.createRoom(ux, { gameType: 'memory', maxPlayers: 2 });
  rm.joinRoom(uy, rm.roomOf(x.id).code); rm.setReady(y.id, true);
  rm.startGame(x.id);
  finishMemory(rm, x.id, y.id);
  await settle();
  assert.strictEqual((await accounts.store.findById(y.id)).wins, 1);
  assert.strictEqual((await accounts.store.findById(x.id)).wins, 0);
  // Same players, a relay game where the host phone reports scores: counts too.
  rm.returnToLobby(x.id); rm.selectGame(x.id, 'tic_tac_toe'); rm.setReady(y.id, true);
  rm.startGame(x.id);
  rm.gameAction(x.id, { type: 'relay:finish', payload: { scores: [5, 0] }, seq: 0 });
  await settle();
  assert.strictEqual((await accounts.store.findById(x.id)).wins, 1);
  // Against a guest: not counted.
  rm.returnToLobby(x.id);
  rm.leave(y.id);
  rm.joinRoom({ userId: 'guest1', username: 'G' }, rm.roomOf(x.id).code);
  rm.selectGame(x.id, 'memory'); rm.setReady('guest1', true);
  rm.startGame(x.id);
  finishMemory(rm, x.id, x.id);
  await settle();
  assert.strictEqual((await accounts.store.findById(x.id)).wins, 1, 'guest game adds no win');
  await close();
});

test('Server: a deleted account is disconnected from its live socket', async () => {
  const { url, call, close, accounts } = await boot();
  const { token, user } = await accounts.register('kickme', pw);
  const c = io(url, { auth: { token: `jwt:${user.id}:${token}` }, transports: ['websocket'], reconnection: false });
  await new Promise(r => c.on('connect', r));
  const gone = new Promise(r => c.on('disconnect', r));
  await call('DELETE', '/api/account', { password: pw }, token);
  await gone;
  c.close();
  await close();
});
