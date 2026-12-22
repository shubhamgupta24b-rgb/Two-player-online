const http = require('http');
const express = require('express');
const { Server } = require('socket.io');
const config = require('./config');
const { RoomManager } = require('./rooms/RoomManager');
const { attachSockets } = require('./sockets');
const { connectDb } = require('./database');
const { privacyHtml } = require('./pages/privacy');
const { rulesHtml, deleteAccountHtml } = require('./pages/contest');
const { Accounts } = require('./accounts/service');
const { MemoryAccountStore, MongoAccountStore } = require('./accounts/store');
const { accountRoutes } = require('./accounts/routes');
const { getMongoose } = require('./database');

// Accounts need a database and a fixed secret in production; locally they live in memory.
function defaultAccounts() {
  const mongoose = getMongoose();
  const prod = config.nodeEnv === 'production';
  const enabled = !prod || (!!config.jwtSecret && !!mongoose);
  if (prod && !enabled) console.warn('[accounts] disabled: set JWT_SECRET and MONGO_URI to turn on sign-in and the leaderboard');
  return new Accounts({ store: mongoose ? new MongoAccountStore(mongoose) : new MemoryAccountStore(),
    secret: config.jwtSecret, rounds: config.bcryptRounds, enabled });
}

function createServer({ graceMs = config.graceMs, accounts = defaultAccounts() } = {}) {
  const app = express();
  app.set('trust proxy', /^\d+$/.test(config.trustProxy) ? +config.trustProxy : config.trustProxy);
  // `app` lets phones on the same Wi-Fi recognise this server when they search for it.
  app.get('/health', (_req, res) => res.json({ ok: true, app: 'party-games' }));
  app.get(['/privacy', '/privacy-policy'], (_req, res) => res.type('html').send(privacyHtml()));
  app.get(['/rules', '/contest-rules'], (_req, res) => res.type('html').send(rulesHtml()));
  app.get('/delete-account', (_req, res) => res.type('html').send(deleteAccountHtml()));
  let live = null;
  app.use('/api', accountRoutes(accounts, { onAccountGone: id => live && live.kickAccount(id) }));
  const httpServer = http.createServer(app);
  const io = new Server(httpServer, { cors: { origin: '*' } });
  const rooms = new RoomManager({ graceMs });
  live = attachSockets(io, rooms, accounts);
  rooms.on('match_ended', (room, result) => {
    accounts.recordMatch(room, result).catch(e => console.error('[leaderboard] record failed', e.message));
  });
  const ticker = setInterval(() => rooms.tick(Date.now()), 250);
  ticker.unref();
  httpServer.on('close', () => { clearInterval(ticker); rooms.close(); });
  return { httpServer, io, rooms, accounts };
}
module.exports = { createServer };

if (require.main === module) {
  connectDb().catch(e => console.error('[db] failed', e.message)).finally(() => {
    createServer().httpServer.listen(config.port, () => {
      console.log(`server on :${config.port} (auth=${config.authMode})`);
      // The address to type into the app (Home > Server) on phones on the same Wi-Fi.
      const lan = Object.values(require('os').networkInterfaces()).flat()
        .filter(a => a && a.family === 'IPv4' && !a.internal).map(a => `${a.address}:${config.port}`);
      if (lan.length) console.log(`phones on the same Wi-Fi: enter ${lan.join(' or ')} under Home > Server`);
    });
  });
}
