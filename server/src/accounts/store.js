// Account storage. MemoryAccountStore for tests and local play; MongoAccountStore when
// MONGO_URI is set (needed in production so accounts survive restarts).
const crypto = require('crypto');

const newId = () => 'acct_' + crypto.randomBytes(9).toString('base64url');
// Rank order: most wins first; on equal wins, whoever reached that total first.
const before = (a, b) => b.wins - a.wins || (a.lastWinAt || 0) - (b.lastWinAt || 0) || a.createdAt - b.createdAt;
const pub = a => a && ({ id: a.id, username: a.username, wins: a.wins, botWins: a.botWins || 0, lastWinAt: a.lastWinAt, createdAt: a.createdAt, tokenVersion: a.tokenVersion,
  coins: a.coins || 0, adViews: a.adViews || 0, coinsFromWins: a.coinsFromWins || 0, coinsRequested: a.coinsRequested || 0 });

class MemoryAccountStore {
  constructor() { this.byId = new Map(); this.byName = new Map(); this.counters = new Map(); this.adViews = new Set(); this.withdrawals = []; }
  async create({ username, passwordHash, now = Date.now() }) {
    const key = username.toLowerCase();
    if (this.byName.has(key)) return null;
    const a = { id: newId(), username, usernameLower: key, passwordHash, tokenVersion: 0, wins: 0, botWins: 0, lastWinAt: null, createdAt: now, coins: 0, adViews: 0, coinsFromWins: 0, coinsRequested: 0 };
    this.byId.set(a.id, a); this.byName.set(key, a.id);
    return pub(a);
  }
  async findByUsername(username) {
    const id = this.byName.get(String(username).toLowerCase());
    const a = id && this.byId.get(id);
    return a ? { ...pub(a), passwordHash: a.passwordHash } : null;
  }
  async findById(id) { return pub(this.byId.get(id)); }
  async bumpTokenVersion(id) { const a = this.byId.get(id); if (a) a.tokenVersion++; }
  async delete(id) {
    const a = this.byId.get(id);
    if (!a) return false;
    this.byId.delete(id); this.byName.delete(a.usernameLower);
    for (const k of [...this.counters.keys()]) if (k.includes(id)) this.counters.delete(k);
    for (const k of [...this.adViews]) if (k.startsWith(id + ':')) this.adViews.delete(k);
    this.withdrawals = this.withdrawals.filter(w => w.accountId !== id);
    return true;
  }
  /** Adds 1 to a daily counter unless it is already at [cap]. Returns true if it was added. */
  async takeCounter(key, cap) {
    const n = this.counters.get(key) || 0;
    if (n >= cap) return false;
    this.counters.set(key, n + 1); return true;
  }
  async addWin(id, now, kind = 'online') { const a = this.byId.get(id); if (!a) return; a.wins++; if (kind === 'bot') a.botWins = (a.botWins || 0) + 1; a.lastWinAt = now; }
  /** Remembers an ad view id for the account. False if it was already counted. */
  async markAdView(id, viewId) {
    const k = `${id}:${viewId}`;
    if (this.adViews.has(k)) return false;
    this.adViews.add(k); return true;
  }
  async addAdCoins(id, views, coins) { const a = this.byId.get(id); if (a) { a.adViews += views; a.coins += coins; } }
  async addWinCoins(id, coins) { const a = this.byId.get(id); if (a) { a.coins += coins; a.coinsFromWins = (a.coinsFromWins || 0) + coins; } }
  /** Moves [coins] out of the balance (negative puts them back). False if the balance is short. */
  async holdCoins(id, coins) {
    const a = this.byId.get(id);
    if (!a || a.coins < coins) return false;
    a.coins -= coins; a.coinsRequested += coins; return true;
  }
  async createWithdrawal(w) {
    if (this.withdrawals.some(x => x.accountId === w.accountId && x.requestId === w.requestId)) return false;
    this.withdrawals.push({ ...w }); return true;
  }
  async findWithdrawalByRequest(id, requestId) { return this.withdrawals.find(w => w.accountId === id && w.requestId === requestId) || null; }
  async listWithdrawals(id, limit) { return this.withdrawals.filter(w => w.accountId === id).sort((a, b) => b.createdAt - a.createdAt).slice(0, limit); }
  async top(limit) { return [...this.byId.values()].filter(a => a.wins > 0).sort(before).slice(0, limit).map(pub); }
  async rankOf(id) {
    const me = this.byId.get(id);
    if (!me || me.wins === 0) return null;
    let ahead = 0;
    for (const a of this.byId.values()) if (a !== me && a.wins > 0 && before(a, me) < 0) ahead++;
    return ahead + 1;
  }
}

class MongoAccountStore {
  constructor(mongoose) {
    this.m = mongoose;
    this.Account = mongoose.models.Account || mongoose.model('Account', new mongoose.Schema({
      _id: String, username: String, usernameLower: { type: String, unique: true },
      passwordHash: String, tokenVersion: { type: Number, default: 0 },
      wins: { type: Number, default: 0 }, botWins: { type: Number, default: 0 }, lastWinAt: { type: Number, default: null }, createdAt: Number,
      coins: { type: Number, default: 0 }, adViews: { type: Number, default: 0 }, coinsFromWins: { type: Number, default: 0 }, coinsRequested: { type: Number, default: 0 },
    }, { versionKey: false }).index({ wins: -1, lastWinAt: 1, createdAt: 1 }));
    this.Counter = mongoose.models.WinCounter || mongoose.model('WinCounter', new mongoose.Schema({
      _id: String, count: Number, expiresAt: { type: Date, expires: 0 },
    }, { versionKey: false }));
    // One document per counted ad view ("<accountId>:<viewId>"), kept 60 days so a resent
    // offline batch is never credited twice.
    this.AdView = mongoose.models.AdView || mongoose.model('AdView', new mongoose.Schema({
      _id: String, accountId: String, kind: String, at: Number, expiresAt: { type: Date, expires: 0 },
    }, { versionKey: false }));
    this.Withdrawal = mongoose.models.Withdrawal || mongoose.model('Withdrawal', new mongoose.Schema({
      _id: String, accountId: String, username: String, coins: Number, rupees: Number, upi: String,
      requestId: String, status: String, createdAt: Number,
    }, { versionKey: false }).index({ accountId: 1, requestId: 1 }, { unique: true }).index({ status: 1, createdAt: 1 }));
  }
  static _pub(d) { return d && pub({ ...d, id: d._id }); }
  async create({ username, passwordHash, now = Date.now() }) {
    try {
      const d = await this.Account.create({ _id: newId(), username, usernameLower: username.toLowerCase(), passwordHash, createdAt: now });
      return MongoAccountStore._pub(d.toObject());
    } catch (e) { if (e && e.code === 11000) return null; throw e; }
  }
  async findByUsername(username) {
    const d = await this.Account.findOne({ usernameLower: String(username).toLowerCase() }).lean();
    return d ? { ...MongoAccountStore._pub(d), passwordHash: d.passwordHash } : null;
  }
  async findById(id) { return MongoAccountStore._pub(await this.Account.findById(id).lean()); }
  async bumpTokenVersion(id) { await this.Account.updateOne({ _id: id }, { $inc: { tokenVersion: 1 } }); }
  async delete(id) {
    const r = await this.Account.deleteOne({ _id: id });
    await this.Counter.deleteMany({ _id: { $regex: id.replace(/[^A-Za-z0-9_-]/g, '') } });
    await this.AdView.deleteMany({ accountId: id });
    await this.Withdrawal.deleteMany({ accountId: id });
    return r.deletedCount > 0;
  }
  async takeCounter(key, cap) {
    try {
      await this.Counter.findOneAndUpdate({ _id: key, count: { $lt: cap } },
        { $inc: { count: 1 }, $setOnInsert: { expiresAt: new Date(Date.now() + 3 * 864e5) } }, { upsert: true });
      return true;
    } catch (e) { if (e && e.code === 11000) return false; throw e; }   // at the cap
  }
  async addWin(id, now, kind = 'online') { await this.Account.updateOne({ _id: id }, { $inc: kind === 'bot' ? { wins: 1, botWins: 1 } : { wins: 1 }, $set: { lastWinAt: now } }); }
  async markAdView(id, viewId, { kind, at, now = Date.now() } = {}) {
    try {
      await this.AdView.create({ _id: `${id}:${viewId}`, accountId: id, kind, at, expiresAt: new Date(now + 60 * 864e5) });
      return true;
    } catch (e) { if (e && e.code === 11000) return false; throw e; }
  }
  async addAdCoins(id, views, coins) { await this.Account.updateOne({ _id: id }, { $inc: { adViews: views, coins } }); }
  async addWinCoins(id, coins) { await this.Account.updateOne({ _id: id }, { $inc: { coins, coinsFromWins: coins } }); }
  async holdCoins(id, coins) {
    const r = await this.Account.updateOne({ _id: id, coins: { $gte: coins } }, { $inc: { coins: -coins, coinsRequested: coins } });
    return r.modifiedCount > 0;
  }
  async createWithdrawal(w) {
    try { await this.Withdrawal.create({ ...w, _id: w.id }); return true; }
    catch (e) { if (e && e.code === 11000) return false; throw e; }
  }
  static _w(d) { return d && { ...d, id: d._id }; }
  async findWithdrawalByRequest(id, requestId) { return MongoAccountStore._w(await this.Withdrawal.findOne({ accountId: id, requestId }).lean()); }
  async listWithdrawals(id, limit) { return (await this.Withdrawal.find({ accountId: id }).sort({ createdAt: -1 }).limit(limit).lean()).map(MongoAccountStore._w); }
  async top(limit) {
    const ds = await this.Account.find({ wins: { $gt: 0 } }).sort({ wins: -1, lastWinAt: 1, createdAt: 1 }).limit(limit).lean();
    return ds.map(MongoAccountStore._pub);
  }
  async rankOf(id) {
    const me = await this.Account.findById(id).lean();
    if (!me || !me.wins) return null;
    const ahead = await this.Account.countDocuments({ $or: [
      { wins: { $gt: me.wins } },
      { wins: me.wins, lastWinAt: { $lt: me.lastWinAt } },
      { wins: me.wins, lastWinAt: me.lastWinAt, createdAt: { $lt: me.createdAt } },
    ] });
    return ahead + 1;
  }
}

module.exports = { MemoryAccountStore, MongoAccountStore };
