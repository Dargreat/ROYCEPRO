/* Royce app logic: render, guards, boot, auth and events */
'use strict';

var renderToken = 0;

function isAppRoute(r) { return USER_R.indexOf(r) > -1 || TASKER_R.indexOf(r) > -1 || ['messages', 'notifications', 'profile-settings', 'help', 'cart', 'checkout', 'my-orders', 'sell'].indexOf(r) > -1; }

function guard(r) {
  if (isAppRoute(r) && !S.session) return 'login';
  if (S.session && (r === 'login' || r === 'signup')) return homeRoute();
  if (S.session && USER_R.indexOf(r) > -1 && S.role === 'tasker') return 'tasker';
  if (S.session && TASKER_R.indexOf(r) > -1 && S.role !== 'tasker') return 'dashboard';
  return r;
}

var booted = false;
async function render(keep) {
  if (!booted) return;
  var r = route(), g = guard(r);
  if (g !== r) { if (location.hash.slice(1) !== g) { location.hash = g; return; } r = g; }
  var tok = ++renderToken;
  var needs = ['dashboard', 'my-tasks', 'applications', 'tasker', 'progress', 'new-tasks', 'task-detail', 'completed', 'reviews', 'browse', 'landing'].indexOf(r) > -1 || (S.session && ['messages', 'notifications'].indexOf(r) > -1);
  if (!keep && needs && isAppRoute(r)) {
    $root.innerHTML = '<div class="app"><main class="main"><p class="empty" style="margin-top:80px">Loading...</p></main></div>';
  }
  if (!keep) {
    try { await ensureData(r); } catch (e) { if (tok === renderToken) toast(msg(e)); }
    if (tok !== renderToken) return;
  }
  var fn = PAGES[r] || PAGES.landing, html;
  try { html = fn(); } catch (e) { console.error(e); html = '<p class="empty" style="margin-top:80px">Something went wrong showing this page.</p>'; }
  $root.innerHTML = html;
  if (!keep) window.scrollTo(0, 0);
  if (r === 'messages') { var tb = document.getElementById('thread-b'); if (tb) tb.scrollTop = tb.scrollHeight; var c = currentConvo(); if (c && c.unread && (S.mOpen || window.innerWidth > 900)) markRead(c); }
  if (S.openNext) { S.openNext = false; }
}

async function markRead(c) {
  c.unread = 0;
  try { await sb.rpc('mark_read', { p_conversation_id: c.id }); } catch (e) {}
  updateChrome();
}

window.addEventListener('hashchange', function () { S.menu = false; S.notice = ''; S.ticket = ''; S.delAsk = false; if (S.keepQ) { S.keepQ = false; } else { S.q = ''; } render(); });

/* ---------- boot ---------- */
async function boot() {
  var sess = null;
  try {
    var u = new URL(location.href);
    var res = await sb.auth.getSession();
    sess = res.data && res.data.session;
    if (u.searchParams.get('code') || u.searchParams.get('error_description')) { history.replaceState(null, '', location.pathname + location.hash); }
  } catch (e) { console.error(e); }
  if (sess) { S.session = sess; try { if ((await afterSignIn()) === false) { location.hash = '#login'; } } catch (e) { console.error(e); toast(msg(e)); } }
  sb.auth.onAuthStateChange(function (ev, s) {
    setTimeout(async function () {
      if (ev === 'SIGNED_IN' && s && !S.session) {
        S.session = s;
        var okIn = true;
        try { okIn = await afterSignIn(); } catch (e) { console.error(e); }
        if (okIn === false) { go('login'); return; }
        var r = route();
        if (r === 'login' || r === 'signup' || r === 'landing') go(homeRoute()); else render();
      } else if (ev === 'SIGNED_OUT') {
        clearSession(); go(S.banMsg ? 'login' : 'landing');
      } else if (ev === 'TOKEN_REFRESHED' && s) { S.session = s; }
      else if (ev === 'PASSWORD_RECOVERY') { S.session = s; try { await afterSignIn(); } catch (e) {} S.setTab = 'security'; toast('Choose a new password below.'); go('profile-settings'); }
    }, 0);
  });
  booted = true; render();
}

/* ---------- helpers ---------- */
function val(id) { var e = document.getElementById(id); return e ? e.value.trim() : ''; }
function setErr(id, m) { var e = document.getElementById(id); if (e) e.textContent = m || ''; }
function busy(id, on, label) { var b = document.getElementById(id); if (!b) return; if (on) { b.dataset.l = b.innerHTML; b.disabled = true; b.textContent = label || 'Please wait...'; } else { b.disabled = false; if (b.dataset.l) b.innerHTML = b.dataset.l; } }
var EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
async function safe(fn) { try { return await fn(); } catch (e) { console.error(e); toast(msg(e)); } }

/* ---------- clicks ---------- */
document.addEventListener('click', function (ev) {
  var t = ev.target.closest('[data-sh],[data-theme-toggle],[data-seg],[data-eye],[data-chip],[data-conv],[data-notif],[data-readall],[data-stab],[data-mf],[data-menu],[data-filter],[data-soon],[data-accept],[data-release],[data-release-yes],[data-release-no],[data-qf],[data-scope],[data-activate],[data-msgto],[data-confirm],[data-stars],[data-complete],[data-addupd],[data-refresh],[data-report],[data-del],[data-fill-loc],[data-newticket],[data-oauth],[data-forgot],[data-logout],[data-nf],[data-rev],[data-rmskill],[data-addskill],[data-mback],[data-scroll],[data-go],[data-cat]');
  if (!t) return;
  var d = t.dataset;

  if (t.hasAttribute('data-sh')) { SHOP.click(t); return; }

  if (t.hasAttribute('data-theme-toggle')) {
    var next = isDark() ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', next);
    try { localStorage.setItem('royce-theme', next); } catch (e) {}
    render(true); return;
  }
  if (d.seg) { S.signupRole = d.seg === 'tasker' ? 'tasker' : 'user'; render(true); return; }
  if (d.eye) { var i = document.getElementById(d.eye); if (i) { i.type = i.type === 'password' ? 'text' : 'password'; } return; }
  if (t.hasAttribute('data-menu')) { S.menu = !S.menu; var nv = document.getElementById('pubnav'); if (nv) nv.classList.toggle('open', S.menu); t.setAttribute('aria-expanded', String(S.menu)); return; }
  if (t.hasAttribute('data-logout')) { safe(async function () { await sb.auth.signOut(); }); return; }
  if (d.oauth) { safe(async function () { var r = await sb.auth.signInWithOAuth({ provider: d.oauth, options: { redirectTo: location.origin + location.pathname + '#login' } }); if (r.error) throw r.error; }); return; }
  if (t.hasAttribute('data-forgot')) {
    var em = val('li-email');
    if (!EMAIL_RE.test(em)) { setErr('li-err', 'Type your email above first, then tap Forgot password.'); return; }
    safe(async function () { var r = await sb.auth.resetPasswordForEmail(em, { redirectTo: location.origin + location.pathname }); if (r.error) throw r.error; setErr('li-err', ''); toast('Check your email for a reset link.'); });
    return;
  }
  if (d.chip !== undefined) { S.cat = d.chip; rerenderList(); return; }
  if (d.cat !== undefined) { S.cat = d.cat; S.carry = true; if (d.go) { go(d.go); } return; }
  if (d.mf) { S.myFilter = d.mf; if (d.go && route() !== d.go) { go(d.go); } else render(true); return; }
  if (d.mback !== undefined) { S.mOpen = false; render(true); return; }
  if (d.conv) { S.convoId = d.conv; S.mOpen = true; var c = S.convos.filter(function (x) { return x.id === d.conv; })[0]; render(true); if (c && c.unread) markRead(c); return; }
  if (d.nf) { S.nf = d.nf; render(true); return; }
  if (d.rev) { S.revF = d.rev; render(true); return; }
  if (t.hasAttribute('data-readall')) { safe(async function () { await qq(sb.from('notifications').update({ read: true }).eq('user_id', uid()).eq('read', false)); S.notifs.forEach(function (n) { n.read = true; }); render(true); }); return; }
  if (d.notif !== undefined) {
    var n = S.notifs[+d.notif]; if (!n) return;
    if (!n.read) { n.read = true; sb.from('notifications').update({ read: true }).eq('id', n.id).then(function () {}); }
    var parts = String(n.link || '').split(':'), l = parts[0]; if (parts[1] && l === 'applications') S.pickId = parts[1]; if (parts[1] && l === 'messages') S.convoId = parts[1]; if (parts[1] && (l === 'my-orders' || l === 'sell')) { SO.oid = parts[1]; SO.ask = ''; SO.err = ''; if (l === 'sell') SL.tab = 'orders'; } if (l && ROUTES.indexOf(l) > -1) go(l); else render(true);
    return;
  }
  if (d.stab) { S.setTab = d.stab; if (d.go && route() !== d.go) go(d.go); else render(true); return; }
  if (d.filter) { S.filter = d.filter; render(true); return; }
  if (d.viewp !== undefined) { S.viewing = +d.viewp; render(true); return; }
  if (d.prop) { S.open[d.prop] = !S.open[d.prop]; render(true); return; }
  if (d.activate) { S.activeId = d.activate; safe(async function () { await loadTaskerHome(); render(true); }); return; }
  if (t.hasAttribute('data-soon')) { toast('The Royce app is coming soon. You can use everything on the website for now.'); return; }
  if (d.qf) { S.qf[d.qf] = !S.qf[d.qf]; rerenderList(); return; }
  if (d.scope) { S.scope = d.scope; render(true); return; }
  if (d.release) { S.relAsk = d.release; render(true); return; }
  if (t.hasAttribute('data-release-no')) { S.relAsk = ''; render(true); return; }
  if (d.releaseYes) {
    t.disabled = true; t.textContent = 'Releasing...';
    safe(async function () {
      try {
        await qq(sb.rpc('release_task', { p_task_id: d.releaseYes }));
        S.relAsk = ''; S.activeId = null; await loadTaskerHome(); await loadBoard(); toast('Task released. It is back on the list.'); go('tasker');
      } catch (e) { S.relAsk = ''; render(true); setErr('rel-err', msg(e)); toast(msg(e)); }
    });
    return;
  }
  if (d.accept) {
    var btn = t; btn.disabled = true; setErr('ap-err', '');
    (async function () {
      try {
        var cid = await qq(sb.rpc('accept_task', { p_task_id: d.accept }));
        toast('Task accepted! It is yours now.');
        await loadTaskerHome(); await loadConvos(); S.convoId = (typeof cid === 'string' ? cid : S.convoId); S.activeId = d.accept; await loadTaskerHome(); go('progress');
      } catch (e) { btn.disabled = false; setErr('ap-err', msg(e)); try { await loadTaskDetail(d.accept); } catch (x) {} if (/taken/i.test(msg(e))) render(true); setErr('ap-err', msg(e)); }
    })();
    return;
  }
  if (d.msgto) {
    safe(async function () { var id = await qq(sb.rpc('start_conversation', { p_task_id: d.msgtask, p_other: d.msgto })); await loadConvos(); S.convoId = (typeof id === 'string' ? id : (id && id.id)) || S.convoId; S.mOpen = true; go('messages'); });
    return;
  }
  if (d.confirm) {
    safe(async function () { await qq(sb.rpc('confirm_completion', { p_task_id: d.confirm })); toast('Task confirmed. Thank you!'); await loadApplicationsPage(d.confirm); render(true); });
    return;
  }
  if (d.stars) { S.reviewStars = +d.stars; var tx = val('rv-text'); render(true); var e2 = document.getElementById('rv-text'); if (e2) e2.value = tx; return; }
  if (t.hasAttribute('data-complete')) {
    safe(async function () { var a = S.active; if (!a) return; await qq(sb.rpc('mark_completed', { p_task_id: a.id })); toast('Marked as completed. Waiting for the customer.'); await loadTaskerHome(); render(true); });
    return;
  }
  if (t.hasAttribute('data-addupd')) { var f = document.getElementById('upd-msg'); if (f) { f.focus(); f.scrollIntoView({ block: 'center' }); } return; }
  if (t.hasAttribute('data-refresh')) { safe(async function () { await loadTaskerHome(); render(true); toast('Up to date'); }); return; }
  if (d.report) {
    safe(async function () { await qq(sb.from('reports').insert({ reporter_id: uid(), task_id: d.report, reason: 'Reported from task page' })); toast('Thanks. Our team will review this task.'); });
    return;
  }
  if (d.del) {
    if (d.del === 'ask') { S.delAsk = true; render(true); }
    else if (d.del === 'no') { S.delAsk = false; render(true); }
    else safe(async function () { await qq(sb.rpc('delete_my_account')); S.delAsk = false; await sb.auth.signOut(); toast('Your account has been deleted.'); });
    return;
  }
  if (t.hasAttribute('data-fill-loc')) {
    var inp = document.getElementById('pt-loc');
    if (inp) { inp.value = (S.me && S.me.location) || 'Lagos, Nigeria'; inp.focus(); }
    return;
  }
  if (t.hasAttribute('data-newticket')) { S.ticket = ''; render(true); return; }
  if (d.rmskill !== undefined) { var sk = (S.me.skills || []).slice(); sk.splice(+d.rmskill, 1); S.me.skills = sk; var y = keepStForm(); render(true); restoreStForm(y); return; }
  if (t.hasAttribute('data-addskill')) { var s = val('st-skill'); if (!s) return; var y2 = keepStForm(); var sk2 = (S.me.skills || []).slice(); if (sk2.indexOf(s) < 0 && sk2.length < 12) sk2.push(s); S.me.skills = sk2; render(true); restoreStForm(y2); return; }
  if (d.scroll) {
    var go2 = d.go && route() !== d.go;
    if (go2) { go(d.go); setTimeout(function () { var e = document.getElementById(d.scroll); if (e) e.scrollIntoView({ behavior: 'smooth' }); }, 400); }
    else { var e3 = document.getElementById(d.scroll); if (e3) e3.scrollIntoView({ behavior: 'smooth' }); }
    return;
  }
  if (d.go) {
    if (d.role) S.signupRole = d.role === 'tasker' ? 'tasker' : 'user';
    if (d.view) { S.viewId = d.view; }
    if (d.pick) { S.pickId = d.pick; S.filter = 'all'; S.open = {}; }
    S.menu = false; go(d.go);
  }
});

/* "For Taskers" links in the public header are plain anchors */
document.addEventListener('click', function (ev) {
  var a = ev.target.closest('a[data-role]'); if (a) S.signupRole = a.dataset.role === 'tasker' ? 'tasker' : 'user';
});

function keepStForm() { return { n: val('st-name'), p: val('st-phone'), l: val('st-loc'), s: val('st-state'), c: val('st-city'), b: val('st-bio') }; }
function restoreStForm(y) { function s(id, v) { var e = document.getElementById(id); if (e && v != null) e.value = v; } s('st-name', y.n); s('st-phone', y.p); s('st-loc', y.l); s('st-state', y.s); s('st-city', y.c); s('st-bio', y.b); }

function rerenderList() {
  var el = document.getElementById('res');
  if (!el) { render(true); return; }
  var pub = !S.session;
  el.innerHTML = resHTML(pub);
  document.querySelectorAll('.chipb').forEach(function (b) { if (b.dataset.qf) b.classList.toggle('on', !!S.qf[b.dataset.qf]); else b.classList.toggle('on', b.dataset.chip === S.cat); });
  var rm = document.getElementById('res-meta'); if (rm) rm.innerHTML = resMeta();
}

/* ---------- submits ---------- */
document.addEventListener('submit', function (ev) {
  var f = ev.target; ev.preventDefault();
  var id = f.id;
  if (/^(sh|co)-/.test(id)) return SHOP.submit(id, f);
  if (id === 'signup-form') return doSignup();
  if (id === 'login-form') return doLogin();
  if (id === 'post-task') return doPostTask();
  if (id === 'msg-form') return doSendMsg();
  if (id === 'upd-form') return doUpdate();
  if (id === 'ms-form') return doMilestone(f);
  if (id === 'review-form') return doReview();
  if (id === 'st-form') return doSaveProfile();
  if (id === 'acc-form') return doSaveAccount();
  if (id === 'kyc-form') return doKyc();
  if (id === 'pw-form') return doPassword();
  if (id === 'hp-form' || id === 'ct-form') return doTicket(id);
});

async function doSignup() {
  var name = val('su-name'), email = val('su-email'), phone = val('su-phone'), pass = document.getElementById('su-pass').value, st = val('su-state'), city = val('su-city');
  if (name.length < 2) return setErr('su-err', 'Enter your full name.');
  if (!EMAIL_RE.test(email)) return setErr('su-err', 'Enter a valid email address.');
  if (phone.replace(/\D/g, '').length < 7) return setErr('su-err', 'Enter a valid phone number.');
  if (S.signupRole === 'tasker' && !st) return setErr('su-err', 'Choose your state.');
  if (S.signupRole === 'tasker' && city.length < 2) return setErr('su-err', 'Enter your city or town.');
  if (pass.length < 8) return setErr('su-err', 'Password must be at least 8 characters.');
  setErr('su-err', ''); busy('su-btn', true, 'Creating account...');
  try {
    var r = await sb.auth.signUp({ email: email, password: pass, options: { data: { full_name: name, role: S.signupRole, phone: phone, state: st || null, city: city || null }, emailRedirectTo: location.origin + location.pathname } });
    if (r.error) throw r.error;
    if (r.data && r.data.user && r.data.user.identities && r.data.user.identities.length === 0) { busy('su-btn', false); return setErr('su-err', 'An account with this email already exists. Try logging in.'); }
    if (!r.data.session) { S.notice = 'confirm'; S.noticeEmail = email; render(true); }
    /* with a session, onAuthStateChange takes the person to their home page */
  } catch (e) { busy('su-btn', false); setErr('su-err', msg(e)); }
}
async function doLogin() {
  var email = val('li-email'), pass = document.getElementById('li-pass').value;
  if (!EMAIL_RE.test(email)) return setErr('li-err', 'Enter a valid email address.');
  if (!pass) return setErr('li-err', 'Enter your password.');
  S.banMsg = ''; setErr('li-err', ''); busy('li-btn', true, 'Logging in...');
  try { var r = await sb.auth.signInWithPassword({ email: email, password: pass }); if (r.error) throw r.error; }
  catch (e) { busy('li-btn', false); setErr('li-err', /confirm/i.test(msg(e)) ? 'Please confirm your email first. Check your inbox.' : msg(e)); }
}
async function doPostTask() {
  var name = val('pt-name'), budget = +val('pt-budget'), cat = val('pt-cat'), dueRaw = val('pt-due'), loc = val('pt-loc'), desc = val('pt-desc'), st = val('pt-state'), city = val('pt-city');
  if (name.length < 4) return setErr('pt-err', 'Give your task a short name.');
  if (!(budget >= 100)) return setErr('pt-err', 'Enter a budget of at least \u20A6100.');
  if (!cat) return setErr('pt-err', 'Choose a category.');
  if (!dueRaw) return setErr('pt-err', 'Choose the deadline date and time.');
  var dueD = new Date(dueRaw);
  if (isNaN(dueD.getTime()) || dueD.getTime() < Date.now() + 5 * 60000) return setErr('pt-err', 'The deadline must be in the future.');
  if (!st) return setErr('pt-err', 'Choose the state.');
  if (city.length < 2) return setErr('pt-err', 'Enter the city or town.');
  if (!loc) return setErr('pt-err', 'Enter the address or landmark.');
  if (desc.length < 10) return setErr('pt-err', 'Describe what you need in a sentence or two.');
  var reqs = (document.getElementById('pt-req').value || '').split('\n').map(function (x) { return x.trim(); }).filter(Boolean);
  if (reqs.length > 10) return setErr('pt-err', 'Please keep to 10 requirements or fewer.');
  if (reqs.some(function (x) { return x.length > 120; })) return setErr('pt-err', 'Each requirement must be under 120 characters.');
  var mc = +val('pt-mcount') || 0, ms = [];
  for (var i = 0; i < mc; i++) { var n = val('pt-ms-' + i); if (!n) return setErr('pt-err', 'Type a name for milestone ' + (i + 1) + '.'); ms.push(n.slice(0, 60)); }
  var file = (document.getElementById('pt-file').files || [])[0];
  if (file && file.size > 5 * 1024 * 1024) return setErr('pt-err', 'Choose a file under 5MB.');
  setErr('pt-err', ''); busy('pt-btn', true, 'Posting...');
  try {
    var url = null; if (file) url = await uploadFile('task-media', file);
    var hrs = (dueD.getTime() - Date.now()) / 36e5;
    await qq(sb.from('tasks').insert({ customer_id: uid(), title: name, description: desc, category: cat, budget: budget, location: loc, state: st, city: city, due_at: dueD.toISOString(), image_url: url, priority: hrs <= 24 ? 'High' : hrs <= 72 ? 'Medium' : 'Low', requirements: reqs, milestones: ms, tags: [cat] }));
    toast('Task posted! Taskers can now accept it.');
    await loadMyTasks(); S.myFilter = 'all'; go('my-tasks');
  } catch (e) { busy('pt-btn', false); setErr('pt-err', /row-level security/i.test(msg(e)) && S.me && S.me.kyc_status !== 'approved' ? 'Verify your identity in Settings, Verification, before posting tasks.' : msg(e)); }
}
async function doMilestone(form) {
  var a = S.active; if (!a) return;
  var n = +form.dataset.ms, file = (document.getElementById('ms-file').files || [])[0], note = val('ms-note');
  if (!file) return setErr('ms-err', 'Add a photo as evidence first.');
  setErr('ms-err', ''); busy('ms-btn', true, 'Uploading...');
  try {
    var url = await uploadFile('evidence', file);
    await qq(sb.rpc('post_milestone', { p_task_id: a.id, p_index: n, p_note: note || null, p_image: url }));
    toast('Milestone submitted'); await loadTaskerHome(); render(true);
  } catch (e) { busy('ms-btn', false); setErr('ms-err', msg(e)); }
}
async function doSendMsg() {
  var inp = document.getElementById('msg-in'), body = inp.value.trim(); if (!body) return;
  var c = currentConvo(); if (!c) return;
  inp.value = '';
  try {
    var row = await qq(sb.from('messages').insert({ conversation_id: c.id, sender_id: uid(), body: body }).select().single());
    if (!c.msgs.some(function (m) { return m.id === row.id; })) c.msgs.push({ id: row.id, me: true, t: body, ago: 'just now', at: row.created_at });
    c.last = row.created_at; renderKeepInput(); var tb = document.getElementById('thread-b'); if (tb) tb.scrollTop = tb.scrollHeight; var n = document.getElementById('msg-in'); if (n) n.focus();
  } catch (e) { inp.value = body; toast(msg(e)); }
}
async function doUpdate() {
  var a = S.active; if (!a) return;
  var note = val('upd-msg'), file = (document.getElementById('upd-file').files || [])[0];
  if (!note && !file) return toast('Add a message or a photo first.');
  busy('upd-btn', true, 'Sending...');
  try {
    var url = null; if (file) url = await uploadFile('evidence', file);
    var kind = S.updates.some(function (u) { return u.kind === 'started'; }) ? 'midway' : 'started';
    await qq(sb.rpc('post_progress', { p_task_id: a.id, p_kind: kind, p_note: note || null, p_image: url }));
    toast('Update sent'); await loadTaskerHome(); render(true);
  } catch (e) { busy('upd-btn', false); toast(msg(e)); }
}
async function doReview() {
  var t = S.tasks.filter(function (x) { return x.id === S.pickId; })[0]; if (!t) return;
  if (!t.tasker_id) return;
  busy('rv-btn', true, 'Saving...');
  try {
    await qq(sb.from('reviews').insert({ task_id: t.id, reviewer_id: uid(), reviewee_id: t.tasker_id, rating: S.reviewStars, comment: val('rv-text') || null }));
    toast('Thanks for your review'); await loadApplicationsPage(t.id); render(true);
  } catch (e) { busy('rv-btn', false); toast(msg(e)); }
}
async function doSaveProfile() {
  var name = val('st-name'); if (name.length < 2) return setErr('st-err', 'Enter your full name.');
  setErr('st-err', ''); busy('st-btn', true, 'Saving...');
  try {
    var upd = { full_name: name, location: val('st-loc') || null, state: val('st-state') || null, city: val('st-city') || null };
    if (S.role === 'tasker' && !upd.state) throw new Error('Choose your default state.');
    if (S.role === 'tasker') { upd.bio = val('st-bio') || null; upd.skills = S.me.skills || []; }
    var photo = (document.getElementById('st-photo').files || [])[0];
    if (photo) upd.avatar_url = await uploadFile('avatars', photo);
    await qq(sb.from('profiles').update(upd).eq('id', uid()));
    await qq(sb.from('profile_private').update({ phone: val('st-phone') || null }).eq('id', uid()));
    await loadMe(); toast('Profile saved'); render(true);
  } catch (e) { busy('st-btn', false); setErr('st-err', msg(e)); }
}
async function doKyc() {
  var type = val('kyc-type'), num = val('kyc-num').replace(/\s+/g, ''), name = val('kyc-name'), dob = val('kyc-dob');
  var idf = (document.getElementById('kyc-id').files || [])[0], sf = (document.getElementById('kyc-selfie').files || [])[0];
  if (!num) return setErr('kyc-err', 'Enter your ID number.');
  if (type === 'nin' && !/^\d{11}$/.test(num)) return setErr('kyc-err', 'A NIN has exactly 11 digits.');
  if (name.length < 3) return setErr('kyc-err', 'Enter your full name as it appears on the ID.');
  if (!dob) return setErr('kyc-err', 'Enter your date of birth.');
  if (!idf) return setErr('kyc-err', 'Upload a photo of your ID.');
  if (!sf) return setErr('kyc-err', 'Upload a selfie holding your ID.');
  if (!document.getElementById('kyc-ok').checked) return setErr('kyc-err', 'Tick the box to confirm the documents are yours.');
  setErr('kyc-err', ''); busy('kyc-btn', true, 'Uploading...');
  try {
    var p1 = await uploadPrivate(idf), p2 = await uploadPrivate(sf);
    await qq(sb.rpc('submit_kyc', { p_type: type, p_number: num, p_name: name, p_dob: dob, p_id_path: p1, p_selfie_path: p2 }));
    await loadMe(); await loadNotifs().catch(function () {}); toast('Submitted. We will review it shortly.'); render(true);
  } catch (e) { busy('kyc-btn', false); setErr('kyc-err', msg(e)); }
}
async function doSaveAccount() {
  try {
    var bank = document.getElementById('st-bank');
    if (bank) await qq(sb.from('profile_private').update({ payout_account: bank.value.trim() || null }).eq('id', uid()));
    toast('Saved'); await loadMe();
  } catch (e) { toast(msg(e)); }
}
async function doPassword() {
  var o = document.getElementById('pw-old').value, n = document.getElementById('pw-new').value, n2 = document.getElementById('pw-new2').value;
  if (!o) return setErr('pw-err', 'Enter your current password.');
  if (n.length < 8) return setErr('pw-err', 'New password must be at least 8 characters.');
  if (n !== n2) return setErr('pw-err', 'The new passwords do not match.');
  setErr('pw-err', '');
  try {
    var em = S.priv && S.priv.email;
    var re = await sb.auth.signInWithPassword({ email: em, password: o });
    if (re.error) return setErr('pw-err', 'Your current password is not correct.');
    var u = await sb.auth.updateUser({ password: n }); if (u.error) throw u.error;
    toast('Password updated'); render(true);
  } catch (e) { setErr('pw-err', msg(e)); }
}
async function doTicket(id) {
  var mail = val(id + '-mail'), m = val(id + '-msg'), topic = val(id + '-sub');
  if (!EMAIL_RE.test(mail)) return setErr(id + '-err', 'Enter a valid email address.');
  if (m.length < 10) return setErr(id + '-err', 'Tell us a little more so we can help.');
  setErr(id + '-err', '');
  try {
    var r = await qq(sb.rpc('submit_ticket', { p_email: mail, p_topic: topic, p_message: m }));
    S.ticket = typeof r === 'string' ? r.slice(0, 8).toUpperCase() : 'RT-' + Date.now().toString().slice(-5); render(true);
  } catch (e) { setErr(id + '-err', msg(e)); }
}

/* ---------- inputs ---------- */
document.addEventListener('input', function (ev) {
  var t = ev.target, id = t.id;
  if (id === 'sh-q') return SHOP.input(t);
  if (id === 'list-q') { S.q = t.value; rerenderList(); }
  else if (id === 'my-q') { S.q = t.value; var el = document.getElementById('my-res'); if (el) el.innerHTML = myRows(); }
  else if (id === 'faq-q') { var f = document.getElementById('faq-res'); if (f) f.innerHTML = faqHTML(t.value); }
  else if (id === 'ap-prop') { var c = document.getElementById('ap-count'); if (c) c.textContent = t.value.length; }
});
document.addEventListener('change', function (ev) {
  var t = ev.target;
  if (/^(sh|co)-/.test(t.id) && SHOP.change(t)) return;
  if (t.id === 'st-photo') {
    var pf = t.files && t.files[0]; if (!pf) return;
    if (!/^image\/(jpeg|png|webp)$/.test(pf.type)) { t.value = ''; toast('Use a JPG, PNG or WebP photo.'); return; }
    if (pf.size > 5 * 1024 * 1024) { t.value = ''; toast('Choose a photo under 5MB.'); return; }
    var keep = keepStForm(); toast('Uploading photo...');
    safe(async function () {
      try {
        var url = await uploadFile('avatars', pf);
        await qq(sb.from('profiles').update({ avatar_url: url }).eq('id', uid()));
        await loadMe(); render(true); restoreStForm(keep); toast('Photo updated');
      } catch (e) { toast(msg(e)); t.value = ''; }
    });
    return;
  }
  if (t.id === 'kyc-id' || t.id === 'kyc-selfie') { var kl = document.getElementById(t.id + '-l'), kf = t.files[0]; if (kf && kf.size > 5 * 1024 * 1024) { t.value = ''; setErr('kyc-err', 'Each photo must be under 5MB.'); if (kl) kl.textContent = 'Click to upload'; } else if (kl) kl.textContent = kf ? kf.name : 'Click to upload'; return; }
  if (t.id === 'list-sort') { S.sort = t.value; rerenderList(); }
  else if (t.id === 'list-state') { S.scope = t.value; rerenderList(); }
  else if (t.id === 'pt-file') {
    var f = t.files[0], l = document.getElementById('pt-file-l');
    if (f && f.size > 5 * 1024 * 1024) { t.value = ''; if (l) l.textContent = 'Click to upload or drag and drop'; setErr('pt-err', 'That file is over 5MB.'); }
    else if (l) l.textContent = f ? f.name : 'Click to upload or drag and drop';
  }
  else if (t.id === 'pt-mcount') {
    var keep = []; for (var k = 0; k < 8; k++) keep.push(val('pt-ms-' + k));
    var cnt = +t.value || 0, h = '';
    for (var m = 0; m < cnt; m++) h += '<div class="in" style="margin-top:8px"><b style="font-size:13px;color:var(--muted);flex:none">' + (m + 1) + '</b><input id="pt-ms-' + m + '" maxlength="60" placeholder="Milestone ' + (m + 1) + ' name, e.g. ' + ['Items bought', 'Picked up', 'On the way', 'Delivered', 'Receipt shared', 'Done'][m] + '" aria-label="Milestone ' + (m + 1) + ' name" value="' + esc(keep[m] || '') + '"></div>';
    var box = document.getElementById('pt-ms'); if (box) box.innerHTML = h;
  }
  else if (t.id === 'ms-file') { var l3 = document.getElementById('ms-file-l'); if (l3) l3.textContent = t.files[0] ? t.files[0].name : 'Add a photo as evidence'; }
  else if (t.id === 'upd-file') { var l2 = document.getElementById('upd-file-l'); if (l2) l2.textContent = t.files[0] ? 'Attached: ' + t.files[0].name : ''; }
  else if (t.dataset && t.dataset.nt) {
    var k = t.dataset.nt;
    safe(async function () {
      if (k === 'avail') { await qq(sb.from('profiles').update({ available: t.checked }).eq('id', uid())); S.me.available = t.checked; }
      else { var p = Object.assign({ push: true, email: true, sms: false, promo: false }, S.priv.notif_prefs || {}); p[k] = t.checked; await qq(sb.from('profile_private').update({ notif_prefs: p }).eq('id', uid())); S.priv.notif_prefs = p; }
      toast('Saved');
    });
  }
});
document.addEventListener('keydown', function (ev) {
  if (ev.target.id === 'g-search' && ev.key === 'Enter') {
    S.q = ev.target.value; S.keepQ = location.hash.slice(1) !== (S.role === 'tasker' ? 'new-tasks' : 'my-tasks');
    go(S.role === 'tasker' ? 'new-tasks' : 'my-tasks');
  }
});

boot();

/* grace-period countdown */
setInterval(function () {
  var el = document.getElementById('grace-left'); if (!el) return;
  var ms = +el.dataset.until - Date.now();
  if (ms <= 0) { render(true); return; }
  el.textContent = fmtLeft(ms);
}, 1000);
