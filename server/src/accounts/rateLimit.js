// Small fixed-window limiter keyed by string (IP, username). In memory, single process.
class RateLimiter {
  constructor({ max, windowMs }) { this.max = max; this.windowMs = windowMs; this.hits = new Map(); }
  /** Counts one hit; false when the key is over its limit for this window. */
  hit(key, now = Date.now()) {
    let h = this.hits.get(key);
    if (!h || now >= h.reset) { h = { n: 0, reset: now + this.windowMs }; this.hits.set(key, h); }
    h.n++;
    if (this.hits.size > 50000) for (const [k, v] of this.hits) if (now >= v.reset) this.hits.delete(k);
    return h.n <= this.max;
  }
  blocked(key, now = Date.now()) { const h = this.hits.get(key); return !!h && now < h.reset && h.n >= this.max; }
  retryAfter(key, now = Date.now()) { const h = this.hits.get(key); return h ? Math.max(1, Math.ceil((h.reset - now) / 1000)) : 1; }
  clear(key) { this.hits.delete(key); }
}
module.exports = { RateLimiter };
