// Crazy Colours and Crazy Colours: No Mercy online: played through the relay, with every
// player's hand published as a private per-seat view that only that player receives.
const test = require('node:test');
const assert = require('node:assert');
const { io } = require('socket.io-client');
const { createServer } = require('../src/index');
const registry = require('../src/games/registry');
const { RoomManager } = require('../src/rooms/RoomManager');
const { RANKED_GAMES } = require('../src/accounts/contest');

const IDS = { crazy_colours: [2, 6], crazy_colours_no_mercy: [2, 4] };
const users = ['a', 'b', 'c', 'd', 'e', 'f', 'g'];
const room = (n, hostId = 'a') => ({ hostId, players: users.slice(0, n).map(u => ({ userId: u, username: u.toUpperCase() })) });
const act = (g, s, u, type, payload) => g.onAction(s, u, { type, payload });

// A public table and three private hands with card ids that appear nowhere else.
const table = { counts: [3, 2, 4], top: 7, colour: 2, dir: 1, turn: 0, phase: 0, msg: 'A starts' };
const hands = [{ hand: [101, 102, 103] }, { hand: [201, 202] }, { hand: [301, 302, 303, 304], drawn: 304 }];
const others = (seat) => hands.filter((_, i) => i !== seat).flatMap(h => h.hand);
const leaks = (payload, seat) => {
  const json = JSON.stringify(payload);
  return others(seat).filter(id => json.includes(String(id)));
};

test('Crazy Colours games are relay games with their player limits, opt-in and ranked', () => {
  for (const [id, [min, max]] of Object.entries(IDS)) {
    const g = registry.get(id);
    assert.ok(g && g.relay && g.implemented, id);
    assert.deepStrictEqual([g.minPlayers, g.maxPlayers, g.optIn], [min, max, true], id);
    assert.ok(RANKED_GAMES.has(id), `${id} counts for Online Wins`);
    assert.throws(() => g.create(room(1)), e => e.code === 'NOT_ENOUGH_PLAYERS');
    assert.throws(() => g.create(room(max + 1)), e => e.code === 'NOT_ENOUGH_PLAYERS');
    for (let n = min; n <= max; n++) assert.strictEqual(g.create(room(n)).players.length, n);
  }
});

for (const id of Object.keys(IDS)) {
  test(`${id}: each player receives only their own hand`, () => {
    const g = registry.get(id);
    const s = g.create(room(3));
    act(g, s, 'a', 'relay:state', { state: table, views: hands, ack: 0 });
    users.slice(0, 3).forEach((u, seat) => {
      const pub = g.getPublicState(s, u);
      assert.deepStrictEqual(pub.state._seat, hands[seat], `${u} sees their own hand`);
      assert.deepStrictEqual(leaks(pub, seat), [], `${u} never receives another hand`);
      assert.strictEqual(pub.state.top, 7);
      assert.deepStrictEqual(pub.state.counts, [3, 2, 4], 'card counts are public');
    });
    // Someone outside the game (a spectator id) gets the table but no hand at all.
    const outsider = g.getPublicState(s, 'zz');
    assert.strictEqual(outsider.state._seat, undefined);
    assert.deepStrictEqual(leaks(outsider, -1), []);
    // The shared snapshot itself was never polluted with a seat.
    assert.strictEqual(s.state._seat, undefined);
  });

  test(`${id}: guests' moves reach only the host, and malformed hands are rejected atomically`, () => {
    const g = registry.get(id);
    const s = g.create(room(3));
    act(g, s, 'a', 'relay:state', { state: table, views: hands, ack: 0 });
    act(g, s, 'b', 'relay:input', { name: 'play', args: [201] });
    assert.deepStrictEqual(g.getPublicState(s, 'a').inputs.map(i => [i.from, i.name, i.args]), [['b', 'play', [201]]]);
    assert.deepStrictEqual(g.getPublicState(s, 'c').inputs, [], 'other guests do not see moves');
    assert.throws(() => act(g, s, 'b', 'relay:state', { state: table, views: hands }), e => e.code === 'NOT_HOST');
    const before = JSON.stringify(s);
    for (const views of [hands.slice(0, 2), [...hands, { hand: [] }], [hands[0], null, hands[2]], 'nope']) {
      assert.throws(() => act(g, s, 'a', 'relay:state', { state: { ...table, turn: 2 }, views, ack: 1 }), e => e.code === 'INVALID_PAYLOAD');
    }
    assert.strictEqual(JSON.stringify(s), before, 'a rejected publication changes nothing');
    act(g, s, 'a', 'relay:finish', { scores: [0, 57, 0] });
    assert.deepStrictEqual(g.getResult(s).winners, ['b']);
  });
}

test('Rooms: No Mercy needs 2-4 players, Crazy Colours 2-6; neither is picked at random', () => {
  const rm = new RoomManager();
  const u = (id) => ({ userId: id, username: id.toUpperCase() });
  const r = rm.createRoom(u('a'), { gameType: 'crazy_colours_no_mercy', maxPlayers: 6 });
  for (const id of ['b', 'c', 'd', 'e']) { rm.joinRoom(u(id), r.code); rm.setReady(id, true); }
  assert.ok(!rm._fits(r).includes('crazy_colours_no_mercy'), '5 players do not fit No Mercy');
  assert.ok(rm._fits(r).includes('crazy_colours'), '5 players fit Crazy Colours');
  assert.throws(() => rm.startGame('a'), e => e.code === 'TOO_MANY_PLAYERS');
  rm.selectGame('a', 'crazy_colours');
  assert.strictEqual(rm.startGame('a').status, 'playing');
  rm.close();

  // Quick Play can be asked for them by name; Any game and party mode never pick them,
  // so players on an older app (without the online versions) never land in one.
  const q = new RoomManager();
  assert.strictEqual(q.quickPlay(u('p'), { gameType: 'crazy_colours' }).gameType, 'crazy_colours');
  assert.strictEqual(q.quickPlay(u('q'), { gameType: 'crazy_colours_no_mercy' }).gameType, 'crazy_colours_no_mercy');
  q.leave('p'); q.leave('q'); // no open rooms to join: every Any game below opens a new one
  for (let i = 0; i < 200; i++) {
    const room = q.quickPlay(u(`x${i}`));
    assert.ok(!(room.gameType in IDS), 'random Quick Play never picks them');
    q.leave(`x${i}`);
  }
  q.close();
});

const emit = (s, ev, p) => new Promise(r => s.emit(ev, p, r));
const waitFor = (s, ev, pred = () => true) => new Promise(r => { const h = d => { if (pred(d)) { s.off(ev, h); r(d); } }; s.on(ev, h); });
const connect = (port, n) => new Promise((res, rej) => {
  const s = io(`http://localhost:${port}`, { auth: { token: `dev:${n}:${n}` }, transports: ['websocket'], reconnection: false });
  s.once('connect', () => res(s)); s.once('connect_error', rej);
});

for (const id of Object.keys(IDS)) {
  test(`${id} over sockets: every phone gets the table and only its own hand`, { timeout: 10000 }, async t => {
    const srv = createServer();
    await new Promise(r => srv.httpServer.listen(0, r));
    const port = srv.httpServer.address().port;
    const [h, p, q] = await Promise.all(['h', 'p', 'q'].map(n => connect(port, n)));
    t.after(() => { [h, p, q].forEach(s => s.close()); srv.io.close(); srv.httpServer.close(); });
    let seq = 0;
    const relay = (s, type, payload) => emit(s, 'game_action', { type: `relay:${type}`, payload, seq: ++seq });

    const { room: r } = await emit(h, 'create_room', { gameType: id, maxPlayers: 3 });
    for (const s of [p, q]) { await emit(s, 'join_room', { code: r.code }); await emit(s, 'player_ready'); }
    const started = waitFor(p, 'game_state');
    assert.ok((await emit(h, 'start_game')).ok);
    assert.strictEqual((await started).gameType, id);

    const seen = [h, p, q].map(s => waitFor(s, 'game_state', st => st.version === 1));
    assert.ok((await relay(h, 'state', { state: table, views: hands, ack: 0 })).ok);
    const states = await Promise.all(seen);
    states.forEach((st, seat) => {
      assert.deepStrictEqual(st.state._seat, hands[seat]);
      assert.deepStrictEqual(leaks(st, seat), [], `seat ${seat} receives no other hand`);
      assert.strictEqual(st.state.msg, 'A starts');
    });

    const hostSees = waitFor(h, 'game_state', st => st.inputs.length === 1);
    assert.ok((await relay(q, 'input', { name: 'draw', args: [] })).ok);
    assert.deepStrictEqual((await hostSees).inputs[0].from, 'q');

    const done = waitFor(p, 'game_finished');
    assert.ok((await relay(h, 'finish', { scores: [0, 0, 42] })).ok);
    assert.deepStrictEqual((await done).winners, ['q']);
  });
}
