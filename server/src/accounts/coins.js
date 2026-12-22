// Online Win coins: a signed-in player earns COINS_PER_WIN for each Online Win the server
// records for the account (an online game against people, a win against the computer, or a
// solo game that reached its goal). Ad views earn nothing any more; coins already earned
// from ads stay in the balance. Coins can be
// requested as a payout once the balance reaches MIN_WITHDRAW_COINS. No money moves
// here: a withdrawal request only holds the coins and records the UPI ID for a later,
// separate payout.
const crypto = require('crypto');
const contest = require('./contest');

const COINS_PER_AD = 1;                 // old rule (ad views), no longer used
const COINS_PER_WIN = 1;                // 1 coin per Online Win
const COINS_PER_RUPEE = 100;            // 100 coins = Rs 1
const MIN_WITHDRAW_COINS = 1000;        // Rs 10
const MAX_WITHDRAW_COINS = 1_000_000;
const AD_DAILY_CAP = 200;               // old rule (ad views), no longer used
const WIN_COIN_DAILY_CAP = 200;         // Online Wins that earn a coin per account per IST day
const MAX_BATCH = 50;                   // ad views per request
const AD_KINDS = new Set(['interstitial', 'rewarded', 'rewarded_interstitial']);
const VIEW_ID_RE = /^[A-Za-z0-9_-]{8,64}$/;
const REQUEST_ID_RE = /^[A-Za-z0-9_-]{8,64}$/;
// name@handle, e.g. shubham.g@okaxis or 9876543210@ybl
const UPI_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{1,63}@[A-Za-z][A-Za-z0-9.]{1,31}$/;
const MAX_AGE_MS = 30 * 864e5;          // offline views older than this are not credited
const MAX_SKEW_MS = 10 * 60_000;

// Required lazily: service.js requires this file.
const fail = (code, status, message) => { const { AuthError } = require('./service'); return new AuthError(code, status, message); };

const RULES = Object.freeze({ coinsPerWin: COINS_PER_WIN, coinsPerRupee: COINS_PER_RUPEE, minWithdrawCoins: MIN_WITHDRAW_COINS, winCoinDailyCap: WIN_COIN_DAILY_CAP, earnFrom: 'online_wins' });

/** "shubham@okaxis" -> "sh*****@okaxis" (the app never needs the full ID back). */
function maskUpi(upi) {
  const [name, handle] = String(upi).split('@');
  return `${name.slice(0, 2)}${'*'.repeat(Math.max(1, name.length - 2))}@${handle || ''}`;
}
const pubWithdrawal = w => ({ id: w.id, coins: w.coins, rupees: w.rupees, upi: maskUpi(w.upi), status: w.status, createdAt: w.createdAt });

class CoinLedger {
  constructor({ store, now = () => Date.now() }) { this.store = store; this.now = now; }

  async wallet(accountId) {
    const a = await this.store.findById(accountId);
    if (!a) throw fail('UNAUTHORIZED', 401);
    const withdrawals = (await this.store.listWithdrawals(accountId, 10)).map(pubWithdrawal);
    return { coins: a.coins || 0, adViews: a.adViews || 0, onlineWins: a.wins || 0, coinsFromWins: a.coinsFromWins || 0, coinsRequested: a.coinsRequested || 0, rules: RULES, withdrawals };
  }

  /**
   * Called right after the server records an Online Win for [accountId] (see Accounts.addWin).
   * Adds COINS_PER_WIN unless the account already got WIN_COIN_DAILY_CAP win coins today (IST).
   * Returns true if a coin was added.
   */
  async creditWin(accountId) {
    const day = contest.istDay(this.now());
    if (!(await this.store.takeCounter(`${day}|wincoins|${accountId}`, WIN_COIN_DAILY_CAP))) return false;
    await this.store.addWinCoins(accountId, COINS_PER_WIN);
    return true;
  }

  /**
   * Old apps still send ad views here. They are no longer credited with coins: nothing is
   * counted or stored, and every id is acknowledged so the phone stops resending it.
   * Credits a batch of ad views the phone recorded (possibly while offline). Each view has
   * a phone-made id, so a batch sent twice is credited once. Returns the ids the phone can
   * forget (credited, already counted, over the daily cap, or invalid) and the new totals.
   */
  async recordAdViews(accountId, views) {
    if (!Array.isArray(views) || views.length === 0 || views.length > MAX_BATCH) throw fail('INVALID_PAYLOAD', 400);
    if (!(await this.store.findById(accountId))) throw fail('UNAUTHORIZED', 401);
    const now = this.now();
    const day = contest.istDay(now);
    const done = [], seen = new Set();
    let credited = 0, duplicates = 0, limited = 0, rejected = 0;
    for (const v of views) {
      const id = v && typeof v === 'object' ? v.id : null;
      if (typeof id !== 'string' || !VIEW_ID_RE.test(id)) { rejected++; continue; }   // can't be acknowledged
      done.push(id);
      if (seen.has(id)) { duplicates++; continue; }
      seen.add(id);
      const at = v.at;
      if (!AD_KINDS.has(v.kind) || typeof at !== 'number' || !Number.isFinite(at) || at > now + MAX_SKEW_MS || at < now - MAX_AGE_MS) { rejected++; continue; }
      if (!(await this.store.markAdView(accountId, id, { kind: v.kind, at, now }))) { duplicates++; continue; }
      if (!(await this.store.takeCounter(`${day}|ads|${accountId}`, AD_DAILY_CAP))) { limited++; continue; }
      credited++;
    }
    const a = await this.store.findById(accountId);
    return { accepted: done, credited: 0, ignored: credited, duplicates, limited, rejected, coins: a ? a.coins || 0 : 0, adViews: a ? a.adViews || 0 : 0, onlineWins: a ? a.wins || 0 : 0 };
  }

  /**
   * Asks for a payout of [coins] to [upi]. The coins leave the balance at once (held for the
   * payout), so the same coins can't be requested twice; resending the same [requestId]
   * returns the first request instead of making another.
   */
  async requestWithdrawal(accountId, { coins, upi, requestId } = {}) {
    if (typeof requestId !== 'string' || !REQUEST_ID_RE.test(requestId)) throw fail('INVALID_PAYLOAD', 400);
    const a = await this.store.findById(accountId);
    if (!a) throw fail('UNAUTHORIZED', 401);
    const again = await this.store.findWithdrawalByRequest(accountId, requestId);
    if (again) return { withdrawal: pubWithdrawal(again), coins: a.coins || 0, repeated: true };
    if (typeof upi !== 'string' || upi.length > 96 || !UPI_RE.test(upi.trim())) throw fail('INVALID_UPI', 400, 'Enter a valid UPI ID, like name@bank');
    if (!Number.isInteger(coins) || coins < MIN_WITHDRAW_COINS || coins > MAX_WITHDRAW_COINS || coins % COINS_PER_RUPEE !== 0)
      throw fail('INVALID_AMOUNT', 400, `Withdraw at least ${MIN_WITHDRAW_COINS} coins, in steps of ${COINS_PER_RUPEE}`);
    if ((a.coins || 0) < coins) throw fail('NOT_ENOUGH_COINS', 400, `You need at least ${coins} coins`);
    if (!(await this.store.holdCoins(accountId, coins))) throw fail('NOT_ENOUGH_COINS', 400, `You need at least ${coins} coins`);
    const w = {
      id: 'wd_' + crypto.randomBytes(9).toString('base64url'), accountId, username: a.username,
      coins, rupees: coins / COINS_PER_RUPEE, upi: upi.trim(), requestId, status: 'pending', createdAt: this.now(),
    };
    const saved = await this.store.createWithdrawal(w);
    if (!saved) {                                   // the same requestId raced in: undo this hold
      await this.store.holdCoins(accountId, -coins);
      const first = await this.store.findWithdrawalByRequest(accountId, requestId);
      const me = await this.store.findById(accountId);
      return { withdrawal: first && pubWithdrawal(first), coins: me ? me.coins || 0 : 0, repeated: true };
    }
    const me = await this.store.findById(accountId);
    return { withdrawal: pubWithdrawal(w), coins: me ? me.coins || 0 : 0, repeated: false };
  }
}

module.exports = { CoinLedger, maskUpi, RULES, COINS_PER_WIN, WIN_COIN_DAILY_CAP, COINS_PER_AD, COINS_PER_RUPEE, MIN_WITHDRAW_COINS, AD_DAILY_CAP, MAX_BATCH, UPI_RE };
