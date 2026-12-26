/* Royce public pages: landing, auth, browse, info */
'use strict';

function pubHeader(a) {
  function l(h, t, x, extra) { return '<a ' + (a === x ? 'class="on" ' : '') + 'href="#' + h + '"' + (extra || '') + '>' + t + '</a>'; }
  var acts = S.session
    ? '<a class="btn btn-p btn-sm" href="#' + homeRoute() + '">Open app</a>'
    : '<a class="btn btn-o btn-sm" href="#login">Log In</a><a class="btn btn-p btn-sm" href="#signup">Sign Up</a>';
  return '<header class="lhead">' + logo() + '<nav class="lnav' + (S.menu ? ' open' : '') + '" id="pubnav" aria-label="Main">' + l('landing', 'Home', 'home') + l('browse', 'Explore Tasks', 'browse') + l('shop', 'Marketplace', 'shop') + l('signup', 'For Taskers', 'tasker', ' data-role="tasker"') + l('about', 'About', 'about') + l('faqs', 'FAQs', 'faqs') + '</nav><div class="acts">' + acts + themeBtn() + '<button class="menu-btn" data-menu aria-label="Menu" aria-expanded="' + (S.menu ? 'true' : 'false') + '"><svg class="ic" viewBox="0 0 24 24"><path d="M4 7h16M4 12h16M4 17h16"/></svg></button></div></header>';
}
function pubFooter() {
  return '<footer><div class="foot">' + logo() + '<nav aria-label="Footer"><a href="#about">About</a><a href="#faqs">FAQs</a><a href="#terms">Terms of Service</a><a href="#privacy">Privacy Policy</a><a href="#contact">Contact</a></nav><div class="soc"><span>X</span><span>◎</span><span>♪</span><span>▶</span></div></div><p class="copy">© 2026 Royce. All rights reserved.</p></footer>';
}
function pubPage(a, inner) { return '<div class="container">' + pubHeader(a) + '<section class="section" style="padding-block:20px 10px">' + inner + '</section>' + pubFooter() + '</div>'; }

function heroArt() { return '<img class="heroart photo" src="img/hero.jpg" alt="A customer and a Royce tasker looking at a phone, the tasker holding a package" width="1088" height="718">'; }
function dualFig() { return '<img class="fig" src="img/duo-user.jpg" alt="A customer posting a task on her phone" loading="lazy">'; }
function dualFig2() { return '<img class="fig" src="img/duo-tasker.jpg" alt="A Royce tasker looking at tasks on his phone" loading="lazy">'; }

/* ---------- landing hero (Royce Smart City) ---------- */
function heroRoyce() {
  var bag = '<svg viewBox="0 0 40 40" aria-hidden="true"><path d="M8 14h24l2 21H6z" fill="#E0A21A"/><path d="M14 14v-2a6 6 0 0 1 12 0v2" stroke="#B87A0A" stroke-width="3" fill="none" stroke-linecap="round"/><path d="M14 23q6 6 12 0" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round"/></svg>';
  var car = '<svg viewBox="0 0 40 40" aria-hidden="true"><path d="M9 18l3.2-8h15.6l3.2 8z" fill="#1F5BE0"/><rect x="4.5" y="17" width="31" height="14" rx="4" fill="#1F5BE0"/><path d="M13.6 16.4l2-4.4h8.8l2 4.4z" fill="#DDE8FF"/><circle cx="11" cy="24" r="2.3" fill="#fff"/><circle cx="29" cy="24" r="2.3" fill="#fff"/><rect x="8" y="29" width="6" height="6" rx="1.5" fill="#14307A"/><rect x="26" y="29" width="6" height="6" rx="1.5" fill="#14307A"/></svg>';
  var errand = '<svg viewBox="0 0 40 40" aria-hidden="true"><path d="M8 14h24l2 21H6z" fill="#F36A1D"/><path d="M14 14v-2a6 6 0 0 1 12 0v2" stroke="#C94E0B" stroke-width="3" fill="none" stroke-linecap="round"/><path d="M14.5 25l4 4 7.5-8" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  function feat(i, t, d) {
    var href = { 'Marketplace': '#shop', 'Ride': '#ride', 'Smart Errand': '#browse' }[t];
    return '<a class="rh-f" href="' + href + '"><span class="rh-fi">' + i + '</span><div><b>' + t + '</b><small>' + d + '</small></div></a>';
  }
  return '<section class="rh" aria-label="Royce Smart City"><div class="rh-main"><div class="rh-copy"><h1>Everything You Need,<br><span>One Platform.</span></h1><p class="rh-sub">Shop. Ride. Errands. All Connected.</p>' +
    '<div class="rh-feats">' + feat(bag, 'Marketplace', 'Shop from trusted<br>sellers') + feat(car, 'Ride', 'Book safe, affordable<br>rides in seconds') + feat(errand, 'Smart Errand', 'Get things done with<br>trusted agents') + '</div>' +
    '<div class="rh-dv"><i></i><b>Your <em>Digital</em> Community</b><i></i></div>' +
    '<div class="rh-stores"><button class="rh-st" data-soon aria-label="Get it on Google Play"><small>GET IT ON</small><b>Google Play</b></button><button class="rh-st" data-soon aria-label="Download on the App Store"><small>Download on the</small><b>App Store</b></button></div></div>' +
    '<div class="rh-art"><svg class="rh-arc" viewBox="0 0 502 468" aria-hidden="true"><path d="M86 134 Q40 162 44 202" /><path d="M52 290 Q74 336 128 338" /></svg><span class="rh-b rh-b1">' + car + '</span><span class="rh-b rh-b2">' + errand + '</span><img src="img/hero-woman.jpg" alt="A smiling woman using the Royce app on her phone" width="380" height="465" fetchpriority="high"></div></div>' +
    '<div class="rh-band"><i></i><span><small>POWERED BY</small>LIGHT ROYCE LIMITED</span><i></i></div></section>';
}
function landing() {
  var av = ['#C77B4B', '#8A5A3B', '#A3643D', '#6E4A33'];
  var faces = av.map(function (c, i) { return '<span class="av" style="background:' + c + '">' + 'ABCD'[i] + '</span>'; }).join('');
  var how = [['edit', '1. Post a Task', 'Tell us what you need<br>done and set a budget.'], ['users', '2. Get Matched', 'Connect with available<br>taskers near you.'], ['cc', '3. Complete the Task', 'The tasker gets it done<br>on time.'], ['wallet', '4. Confirm & Pay', 'Release payment and<br>leave a review.']].map(function (h) { return '<div class="st"><div class="bub">' + ic(h[0]) + '</div><h4>' + h[1] + '</h4><p>' + h[2] + '</p></div>'; }).join('');
  var cats = CATS.map(function (c) { return '<button class="cat" data-cat="' + esc(c[0]) + '" data-go="browse">' + ic(c[1]) + c[0].replace(' & ', ' &amp;<br>').replace('Home Assistance', 'Home<br>Assistance').replace('Personal Assistance', 'Personal<br>Assistance') + '</button>'; }).join('');
  var samples = [{ id: '', t: 'Buy groceries from Shoprite and deliver', loc: 'Lagos, Nigeria', price: 15000, img: 't-groc' }, { id: '', t: 'Fix my laptop (battery replacement)', loc: 'Lagos, Nigeria', price: 20000, img: 't-laptop' }, { id: '', t: 'Deep clean my apartment', loc: 'Lekki, Lagos', price: 25000, img: 't-clean' }, { id: '', t: 'Pick up this package from Ikeja', loc: 'Ikeja, Lagos', price: 10000, img: 't-box' }];
  var list = S.board.slice(0, 4);
  var pop = (list.length ? list : samples).map(function (t) {
    return '<button class="pcard" data-go="browse">' + th(t.img) + '<div style="min-width:0;padding-bottom:20px"><h4>' + esc(t.t) + '</h4><span class="pr">' + money(t.price) + '</span><span class="lc">' + ic('pin') + esc(t.loc) + '</span></div><span class="tag open">Open</span></button>';
  }).join('');
  var why = [['bolt', 'Convenience', 'Get help fast.', '#FFF1D6', '#F5A524'], ['wallet', 'Flexible Earning', 'Turn your skills into income.', '#DCF5E7', '#0C8A4F'], ['dollar', 'Transparent Pricing', 'No hidden fees.', '#DCF5E7', '#0C8A4F'], ['heart', 'Reliable Assistance', 'Count on our community.', '#E0EAFF', '#0A55E8']].map(function (w) { return '<div class="w"><div class="wi" style="background:' + w[3] + ';color:' + w[4] + '">' + ic(w[0]) + '</div><div><h4>' + w[1] + '</h4><p>' + w[2] + '</p></div></div>'; }).join('');
  return '<div class="container">' + pubHeader('home') +
    heroRoyce() +
    '<section class="section"><h2 class="sec-t">How Royce Works</h2><p class="sec-s">Getting things done has never been easier.</p><div class="how">' + how + '</div></section>' +
    '<section class="cats"><div><h2>Explore Categories</h2><p style="margin:8px 0 16px">From errands to deliveries,<br>find the right help for every need.</p><button class="btn btn-p btn-sm" data-go="browse">Browse All ' + ic('arrow') + '</button></div><div class="grid">' + cats + '</div></section>' +
    '<section class="section"><div class="duo"><div>' + dualFig() + '<div><h3>Need something done?</h3><p>Be a customer. Post a task, sit back and let trusted taskers handle it for you.</p><button class="btn btn-p btn-sm" data-go="signup">Post a Task ' + ic('arrow') + '</button></div></div><div><div><h3>Want to earn?</h3><p>Be a tasker. Browse available tasks, accept the ones you want, and get paid.</p><button class="btn btn-p btn-sm" data-go="signup" data-role="tasker">Start Earning ' + ic('arrow') + '</button></div>' + dualFig2() + '</div></div></section>' +
    '<section class="section"><div class="sh"><div><h2>Popular Tasks</h2><p class="muted" style="font-size:13px">Real tasks. Real people. Real opportunities.</p></div><button class="link" data-go="browse">View All Tasks ' + ic('arrow') + '</button></div><div class="pop">' + pop + '</div></section>' +
    '<section class="section"><div class="safe"><div class="lead"><div class="sh1">' + ic('shieldf') + '</div><div><h3>Safe Payments &amp; Trust</h3><p>Your safety is our priority. Payments are held securely until the task is completed and confirmed.</p></div></div><div class="it">' + ic('lock') + 'Secure<br>Payments</div><div class="it">' + ic('shieldf') + 'Verified<br>Taskers</div><div class="it">' + ic('hand') + 'Transparent<br>History</div></div></section>' +
    '<section class="section"><h2 style="font-size:22px;font-weight:800">Why Choose Royce?</h2><p class="muted" style="font-size:13px">A smarter, easier and more reliable way to get things done.</p><div class="why">' + why + '</div></section>' +
    '<section class="section"><div class="band"><h2>Whatever needs doing,<br>there’s someone on Royce.</h2><div class="ctas"><button class="btn btn-w" data-go="signup">Post a Task ' + ic('arrow') + '</button><button class="btn btn-b" data-go="signup" data-role="tasker">Start Earning ' + ic('arrow') + '</button></div></div></section>' +
    pubFooter() + '</div>';
}

/* ---------- auth pages ---------- */
function seg() {
  var u = S.signupRole === 'user';
  return '<div class="seg" role="tablist"><button type="button" role="tab" class="' + (u ? 'on' : '') + '" data-seg="user">' + ic('userf') + 'I’m a User</button><button type="button" role="tab" class="' + (u ? '' : 'on') + '" data-seg="tasker">' + ic('brieff') + 'I’m a Tasker</button></div>';
}
function oauthButtons() {
  return '<div class="or">or</div><div class="oauth"><button type="button" data-oauth="google"><svg width="26" height="26" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.6a4.8 4.8 0 0 1-2.1 3.1v2.6h3.4c2-1.8 3.1-4.5 3.1-7.5z"/><path fill="#34A853" d="M12 22c2.8 0 5.2-.9 6.9-2.5l-3.4-2.6c-.9.6-2.1 1-3.5 1-2.7 0-5-1.8-5.8-4.3H2.7v2.7A10 10 0 0 0 12 22z"/><path fill="#FBBC05" d="M6.2 13.6a6 6 0 0 1 0-3.9V7H2.7a10 10 0 0 0 0 9z"/><path fill="#EA4335" d="M12 6c1.5 0 2.9.5 4 1.6l3-3A10 10 0 0 0 2.7 7l3.5 2.7C7 7.8 9.3 6 12 6z"/></svg>Continue with Google</button><button type="button" data-oauth="apple"><svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M16.4 12.6c0-2.6 2.1-3.8 2.2-3.9-1.2-1.7-3-2-3.7-2-1.6-.2-3.1.9-3.9.9s-2-.9-3.3-.9C6 6.8 4.4 7.8 3.5 9.3c-1.8 3.1-.5 7.7 1.3 10.2.9 1.2 1.9 2.6 3.3 2.5 1.3-.1 1.8-.8 3.4-.8s2 .8 3.4.8 2.3-1.2 3.1-2.4c1-1.4 1.4-2.8 1.4-2.9-.1 0-2.6-1-2.6-4.1zM13.9 4.9c.7-.9 1.2-2.1 1.1-3.3-1 0-2.3.7-3 1.6-.7.8-1.2 2-1.1 3.2 1.2.1 2.300-.6 3-1.5z"/></svg>Continue with Apple</button></div>';
}
function signup() {
  if (S.notice === 'confirm') {
    return '<div class="authwrap"><div class="card-auth"><div style="display:flex;justify-content:center">' + logo() + '</div><h1>Check your email</h1><p class="sub">We sent a confirmation link to your email address. Open it, then come back and log in.</p><a class="btn btn-p btn-block" style="height:54px" href="#login">Go to Log In</a></div></div>';
  }
  return '<div class="authwrap"><form class="card-auth" id="signup-form" novalidate><div style="display:flex;justify-content:center">' + logo() + '</div><h1>Join Royce Today</h1><p class="sub">Choose how you want to use Royce and get started in just a few seconds.</p>' + seg() +
    '<label class="field">' + ic('user') + '<input id="su-name" type="text" placeholder="Full Name" autocomplete="name" aria-label="Full name"></label>' +
    '<label class="field">' + ic('mail') + '<input id="su-email" type="email" placeholder="Email Address" autocomplete="email" aria-label="Email address"></label>' +
    '<label class="field">' + ic('phone') + '<input id="su-phone" type="tel" placeholder="Phone Number" autocomplete="tel" aria-label="Phone number"></label>' +
    (S.signupRole === 'tasker' ? '<label class="field">' + ic('pin') + '<select id="su-state" aria-label="State" style="flex:1;min-width:0;border:0;background:transparent;font:inherit;color:inherit;outline:0"><option value="">Your state</option>' + NG_STATES.map(function (s) { return '<option>' + s + '</option>'; }).join('') + '</select></label><label class="field">' + ic('pin') + '<input id="su-city" type="text" placeholder="Your city or town" autocomplete="address-level2" aria-label="City" maxlength="60"></label><p class="muted" style="font-size:12.5px;margin:-4px 0 10px;text-align:left">You will see tasks in your state first. You can switch to other states or all of Nigeria any time. Royce takes a 20% fee on every completed task, and taskers must verify their identity before accepting tasks.</p>' : '') +
    '<label class="field">' + ic('lock') + '<input id="su-pass" type="password" placeholder="Password" autocomplete="new-password" aria-label="Password"><button type="button" class="eye" data-eye="su-pass" aria-label="Show password">' + ic('eyeoff') + '</button></label>' +
    '<p class="err" id="su-err" role="alert"></p><button class="btn btn-p btn-block" id="su-btn" style="height:56px;font-size:17px" type="submit">Create Account ' + ic('arrow') + '</button>' + oauthButtons() +
    '<p style="margin-top:20px;color:var(--muted);font-size:16px">Already have an account? <a href="#login" style="color:var(--brand);font-weight:700">Log In</a></p></form></div>';
}
function login() {
  return '<div class="authwrap"><form class="card-auth" id="login-form" novalidate><div style="display:flex;justify-content:center">' + logo() + '</div><h1>Welcome back</h1><p class="sub">Log in to post tasks or find tasks to earn.</p>' +
    '<label class="field">' + ic('mail') + '<input id="li-email" type="email" placeholder="Email Address" autocomplete="email" aria-label="Email address"></label>' +
    '<label class="field">' + ic('lock') + '<input id="li-pass" type="password" placeholder="Password" autocomplete="current-password" aria-label="Password"><button type="button" class="eye" data-eye="li-pass" aria-label="Show password">' + ic('eyeoff') + '</button></label>' +
    '<p style="text-align:right;margin:-2px 0 8px"><button type="button" class="link" data-forgot>Forgot password?</button></p>' +
    '<p class="err" id="li-err" role="alert">' + esc(S.banMsg) + '</p><button class="btn btn-p btn-block" id="li-btn" style="height:56px;font-size:17px" type="submit">Log In ' + ic('arrow') + '</button>' + oauthButtons() +
    '<p style="margin-top:20px;color:var(--muted);font-size:16px">New to Royce? <a href="#signup" style="color:var(--brand);font-weight:700">Sign Up</a></p></form></div>';
}

/* ---------- browse (public) + shared list helpers ---------- */
function isTasker() { return !!(S.session && S.role === 'tasker'); }
function scopeVal() {
  if (S.scope) return S.scope;
  return (isTasker() && S.me && S.me.state) ? 'mine' : 'all';
}
function scopeName() {
  var sc = scopeVal();
  if (sc === 'all') return 'all of Nigeria';
  if (sc === 'mine') return S.me.state;
  if (sc === 'city') return (S.me.city || '') + ', ' + (S.me.state || '');
  return sc;
}
function filt(list) {
  var q = S.q.trim().toLowerCase(), sc = scopeVal(), now = Date.now(), me = S.me || {};
  var r = list.filter(function (t) {
    if (S.cat !== 'All' && t.cat !== S.cat) return false;
    if (sc === 'mine' && t.state !== me.state) return false;
    if (sc === 'city' && !(t.state === me.state && (t.city || '').toLowerCase() === (me.city || '').toLowerCase())) return false;
    if (sc !== 'all' && sc !== 'mine' && sc !== 'city' && t.state !== sc) return false;
    if (S.qf.high && t.price < 10000) return false;
    if (S.qf.soon && !(new Date(t.dueAt).getTime() - now <= 864e5)) return false;
    if (S.qf.urgent && !t.urgent) return false;
    if (S.qf.fresh && now - new Date(t.created).getTime() > 864e5) return false;
    if (S.qf.mss && !t.mss.length) return false;
    return !q || (t.t + ' ' + t.loc + ' ' + t.cat + ' ' + t.city + ' ' + t.state).toLowerCase().indexOf(q) > -1;
  });
  if (S.sort === 'high') r = r.slice().sort(function (a, b) { return b.price - a.price; });
  else if (S.sort === 'low') r = r.slice().sort(function (a, b) { return a.price - b.price; });
  else if (S.sort === 'soon') r = r.slice().sort(function (a, b) { return new Date(a.dueAt) - new Date(b.dueAt); });
  else r = r.slice().sort(function (a, b) { return new Date(b.created) - new Date(a.created); });
  return r;
}
function mrow(t, pub) {
  var applied = S.myApps[t.id];
  var btn = pub ? '<button class="btn btn-p btn-sm" data-go="signup" data-role="tasker">Accept</button>' : '<button class="btn btn-p btn-sm" data-go="task-detail" data-view="' + t.id + '">' + 'View Task' + '</button>';
  return '<div class="row" style="cursor:default">' + th(t.img) + '<div class="tt"><b>' + esc(t.t) + '</b><div class="meta">' + ic('pin') + esc(place(t)) + ' • ' + ic('cal') + dueLabel(t) + ' • ' + esc(t.cat === 'Deliveries' ? 'Delivery' : t.cat) + '</div></div><span class="amt">' + money(t.price) + '</span>' + btn + '</div>';
}
function resHTML(pub) {
  var l = filt(market());
  if (l.length) return l.map(function (t) { return mrow(t, pub); }).join('');
  var sc = scopeVal();
  return '<p class="empty">' + (sc !== 'all' ? 'No tasks in ' + esc(scopeName()) + ' match right now.' : (S.board.length ? 'No tasks match your filters.' : 'No open tasks right now. Check back soon.')) + '</p>' + (sc !== 'all' ? '<p style="text-align:center;padding-bottom:12px"><button class="btn btn-o btn-sm" data-scope="all">Show all of Nigeria</button></p>' : '');
}
function resMeta() { var n = filt(market()).length; return n + (n === 1 ? ' task' : ' tasks') + ' in ' + esc(scopeName()); }
function chips() { return '<div class="chips">' + ['All'].concat(CATS.map(function (c) { return c[0]; })).map(function (c) { return '<button class="chipb ' + (S.cat === c ? 'on' : '') + '" data-chip="' + esc(c) + '">' + esc(c) + '</button>'; }).join('') + '</div>'; }
function qfChips() {
  function q(k, l) { return '<button class="chipb ' + (S.qf[k] ? 'on' : '') + '" data-qf="' + k + '">' + l + '</button>'; }
  return '<div class="chips" style="margin-top:8px" aria-label="Quick filters">' + q('high', 'High budget (\u20A610,000+)') + q('soon', 'Due in 24 hours') + q('urgent', 'Urgent') + q('fresh', 'Posted today') + q('mss', 'Has milestones') + '</div>';
}
function tools() {
  function o(v, t) { return '<option value="' + v + '"' + (S.sort === v ? ' selected' : '') + '>' + t + '</option>'; }
  var sc = scopeVal(), me = S.me || {}, st = '';
  function so(v, t) { return '<option value="' + esc(v) + '"' + (sc === v ? ' selected' : '') + '>' + esc(t) + '</option>'; }
  if (isTasker() && me.state) st += so('mine', 'My state: ' + me.state);
  if (isTasker() && me.state && me.city) st += so('city', 'My city: ' + me.city);
  st += so('all', 'Nationwide') + '<optgroup label="Other states">' + NG_STATES.map(function (x) { return so(x, x); }).join('') + '</optgroup>';
  return '<div class="tools"><label class="in">' + ic('search') + '<input id="list-q" type="search" placeholder="Search tasks, places, categories..." value="' + esc(S.q) + '" aria-label="Search tasks"></label><label class="in" style="flex:0 1 220px"><select id="list-state" aria-label="Where">' + st + '</select>' + ic('chev') + '</label><label class="in" style="flex:0 1 200px"><select id="list-sort" aria-label="Sort tasks">' + o('new', 'Newest') + o('high', 'Highest budget') + o('low', 'Lowest budget') + o('soon', 'Nearest deadline') + '</select>' + ic('chev') + '</label></div>' + (isTasker() && !me.state ? '<p class="muted" style="font-size:13px;margin:8px 2px 0">Set your default state in <button class="link" data-go="profile-settings" data-stab="profile">Profile Settings</button> to see nearby tasks first.</p>' : '');
}
function browse() {
  return pubPage('browse', '<div class="pg-h"><div><h1>Explore Tasks</h1><p class="muted">Real tasks from real people across Nigeria. Sign up as a tasker to accept.</p></div><button class="btn btn-p" data-go="signup" data-role="tasker">Start Earning ' + ic('arrow') + '</button></div>' + tools() + chips() + qfChips() + '<p class="muted" id="res-meta" style="margin:10px 2px 0;font-size:13.5px">' + resMeta() + '</p><div class="panel" style="margin-top:10px"><div class="rows" id="res">' + resHTML(true) + '</div></div>');
}

/* ---------- info pages ---------- */
var F = [
  ['How do I post a task?', 'Open Post a Task from your home screen. Add a name, budget, category, timeline, location and description, then press Post Task. Taskers near you can accept it right away.'],
  ['How does payment work?', 'Your payment is held securely by Royce until the task is completed and you confirm it. Then it is released to the tasker.'],
  ['Are there hidden fees?', 'No. Customers pay the budget they post. Taskers see exactly what they will earn, after Royce\'s 20% fee, before they accept.'],
  ['How much does Royce take?', 'Royce keeps 20% of the task budget when a task is completed. The tasker receives the other 80%.'],
  ['How does escrow work on the Marketplace?', 'Sellers choose whether to accept escrow. Listings with the Escrow enabled badge let you pay before delivery. Royce holds your money and only releases it to the seller after you confirm the item arrived. If something is wrong, open a dispute and Royce reviews it. Some sellers prefer Pay on delivery, where you pay them when the item is handed to you. Royce does not hold money for those orders.'],
  ['What can I not sell on the Marketplace?', 'Weapons, drugs, counterfeit, stolen or illegal items are not allowed. Royce removes such listings and may ban the seller.'],
  ['What happens if someone defaults?', 'Defaulting means a tasker cancelling after the 30 minute window or not delivering, or a customer abandoning a task or refusing to confirm finished work. A default can lead to loss of the funds held for that task, strikes and account suspension. Taskers can cancel for free within 30 minutes of accepting.'],
  ['What is identity verification?', 'You can add a NIN, driver\'s licence, international passport or voter\'s card with a photo and a selfie. Our team reviews it. Taskers must be verified before they can accept tasks. Your documents are stored privately.'],
  ['How are taskers verified?', 'Taskers submit a government ID and a selfie, which our team reviews, before they can accept tasks. You can also read their ratings and reviews on every profile.'],
  ['Can I cancel a task?', 'Yes. You can cancel before a tasker is selected at no cost. After that, contact support so we can sort out the right refund.'],
  ['How do I become a tasker?', 'Sign up and choose I’m a Tasker. Complete your bio, add your skills and browse New Tasks to start accepting tasks.'],
  ['What if something goes wrong?', 'Use Report Task on the task page or message Royce Support. We review every report and hold the payment while we look into it.'],
  ['How do reviews work?', 'After a task is confirmed, you can leave a rating and a short review. Ratings appear on profiles and help others choose.']
];
function faqHTML(q) {
  q = (q || '').trim().toLowerCase();
  var l = F.filter(function (f) { return !q || (f[0] + ' ' + f[1]).toLowerCase().indexOf(q) > -1; });
  return l.length ? l.map(function (f) { return '<details><summary>' + esc(f[0]) + '</summary><p>' + esc(f[1]) + '</p></details>'; }).join('') : '<p class="empty">No answers found. Send us a message below.</p>';
}
function contactForm(id) {
  var mail = (S.priv && S.priv.email) || '';
  return '<form id="' + id + '" novalidate><div class="fgrid"><div><label class="fl" for="' + id + '-sub">Topic</label><div class="in"><select id="' + id + '-sub"><option>Payments</option><option>My account</option><option>A task problem</option><option>Something else</option></select>' + ic('chev') + '</div></div><div><label class="fl" for="' + id + '-mail">Your email</label><div class="in">' + ic('mail') + '<input id="' + id + '-mail" type="email" value="' + esc(mail) + '"></div></div></div><label class="fl" for="' + id + '-msg">How can we help?</label><textarea class="ta" id="' + id + '-msg" placeholder="Tell us what happened..."></textarea><p class="err" id="' + id + '-err" role="alert" style="margin-top:8px"></p><button class="btn btn-p" style="height:48px;border-radius:12px">Send message ' + ic('send') + '</button></form>';
}
function ticketDone() { return '<div class="drop" style="margin-top:0">' + ic('cc-check') + '<div><b style="font-size:14px">Message sent</b><small>Ticket ' + esc(S.ticket) + '. We will reply by email.</small></div></div><button class="btn btn-o btn-sm" style="margin-top:12px" data-newticket>Send another</button>'; }
function faqs() { return pubPage('faqs', '<div class="prose"><h1>Frequently asked questions</h1><p>Everything you need to know about posting tasks and earning on Royce.</p><label class="in" style="margin:18px 0">' + ic('search') + '<input id="faq-q" type="search" placeholder="Search questions..." aria-label="Search questions"></label><div class="faq" id="faq-res">' + faqHTML('') + '</div><p style="margin-top:20px">Still stuck? <a class="brand" href="#contact" style="font-weight:700">Contact us</a>.</p></div>'); }
function about() {
  return pubPage('about', '<div class="prose"><h1>Smart errands. Real people.</h1><p>Royce connects people who need something done with trusted people nearby who are ready to do it. Post an errand, choose a tasker, and pay only when the work is confirmed.</p></div><div class="g3" style="margin-top:26px;max-width:900px;margin-inline:auto"><div class="cardx"><b style="font-size:26px">100K+</b><p class="muted">people using Royce</p></div><div class="cardx"><b style="font-size:26px">4.8</b><p class="muted">average tasker rating</p></div><div class="cardx"><b style="font-size:26px">100%</b><p class="muted">of payments held until you confirm</p></div></div><div class="prose"><h2>What we believe</h2><ul><li>Help should be fast and close to home.</li><li>People should be able to earn from their skills on their own terms.</li><li>Prices should be clear, with no hidden fees.</li><li>Trust is built with verified profiles, honest reviews and secure payments.</li></ul><div style="display:flex;gap:12px;margin-top:22px;flex-wrap:wrap"><a class="btn btn-p" href="#signup">Post a Task</a><a class="btn btn-o" href="#signup" data-role="tasker">Start Earning</a></div></div>');
}
function terms() {
  return pubPage('terms', '<div class="prose"><h1>Terms of Service</h1><p>Last updated November 24, 2026</p><h2>1. Using Royce</h2><p>Royce is a marketplace. Customers post tasks and the first tasker to accept a task gets it. You must be 18 or older and give accurate information when you sign up.</p><h2>2. Tasks and payments</h2><p>Customers set a budget when they post a task. Payment is held securely by Royce and released to the tasker once the customer confirms the task is complete.</p><h2>3. Taskers</h2><p>Taskers are independent people, not employees of Royce. They choose which tasks to accept and are responsible for completing them with care. Royce keeps a 20% service fee from every completed task and pays the remaining 80% to the tasker.</p><h2>4. Identity verification</h2><p>Taskers must verify their identity (NIN, driver\'s licence, international passport or voter\'s card, plus a selfie) before accepting tasks. Customers may be asked to verify too. Verification documents are stored privately and are visible only to you and authorised Royce staff.</p><h2>5. Defaults</h2><p>A tasker defaults by cancelling after the 30 minute cancellation window or by not delivering. A customer defaults by abandoning a task after a tasker has started, or by refusing to confirm finished work. A default can result in loss of the funds held for that task, strikes and suspension or removal of the account. Three strikes lead to automatic suspension.</p><h2>6. Conduct</h2><p>Do not post illegal tasks, harass others, or share false information. We may suspend accounts that break these rules.</p><h2>7. Disputes</h2><p>If something goes wrong, use Report Task or contact support. We review each case and may hold or refund the payment.</p><h2>8. Marketplace</h2><p>Sellers must verify their identity before listing. Each listing says whether the seller accepts escrow (pay before delivery, shown with an Escrow enabled badge), pay on delivery, or both. With escrow, Royce holds the buyer\'s payment until the buyer confirms delivery, then releases it to the seller minus the Royce fee shown on the order. Pay on delivery orders are paid directly to the seller and carry no Royce fee. At checkout the buyer chooses to pick the item up or arrange it with the seller, or to have a Royce tasker collect and deliver it for the delivery price shown. Royce delivery is always paid through Royce, even if the seller only offers pay on delivery, and the seller is paid automatically once the delivery is confirmed. Sellers must send the item only after an escrow order is paid. Buyers must only confirm delivery once they have the item. If there is a dispute, Royce reviews the evidence and may release the money to the seller or refund the buyer. Weapons, drugs, counterfeit, stolen and illegal goods are not allowed. Sellers or buyers who default or cheat may lose their funds and be banned.</p><h2>9. Changes</h2><p>We may update these terms. If we make an important change, we will tell you in the app.</p></div>');
}
function privacy() {
  return pubPage('privacy', '<div class="prose"><h1>Privacy Policy</h1><p>Last updated November 24, 2026</p><h2>What we collect</h2><p>Your name, email, phone number, location, identity documents you submit for verification (ID number, ID photo and selfie, kept in private storage and visible only to you and authorised Royce staff), the tasks you post or accept, messages, and payment details needed to complete a task.</p><h2>How we use it</h2><p>To match customers and taskers, process payments, keep the platform safe and send you updates you ask for.</p><h2>Who sees it</h2><p>Taskers and customers see only what they need for a task, such as your name, rating and task location. Your email, phone number and bank details stay private. We do not sell your personal information.</p><h2>Your choices</h2><p>You can edit your profile, turn off notifications or delete your account in Settings at any time.</p><h2>Contact</h2><p>Questions about privacy? Write to support@royce.app.</p></div>');
}
function contact() {
  return pubPage('contact', '<div class="prose"><h1>Contact us</h1><p>Send us a message and we will reply by email within one working day.</p><div class="g3" style="margin:20px 0"><div class="cardx">' + ic('mail') + '<b style="display:block;margin-top:8px">Email</b><span class="muted">support@royce.app</span></div><div class="cardx">' + ic('phone') + '<b style="display:block;margin-top:8px">Phone</b><span class="muted">+234 800 000 0000</span></div><div class="cardx">' + ic('pin') + '<b style="display:block;margin-top:8px">Office</b><span class="muted">Lagos, Nigeria</span></div></div><div class="panel">' + (S.ticket ? ticketDone() : contactForm('ct-form')) + '</div></div>');
}

/* ---------- Royce Ride: coming soon ---------- */
function ridePage() {
  var carBig = '<svg viewBox="0 0 120 70" aria-hidden="true"><ellipse cx="60" cy="63" rx="46" ry="4" fill="rgba(11,26,58,.15)"/><path d="M26 34l9-20h50l9 20z" fill="#1F5BE0"/><rect x="8" y="32" width="104" height="26" rx="10" fill="#1F5BE0"/><path d="M39 32l6.5-14h29l6.5 14z" fill="#DDE8FF"/><path d="M60 18v14" stroke="#1F5BE0" stroke-width="2.5"/><circle cx="30" cy="58" r="9" fill="#14307A"/><circle cx="30" cy="58" r="3.6" fill="#DDE8FF"/><circle cx="90" cy="58" r="9" fill="#14307A"/><circle cx="90" cy="58" r="3.6" fill="#DDE8FF"/><rect x="100" y="38" width="9" height="6" rx="3" fill="#FFD66B"/><rect x="11" y="38" width="7" height="6" rx="3" fill="#FF8A8A"/></svg>';
  function pt(t, d, path) { return '<div class="rd-pt"><span class="rd-pi"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + path + '</svg></span><b>' + t + '</b><small>' + d + '</small></div>'; }
  return pubPage('ride',
    '<div class="rd"><div class="rd-hero"><div class="rd-road"><span class="rd-car">' + carBig + '</span><i class="rd-line"></i></div>' +
    '<span class="rd-pill"><i></i>Coming soon</span>' +
    '<h1>Royce Ride is <span>coming.</span></h1>' +
    '<p class="rd-lead">Safe, affordable rides across your city, booked in seconds. We are putting the finishing touches on it. Stay tuned.</p>' +
    '<div class="rd-cta"><a class="btn btn-p" href="#browse">Explore Tasks ' + ic('arrow') + '</a><a class="btn btn-o" href="#shop">Visit Marketplace</a></div></div>' +
    '<div class="rd-pts">' +
      pt('Book in seconds', 'Pick your pickup and drop-off and go.', '<path d="M12 21s7-6.2 7-11.5A7 7 0 0 0 5 9.5C5 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>') +
      pt('Fair, upfront fares', 'Know the price before you ride.', '<rect x="3" y="6" width="18" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/>') +
      pt('Verified drivers', 'Every driver is checked by Royce.', '<path d="M12 3l8 3v6c0 4.5-3.2 7.8-8 9-4.8-1.2-8-4.5-8-9V6z"/><path d="M8.5 12l2.5 2.5 4.5-5"/>') +
      pt('Safe trips', 'Built with your safety in mind.', '<path d="M12 8v5l3 2"/><circle cx="12" cy="12" r="9"/>') +
    '</div>' +
    '<p class="rd-foot">In the meantime, <a href="#browse">get things done with a trusted tasker</a> or <a href="#landing">go back home</a>.</p></div>');
}
