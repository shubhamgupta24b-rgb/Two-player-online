// Official contest rules (/rules) and the account deletion page (/delete-account,
// the link for Play Console's "delete account" URL). Keep the rules in step with
// mobile/lib/features/leaderboard/official_rules_screen.dart.
const contest = require('../accounts/contest');

const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const contact = () => process.env.PRIVACY_CONTACT
  ? `<a href="mailto:${esc(process.env.PRIVACY_CONTACT)}">${esc(process.env.PRIVACY_CONTACT)}</a>`
  : 'the developer email shown on the app\'s Google Play page';
const organiser = () => esc(process.env.CONTEST_ORGANISER || 'the developer of RivalRooms, as named on the app\'s Google Play page');

const page = (title, body) => `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>RivalRooms: ${title}</title>
<style>
  body { font: 16px/1.6 system-ui, -apple-system, Segoe UI, Roboto, sans-serif; margin: 0; background: #f4f7fb; color: #22212b; }
  main { max-width: 720px; margin: 0 auto; padding: 28px 20px 48px; }
  h1 { font-size: 28px; margin: 0 0 4px; } h2 { font-size: 19px; margin: 24px 0 6px; }
  .box { background: #fff; border-radius: 14px; padding: 4px 18px 14px; box-shadow: 0 1px 3px #0001; }
  ul { padding-left: 22px; } a { color: #2563eb; }
  label { display: block; margin: 12px 0 4px; } input { width: 100%; box-sizing: border-box; padding: 10px; font: inherit; }
  button { margin-top: 16px; padding: 10px 18px; font: inherit; background: #dc2626; color: #fff; border: 0; border-radius: 8px; }
  #msg { margin-top: 12px; font-weight: 600; }
</style></head><body><main>${body}</main></body></html>`;

function rulesHtml() {
  return page('Official Rules', `
<h1>Online Winners Contest: Official Rules</h1>
<p>The leaderboard ranks players by Online Wins.</p>
<div class="box">
<h2>No purchase necessary</h2>
<p>No purchase or payment of any kind is needed to enter or be ranked. Buying anything does not improve your chances. Void where prohibited or restricted by law.</p>
<h2>Organiser</h2>
<p>The contest is run by ${organiser()} (the "Organiser"). Contact: ${contact()}.</p>
<h2>Who can enter</h2>
<ul>
  <li>Anyone aged 13 or older with a RivalRooms account (username and password). Players under 18 need a parent or guardian's permission to enter.</li>
  <li>One account per person. Players found using more than one account, sharing accounts, arranging results or cheating are disqualified.</li>
  <li>The Organiser and their immediate family are not ranked.</li>
  <li>Guests (playing without an account) can play as usual but are not ranked.</li>
</ul>
<h2>How the ranking works</h2>
<ul>
  <li>You earn 1 point (one Online Win) for each game you win outright while signed in and online: every online multiplayer game, every game you win against the computer (bots), and every solo game you finish by reaching its goal (for example solving a puzzle or clearing a level). Games with 1, 2, 3, 4, 5 or 6 players all count the same, one win each. Ties and lost games do not count. Solo games with no goal (endless score games, where the game ends when you lose) do not count, and neither do games on one phone against other people or games over the same Wi-Fi.</li>
  <li>Every online multiplayer game counts, including games where the host's phone runs the match. Results that look edited or farmed can be removed (see below).</li>
  <li>Online games against people need at least one other signed-in player. At most ${contest.DAILY_CAP_SAME_OPPONENTS} wins a day against the same opponents, and ${contest.DAILY_CAP_TOTAL} online wins a day in total, count (days in India time).</li>
  <li>A win against the computer is reported by your phone when the game ends, so you must be signed in and online. At most ${contest.BOT_DAILY_CAP_PER_GAME} wins a day in each game and ${contest.BOT_DAILY_CAP_TOTAL} a day in total count, a game must last at least ${contest.BOT_MIN_DURATION_MS / 1000} seconds, and wins reported too quickly or in an odd way are ignored.</li>
  <li>Most points ranks highest. On equal points, whoever reached that total first ranks higher.</li>
</ul>
<h2>Fair play and changes</h2>
<p>The Organiser may disqualify entries that break these rules, remove wins gained by cheating or exploits, and change or cancel the contest if it cannot run as planned (for example because of fraud or technical failure). The Organiser's decisions are final.</p>
<h2>Google</h2>
<p><b>Google is not a sponsor of or involved in this contest.</b> Apple and other app stores are not sponsors either.</p>
<h2>Privacy</h2>
<p>Entry uses your username, your password (stored only as a secure hash) and your online win count. See the <a href="/privacy">privacy policy</a>.</p>
</div>`);
}

function deleteAccountHtml() {
  return page('Delete your account', `
<h1>Delete your RivalRooms account</h1>
<div class="box">
<p>In the app: <b>Home &gt; Account &gt; Delete account</b>. Or enter your username and password here.</p>
<p>Deleting removes your username, password hash and online wins (your leaderboard place) from our server straight away. It cannot be undone.
Games you play as a guest are not affected.</p>
<form id="f">
<label for="u">Username</label><input id="u" autocomplete="username" required maxlength="20">
<label for="p">Password</label><input id="p" type="password" autocomplete="current-password" required maxlength="72">
<button type="submit">Delete my account</button>
<div id="msg" role="status"></div>
</form>
<script>
document.getElementById('f').addEventListener('submit', async e => {
  e.preventDefault();
  const msg = document.getElementById('msg');
  if (!confirm('Delete this account and its wins for good?')) return;
  msg.textContent = 'Deleting...';
  try {
    const r = await fetch('/api/account/delete', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username: document.getElementById('u').value, password: document.getElementById('p').value }) });
    const j = await r.json();
    msg.textContent = j.ok ? 'Your account has been deleted.' : (r.status === 429 ? 'Too many tries. Try again later.' : 'Wrong username or password.');
  } catch { msg.textContent = 'Could not reach the server. Try again.'; }
});
</script>
<p>Questions: ${contact()}.</p>
</div>`);
}

module.exports = { rulesHtml, deleteAccountHtml };
