// The online-wins leaderboard: who can score. It has no end date: it keeps ranking by Online Wins.

// Every online multiplayer game counts. Memory, Paint Fight, Guess Who, Raja Mantri and Guess Person are decided by this server; relay games and Nitro Knockout are played on the host's phone, which reports the final scores (the daily caps and the two-signed-in-accounts rule below limit farming).
const { RELAY_GAMES } = require('../games/relay');
const SERVER_RUN_GAMES = ['memory', 'paint_fight', 'guess_who', 'raja_mantri', 'guess_person'];
const RANKED_GAMES = new Set([...SERVER_RUN_GAMES, 'nitro_knockout', ...RELAY_GAMES.map(g => g.id)]);

// Anti-farming: a win counts only against at least one other signed-in account, and at
// most this many wins per day (IST) against the same set of opponents, and per account.
const MIN_ACCOUNTS = 2;
const DAILY_CAP_SAME_OPPONENTS = 5;
const DAILY_CAP_TOTAL = 40;

// Wins against the computer. The server cannot see these games (they run on the phone), so the
// phone reports each one at game end, signed in, and the server only applies sanity checks.
const BOT_GAME_ID = /^[a-z][a-z0-9_]{1,39}$/;
const BOT_MIN_PLAYERS = 1;              // 1 = a solo game that reached its goal (the phone only reports those)
const BOT_MAX_PLAYERS = 6;
const BOT_MIN_DURATION_MS = 10_000;     // a real game is never over in under 10 s
const BOT_MIN_GAP_MS = 10_000;          // between two bot wins of the same account
const BOT_DAILY_CAP_TOTAL = 20;         // bot wins a day (IST) per account
const BOT_DAILY_CAP_PER_GAME = 5;       // ... and per game

// The calendar day in IST, e.g. "2026-11-26".
const istDay = (now = Date.now()) => new Date(now + 330 * 60000).toISOString().slice(0, 10);

module.exports = { RANKED_GAMES, MIN_ACCOUNTS, DAILY_CAP_SAME_OPPONENTS, DAILY_CAP_TOTAL, BOT_GAME_ID, BOT_MIN_PLAYERS, BOT_MAX_PLAYERS, BOT_MIN_DURATION_MS, BOT_MIN_GAP_MS, BOT_DAILY_CAP_TOTAL, BOT_DAILY_CAP_PER_GAME, istDay };
