// HTTP API for accounts and the leaderboard. Bodies are JSON; passwords are never logged.
const express = require('express');
const { AuthError } = require('./service');
const { RateLimiter } = require('./rateLimit');

function accountRoutes(accounts, { onAccountGone = () => {} } = {}) {
  const r = express.Router();
  const perIp = new RateLimiter({ max: 30, windowMs: 60_000 });          // all auth calls
  const signupIp = new RateLimiter({ max: 5, windowMs: 60 * 60_000 });   // new accounts per IP per hour
  const failName = new RateLimiter({ max: 8, windowMs: 15 * 60_000 });   // failed logins per username
  const boardIp = new RateLimiter({ max: 60, windowMs: 60_000 });
  const botIp = new RateLimiter({ max: 60, windowMs: 60_000 });          // bot-win reports per IP
  const botAcct = new RateLimiter({ max: 12, windowMs: 60_000 });        // ... and per account
  const coinIp = new RateLimiter({ max: 60, windowMs: 60_000 });         // coin calls per IP
  const adAcct = new RateLimiter({ max: 20, windowMs: 60_000 });         // ad-view batches per account
  const payAcct = new RateLimiter({ max: 5, windowMs: 60 * 60_000 });    // withdrawal requests per account per hour

  r.use(express.json({ limit: '4kb' }));
  const limited = (lim, key, res) => {
    if (lim.hit(key)) return false;
    res.set('Retry-After', String(lim.retryAfter(key))).status(429).json({ ok: false, error: 'RATE_LIMITED' });
    return true;
  };
  const wrap = fn => async (req, res) => {
    try { await fn(req, res); }
    catch (e) {
      if (e instanceof AuthError) return res.status(e.status).json({ ok: false, error: e.code, message: e.message });
      console.error('[accounts]', e && e.message);          // never the request body
      res.status(500).json({ ok: false, error: 'INTERNAL' });
    }
  };
  const bearer = req => { const m = /^Bearer ([A-Za-z0-9._-]{10,2000})$/.exec(req.get('authorization') || ''); return m && m[1]; };
  const authed = async req => { const t = bearer(req); if (!t) throw new AuthError('UNAUTHORIZED', 401); return accounts.verify(t); };
  const body = req => (req.body && typeof req.body === 'object' && !Array.isArray(req.body)) ? req.body : {};

  r.post('/auth/register', wrap(async (req, res) => {
    if (limited(perIp, req.ip, res) || limited(signupIp, req.ip, res)) return;
    const { username, password } = body(req);
    res.status(201).json({ ok: true, ...(await accounts.register(username, password)) });
  }));

  r.post('/auth/login', wrap(async (req, res) => {
    if (limited(perIp, req.ip, res)) return;
    const { username, password } = body(req);
    const key = typeof username === 'string' ? username.toLowerCase().slice(0, 40) : '';
    if (failName.blocked(key)) {
      return res.set('Retry-After', String(failName.retryAfter(key))).status(429).json({ ok: false, error: 'RATE_LIMITED' });
    }
    try { res.json({ ok: true, ...(await accounts.login(username, password)) }); }
    catch (e) { if (e instanceof AuthError && e.code === 'INVALID_CREDENTIALS') failName.hit(key); throw e; }
  }));

  r.get('/account/me', wrap(async (req, res) => {
    const a = await authed(req);
    res.json({ ok: true, user: { id: a.id, username: a.username, wins: a.wins } });
  }));

  // Signs this account out on every phone (old tokens stop working).
  r.post('/auth/logout-all', wrap(async (req, res) => {
    const a = await authed(req);
    await accounts.logoutEverywhere(a.id);
    onAccountGone(a.id);
    res.json({ ok: true });
  }));

  // Deletes the account: with a token (in the app), or with username + password (web page).
  const del = wrap(async (req, res) => {
    if (limited(perIp, req.ip, res)) return;
    const { username, password } = body(req);
    let id;
    if (bearer(req)) id = (await authed(req)).id;
    else {
      const key = typeof username === 'string' ? username.toLowerCase().slice(0, 40) : '';
      if (failName.blocked(key)) return res.status(429).json({ ok: false, error: 'RATE_LIMITED' });
      try { await accounts.login(username, password); }
      catch (e) { failName.hit(key); throw e; }
      id = (await accounts.store.findByUsername(username)).id;
    }
    await accounts.deleteAccount(id, password);
    onAccountGone(id);
    res.json({ ok: true, deleted: true });
  });
  r.delete('/account', del);
  r.post('/account/delete', del);

  r.get('/leaderboard', wrap(async (req, res) => {
    if (limited(boardIp, req.ip, res)) return;
    const limit = parseInt(String(req.query.limit ?? '20'), 10);
    let meId = null;
    if (bearer(req)) { try { meId = (await authed(req)).id; } catch { /* board still shows */ } }
    res.set('Cache-Control', 'no-store').json({ ok: true, ...(await accounts.leaderboard({ limit: Number.isNaN(limit) ? 20 : limit, meId })) });
  }));

  // A win against the computer, reported by the phone at game end. Needs a signed-in account.
  // Always answers 200 { counted, reason? } so the app never treats a refusal as an error.
  r.post('/wins/bot', wrap(async (req, res) => {
    if (limited(botIp, req.ip, res)) return;
    const a = await authed(req);
    if (limited(botAcct, a.id, res)) return;
    const { game, players, durationMs } = body(req);
    const out = await accounts.recordBotWin(a.id, { game, players, durationMs });
    const me = await accounts.store.findById(a.id);
    res.json({ ok: true, ...out, wins: me ? me.wins : 0 });
  }));

  // Ad coins (signed-in accounts only; each call touches only the caller's own totals).
  r.get('/coins', wrap(async (req, res) => {
    if (limited(coinIp, req.ip, res)) return;
    const a = await authed(req);
    accounts._need();
    res.set('Cache-Control', 'no-store').json({ ok: true, ...(await accounts.coins.wallet(a.id)) });
  }));

  // A batch of ad views the phone saw this account watch: { views: [{ id, kind, at }] }.
  r.post('/coins/ads', wrap(async (req, res) => {
    if (limited(coinIp, req.ip, res)) return;
    const a = await authed(req);
    if (limited(adAcct, a.id, res)) return;
    res.json({ ok: true, ...(await accounts.coins.recordAdViews(a.id, body(req).views)) });
  }));

  // A payout request: { coins, upi, requestId }. Holds the coins; no money is sent here.
  r.post('/coins/withdraw', wrap(async (req, res) => {
    if (limited(coinIp, req.ip, res)) return;
    const a = await authed(req);
    if (limited(payAcct, a.id, res)) return;
    const { coins, upi, requestId } = body(req);
    res.status(201).json({ ok: true, ...(await accounts.coins.requestWithdrawal(a.id, { coins, upi, requestId })) });
  }));

  // Malformed JSON and oversized bodies.
  r.use((err, _req, res, _next) => res.status(err.status === 413 ? 413 : 400).json({ ok: false, error: 'INVALID_PAYLOAD' }));
  return r;
}

module.exports = { accountRoutes };
