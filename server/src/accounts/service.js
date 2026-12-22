// Accounts: sign-up / sign-in with a username and password, tokens, deletion,
// online-win counting from server-run results, and the contest leaderboard.
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const contest = require('./contest');
const { CoinLedger } = require('./coins');

const USERNAME_RE = /^[A-Za-z][A-Za-z0-9_]{2,19}$/;     // 3-20, starts with a letter
const RESERVED = /^(admin|administrator|moderator|support|rivalrooms|guest|system|root)$/i;
const MIN_PW = 8, MAX_PW_BYTES = 72;                      // bcrypt reads at most 72 bytes
const TOKEN_TTL = '30d';

class AuthError extends Error {
  constructor(code, status = 400, message) { super(message || code); this.code = code; this.status = status; }
}

function checkUsername(u) {
  if (typeof u !== 'string' || !USERNAME_RE.test(u)) throw new AuthError('INVALID_USERNAME', 400, 'Username: 3-20 letters, numbers or _, starting with a letter');
  if (RESERVED.test(u)) throw new AuthError('USERNAME_TAKEN', 409, 'That username is taken');
}
function checkPassword(p, username) {
  if (typeof p !== 'string' || p.length < MIN_PW) throw new AuthError('WEAK_PASSWORD', 400, `Password: at least ${MIN_PW} characters`);
  if (Buffer.byteLength(p, 'utf8') > MAX_PW_BYTES) throw new AuthError('WEAK_PASSWORD', 400, 'Password: at most 72 characters');
  if (!/[A-Za-z]/.test(p) || !/[0-9]/.test(p)) throw new AuthError('WEAK_PASSWORD', 400, 'Password: use letters and numbers');
  if (username && p.toLowerCase().includes(username.toLowerCase())) throw new AuthError('WEAK_PASSWORD', 400, 'Password must not contain your username');
}

class Accounts {
  constructor({ store, secret, rounds = 12, now = () => Date.now(), enabled = true }) {
    this.store = store;
    this.secret = secret || crypto.randomBytes(32).toString('hex');
    this.rounds = rounds;
    this.now = now;
    this.enabled = enabled;
    this._dummy = null;
    this._lastBot = new Map();     // account id -> time of its last counted bot win
    this.coins = new CoinLedger({ store, now });  // ad coins and withdrawal requests
  }
  // A real hash to compare against when the username doesn't exist, so timing doesn't
  // reveal which usernames are registered. Made on first use.
  async _dummyHash() { return (this._dummy ||= await bcrypt.hash(crypto.randomBytes(12).toString('hex'), this.rounds)); }
  _need() { if (!this.enabled) throw new AuthError('ACCOUNTS_DISABLED', 503, 'Accounts are not available on this server'); }
  _issue(a) {
    const token = jwt.sign({ sub: a.id, tv: a.tokenVersion, name: a.username }, this.secret, { algorithm: 'HS256', expiresIn: TOKEN_TTL });
    return { token, user: { id: a.id, username: a.username } };
  }

  async register(username, password) {
    this._need();
    checkUsername(username); checkPassword(password, username);
    const passwordHash = await bcrypt.hash(password, this.rounds);
    const a = await this.store.create({ username, passwordHash, now: this.now() });
    if (!a) throw new AuthError('USERNAME_TAKEN', 409, 'That username is taken');
    return this._issue(a);
  }

  async login(username, password) {
    this._need();
    if (typeof username !== 'string' || typeof password !== 'string' || username.length > 40 || Buffer.byteLength(password, 'utf8') > 200)
      throw new AuthError('INVALID_CREDENTIALS', 401, 'Wrong username or password');
    const a = USERNAME_RE.test(username) ? await this.store.findByUsername(username) : null;
    const ok = await bcrypt.compare(password, a ? a.passwordHash : await this._dummyHash());
    if (!a || !ok) throw new AuthError('INVALID_CREDENTIALS', 401, 'Wrong username or password');
    return this._issue(a);
  }

  /** The account for a token, or throws. Tokens die on sign-out-everywhere and deletion. */
  async verify(token) {
    this._need();
    let d;
    try { d = jwt.verify(token, this.secret, { algorithms: ['HS256'] }); }
    catch { throw new AuthError('UNAUTHORIZED', 401); }
    const a = await this.store.findById(d.sub);
    if (!a || a.tokenVersion !== d.tv) throw new AuthError('UNAUTHORIZED', 401);
    return a;
  }

  async logoutEverywhere(id) { await this.store.bumpTokenVersion(id); }

  /** Deletes the account and its wins. Needs the password again. */
  async deleteAccount(id, password) {
    this._need();
    const a = await this.store.findById(id);
    if (!a) throw new AuthError('UNAUTHORIZED', 401);
    const full = await this.store.findByUsername(a.username);
    if (typeof password !== 'string' || !(await bcrypt.compare(password, full.passwordHash)))
      throw new AuthError('INVALID_CREDENTIALS', 401, 'Wrong password');
    await this.store.delete(id);
    return true;
  }

  /**
   * Called when a server-run room game ends. Credits the single winner with one online win
   * when the game is server-authoritative and the anti-farming checks
   * pass. Returns the account id credited, or null.
   */
  async recordMatch(room, result) {
    if (!this.enabled || !room || !result) return null;
    const now = this.now();
    if (!contest.RANKED_GAMES.has(result.gameType) || !contest.RANKED_GAMES.has(room.gameType)) return null;
    if (!Array.isArray(result.winners) || result.winners.length !== 1) return null;   // no wins for ties
    const players = room.players || [];
    if (players.length < 2) return null;
    const winner = players.find(p => p.userId === result.winners[0]);
    if (!winner || !winner.accountId) return null;
    const accounts = [...new Set(players.map(p => p.accountId).filter(Boolean))];
    if (accounts.length < contest.MIN_ACCOUNTS) return null;
    const day = contest.istDay(now);
    const opponents = accounts.filter(a => a !== winner.accountId).sort().join(',');
    if (!(await this.store.takeCounter(`${day}|total|${winner.accountId}`, contest.DAILY_CAP_TOTAL))) return null;
    if (!(await this.store.takeCounter(`${day}|vs|${winner.accountId}|${opponents}`, contest.DAILY_CAP_SAME_OPPONENTS))) return null;
    await this.store.addWin(winner.accountId, now);
    await this.coins.creditWin(winner.accountId);   // 1 coin per Online Win
    return winner.accountId;
  }

  /**
   * A win against the computer, reported by the signed-in phone when the game ends (any
   * player count, 2-6). One win each, same as an online win. Sanity checks only: the game
   * ran on the phone, so the server cannot see it. Returns { counted, reason? }.
   */
  async recordBotWin(accountId, { game, players, durationMs } = {}) {
    this._need();
    const no = reason => ({ counted: false, reason });
    const now = this.now();
    if (typeof game !== 'string' || !contest.BOT_GAME_ID.test(game)) return no('INVALID_GAME');
    if (!Number.isInteger(players) || players < contest.BOT_MIN_PLAYERS || players > contest.BOT_MAX_PLAYERS) return no('INVALID_PLAYERS');
    if (typeof durationMs !== 'number' || !Number.isFinite(durationMs) || durationMs < contest.BOT_MIN_DURATION_MS) return no('TOO_SHORT');
    if (!(await this.store.findById(accountId))) throw new AuthError('UNAUTHORIZED', 401);
    const last = this._lastBot.get(accountId);
    if (last !== undefined && now - last < contest.BOT_MIN_GAP_MS) return no('TOO_FAST');
    const day = contest.istDay(now);
    if (!(await this.store.takeCounter(`${day}|botgame|${accountId}|${game}`, contest.BOT_DAILY_CAP_PER_GAME))) return no('DAILY_LIMIT_GAME');
    if (!(await this.store.takeCounter(`${day}|bot|${accountId}`, contest.BOT_DAILY_CAP_TOTAL))) return no('DAILY_LIMIT');
    this._lastBot.set(accountId, now);
    if (this._lastBot.size > 20000) for (const [k, v] of this._lastBot) if (now - v > contest.BOT_MIN_GAP_MS) this._lastBot.delete(k);
    await this.store.addWin(accountId, now, 'bot');
    await this.coins.creditWin(accountId);            // 1 coin per Online Win
    return { counted: true };
  }

  async leaderboard({ limit = 20, meId = null } = {}) {
    const n = Math.max(1, Math.min(100, Number.isInteger(limit) ? limit : 20));
    const top = this.enabled ? await this.store.top(n) : [];
    const out = {
      // No end date: the leaderboard keeps ranking by Online Wins. `frozen` stays for older apps.
      contest: { timeZone: 'Asia/Kolkata', frozen: false },
      top: top.map((a, i) => ({ rank: i + 1, username: a.username, wins: a.wins })),
      me: null,
      // Lets newer apps know bot wins are counted here (older servers don't send this).
      features: { botWins: true },
    };
    if (meId) {
      const a = await this.store.findById(meId);
      if (a) {
        out.me = { username: a.username, wins: a.wins, rank: await this.store.rankOf(meId) };
        out.mine = { online: a.wins - (a.botWins || 0), bots: a.botWins || 0 };
      }
    }
    return out;
  }
}

module.exports = { Accounts, AuthError, USERNAME_RE, checkUsername, checkPassword };
