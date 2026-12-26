/* Royce core: client, state, helpers, data loading, auth, realtime */
'use strict';
var CFG = window.ROYCE_CONFIG || {};
var sb = window.supabase.createClient(CFG.url, CFG.key, {
  auth: { flowType: 'pkce', persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
});
var $root = document.getElementById('root');

var ROUTES = ['landing','signup','login','browse','about','faqs','terms','privacy','contact',
  'dashboard','my-tasks','applications','tasker','new-tasks','task-detail','progress','completed','reviews',
  'messages','notifications','profile-settings','help','shop','product','ride','cart','checkout','my-orders','sell'];
var PUBLIC_R = ['landing','signup','login','browse','about','faqs','terms','privacy','contact','shop','product','ride'];
var USER_R = ['dashboard','my-tasks','applications'];
var TASKER_R = ['tasker','new-tasks','task-detail','progress','completed','reviews'];
var CATS = [['Shopping & Pickups','bag'],['Home Assistance','home'],['Deliveries','truck'],['Cleaning','broom'],['Personal Assistance','user'],['Repairs & Maintenance','wrench']];
var CAT_IMG = {'Shopping & Pickups':'t-groc','Home Assistance':'t-tools','Deliveries':'t-box','Cleaning':'t-clean','Personal Assistance':'t-doc','Repairs & Maintenance':'t-laptop'};
var NG_STATES = ['Abia','Adamawa','Akwa Ibom','Anambra','Bauchi','Bayelsa','Benue','Borno','Cross River','Delta','Ebonyi','Edo','Ekiti','Enugu','FCT Abuja','Gombe','Imo','Jigawa','Kaduna','Kano','Katsina','Kebbi','Kogi','Kwara','Lagos','Nasarawa','Niger','Ogun','Ondo','Osun','Oyo','Plateau','Rivers','Sokoto','Taraba','Yobe','Zamfara'];
var GRACE_MIN = 30;
var FEE_PCT = 20;
function youEarn(p) { return Math.round(Number(p || 0) * (100 - FEE_PCT) / 100); }
function feeOf(p) { return Number(p || 0) - youEarn(p); }
var STATUS = {open:'Open',in_progress:'In Progress',awaiting_confirmation:'Awaiting Confirmation',completed:'Completed',cancelled:'Cancelled'};
var MILESTONES = ['picked_up','on_the_way','arriving'];

var S = {
  session: null, me: null, priv: {}, role: 'user', name: '',
  actives: [], activeId: '', tasks: [], board: [], apps: [], notifs: [], convos: [], myApps: {}, active: null, updates: [], activeCustomer: null,
  completed: [], reviews: [], cur: null, poster: null, myReview: null, earned: 0,
  viewId: '', pickId: '', viewing: 0, filter: 'all', open: {},
  q: '', cat: 'All', sort: 'new', myFilter: 'all', setTab: 'profile', mOpen: false, convoId: '', nf: 'all', revF: 'all',
  ticket: '', delAsk: false, menu: false, signupRole: 'user', loading: false, notice: '', activeNav: 'home',
  carry: false, openNext: false, board_loaded: false, reviewStars: 5, scope: '', qf: {}, relAsk: '', banMsg: '', content: {}
};

/* ---------- helpers ---------- */
function ic(n, c) { return '<svg class="ic ' + (c || '') + '" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; }
var PH = { 't-groc': 'groceries', 't-laptop': 'laptop', 't-clean': 'clean', 't-box': 'box' };
function th(id, c) {
  if (/^https?:/.test(id || '')) return '<img class="thumb ' + (c || '') + '" src="' + esc(id) + '" alt="" loading="lazy">';
  if (PH[id]) return '<img class="thumb ' + (c || '') + '" src="img/' + PH[id] + '.jpg" alt="" loading="lazy">';
  var n = { 't-doc': 'doc', 't-tools': 'wrench', 't-food': 'bag', 't-office': 'cam' }[id] || 'doc';
  return '<span class="thumb thumb-ic ' + (c || '') + '" aria-hidden="true">' + ic(n) + '</span>';
}
function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
function money(n) { return '₦' + Number(n || 0).toLocaleString('en-US'); }
function tagFor(s) { return '<span class="tag ' + (s === 'Open' ? 'open' : s === 'In Progress' ? 'prog' : 'done') + '">' + esc(s) + '</span>'; }
function logo() { return '<a class="logo" href="#landing" aria-label="Royce home"><svg viewBox="0 0 40 40" aria-hidden="true"><path d="M5 5h17a11 11 0 0 1 4.4 21.1L34 35H23l-6-8h-4v8H5z" fill="var(--brand)"/><path d="M13 13h8a3 3 0 0 1 0 6h-8z" fill="var(--bg)"/></svg>Royce</a>'; }
var toastT;
function toast(m) { var t = document.getElementById('toast'); if (!t) return; t.textContent = m; t.classList.add('show'); clearTimeout(toastT); toastT = setTimeout(function () { t.classList.remove('show'); }, 3200); }
function route() { var r = location.hash.slice(1); return ROUTES.indexOf(r) > -1 ? r : 'landing'; }
function go(r) { if (location.hash.slice(1) === r) { render(); } else { location.hash = r; } }
function isDark() { return document.documentElement.getAttribute('data-theme') === 'dark'; }
function themeBtn() { return '<button class="theme-btn" data-theme-toggle aria-label="Switch to ' + (isDark() ? 'light' : 'dark') + ' mode" title="' + (isDark() ? 'Light' : 'Dark') + ' mode">' + ic(isDark() ? 'sun' : 'moon') + '</button>'; }
(function () { var t = 'light'; try { t = localStorage.getItem('royce-theme') || 'light'; } catch (e) {} document.documentElement.setAttribute('data-theme', t === 'dark' ? 'dark' : 'light'); })();

function ago(ts) {
  var s = Math.max(0, (Date.now() - new Date(ts).getTime()) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return Math.floor(s / 60) + ' min ago';
  if (s < 86400) return Math.floor(s / 3600) + 'h ago';
  if (s < 172800) return 'Yesterday';
  if (s < 604800) return Math.floor(s / 86400) + ' days ago';
  if (s < 2592000) return Math.floor(s / 604800) + ' weeks ago';
  return new Date(ts).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
}
function when(ts) { var d = new Date(ts); return d.toLocaleDateString('en-GB', { month: 'short', day: 'numeric', year: 'numeric' }) + ' • ' + d.toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true }).toUpperCase(); }
function since(ts) { return new Date(ts).toLocaleDateString('en-GB', { month: 'short', year: 'numeric' }); }
function dueDays(ts) { return Math.max(0, Math.ceil((new Date(ts).getTime() - Date.now()) / 864e5)); }
var PAL = [['#DCE7FF', '#0A55E8'], ['#E7DEFF', '#5B3FD6'], ['#DCF5E7', '#0C8A4F'], ['#FFE7DA', '#C2410C'], ['#FFF1D6', '#B45309']];
function person(p) {
  p = p || {}; var key = p.id || p.full_name || 'x', h = 0;
  for (var i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) >>> 0;
  var c = PAL[h % PAL.length], nm = p.full_name || 'Royce member';
  return { n: nm, l: nm.charAt(0).toUpperCase(), bg: c[0], fg: c[1], img: p.avatar_url || '' };
}
function avatar(c, size) {
  if (c.img) return '<img src="' + esc(c.img) + '" alt="" style="width:' + size + 'px;height:' + size + 'px;border-radius:50%;object-fit:cover;flex:none">';
  return '<span class="bigav" style="width:' + size + 'px;height:' + size + 'px;font-size:' + Math.round(size * .45) + 'px;background:' + c.bg + ';color:' + c.fg + ';flex:none">' + esc(c.l) + '</span>';
}
function stars(n) { var h = ''; for (var i = 1; i <= 5; i++) h += '<svg class="ic" style="opacity:' + (i <= Math.round(n) ? 1 : .25) + '"><use href="#i-star"/></svg>'; return '<span class="stars" aria-label="' + n + ' stars">' + h + '</span>'; }

function isVideo(u) { return /\.(mp4|mov|webm)(\?|$)/i.test(u || ''); }
function fmtDue(ts) { var d = new Date(ts); return d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }).replace(',', '') + ', ' + d.toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true }).toUpperCase(); }
function shapeTask(r) {
  return {
    id: r.id, t: r.title, loc: r.location, due: dueDays(r.due_at), price: r.budget, status: STATUS[r.status] || r.status, raw: r.status,
    img: (r.image_url && !isVideo(r.image_url)) ? r.image_url : (CAT_IMG[r.category] || 't-doc'), media: r.image_url || '', mss: r.milestones || [], cat: r.category, apps: r.applicant_count || 0, desc: r.description,
    reqs: r.requirements || [],
    tags: (r.tags && r.tags.length) ? r.tags : [r.category], pri: r.priority, urgent: r.priority === 'High',
    customer_id: r.customer_id, tasker_id: r.tasker_id, created: r.created_at, dueAt: r.due_at, state: r.state || '', city: r.city || '', acceptedAt: r.accepted_at || null
  };
}
function taskById(id) {
  var all = S.tasks.concat(S.board, S.completed, S.actives, S.cur ? [S.cur] : []);
  for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i];
  return null;
}
function market() { return S.board; }
function place(t) { var x = [t.city, t.state].filter(Boolean).join(', '); return t.loc + (x ? ' (' + x + ')' : ''); }
function unreadN() { return S.notifs.filter(function (n) { return !n.read; }).length; }
function unreadM() { return S.convos.reduce(function (a, c) { return a + c.unread; }, 0); }

/* ---------- data access ---------- */
async function qq(p) { var r = await p; if (r.error) throw r.error; return r.data; }
function msg(e) { return (e && (e.message || e.error_description)) || 'Something went wrong. Please try again.'; }
function uid() { return S.session && S.session.user.id; }

async function profilesByIds(ids) {
  ids = ids.filter(function (x, i) { return x && ids.indexOf(x) === i; });
  var map = {};
  if (!ids.length) return map;
  var rows = await qq(sb.from('profiles').select('*').in('id', ids));
  rows.forEach(function (p) { map[p.id] = p; });
  return map;
}
async function loadMe() {
  var id = uid();
  var md = (S.session && S.session.user && S.session.user.user_metadata) || {};
  /* role from the sign-up data first, so a slow or failed profile load can never turn a tasker into a customer */
  if (md.role === 'tasker' || md.role === 'user') { S.role = md.role; }
  S.name = md.full_name || S.name || 'there';
  S.me = await qq(sb.from('profiles').select('*').eq('id', id).single());
  S.role = S.me.role; S.name = S.me.full_name || S.name || 'there';
  try { S.priv = (await qq(sb.from('profile_private').select('*').eq('id', id).maybeSingle())) || {}; } catch (e) { S.priv = {}; console.error(e); }
  try { await loadKyc(); } catch (e) { S.kyc = null; console.error(e); }
}
async function loadKyc() {
  var rows = await qq(sb.from('kyc_submissions').select('id,id_type,id_number,full_name,status,reject_reason,created_at').eq('user_id', uid()).order('created_at', { ascending: false }).limit(1));
  S.kyc = (rows && rows[0]) || null;
}
/* private upload for identity documents: returns the storage path, never a public link */
async function uploadPrivate(file) {
  if (file.size > 5 * 1024 * 1024) throw new Error('Each photo must be under 5MB.');
  if (!/^image\/(jpeg|png|webp)$/.test(file.type)) throw new Error('Use a JPG, PNG or WebP photo.');
  var ext = file.type === 'image/png' ? 'png' : file.type === 'image/webp' ? 'webp' : 'jpg';
  var id = (window.crypto && crypto.randomUUID) ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2);
  var path = uid() + '/' + id + '.' + ext;
  var up = await sb.storage.from('kyc').upload(path, file, { contentType: file.type, upsert: false });
  if (up.error) throw up.error;
  return path;
}
async function loadNotifs() {
  var rows = await qq(sb.from('notifications').select('*').eq('user_id', uid()).order('created_at', { ascending: false }).limit(50));
  var icons = { application: 'users', message: 'msg', review: 'starl', selected: 'cc', rejected: 'bell', progress: 'bolt', completed: 'cc', paid: 'wallet' };
  S.notifs = rows.map(function (n) { return { id: n.id, i: icons[n.type] || 'bell', t: n.title, d: n.body, ago: ago(n.created_at), read: n.read, link: n.link }; });
}
async function loadConvos() {
  var me = uid();
  var cs = (await qq(sb.from('conversations').select('*'))).filter(function (c) { return c.customer_id === me || c.tasker_id === me; });
  if (!cs.length) { S.convos = []; return; }
  var ids = cs.map(function (c) { return c.id; });
  var msgs = await qq(sb.from('messages').select('*').in('conversation_id', ids).order('created_at', { ascending: true }));
  var others = cs.map(function (c) { return c.customer_id === me ? c.tasker_id : c.customer_id; });
  var pm = await profilesByIds(others);
  var tasks = await qq(sb.from('tasks').select('id,title').in('id', cs.map(function (c) { return c.task_id; }).filter(Boolean)));
  var tm = {}; tasks.forEach(function (t) { tm[t.id] = t.title; });
  var lm = {}, lids = cs.map(function (c) { return c.listing_id; }).filter(Boolean);
  if (lids.length) (await qq(sb.from('listings').select('id,title').in('id', lids))).forEach(function (l) { lm[l.id] = l.title; });
  S.convos = cs.map(function (c) {
    var oid = c.customer_id === me ? c.tasker_id : c.customer_id, p = person(pm[oid] || { id: oid });
    var ms = msgs.filter(function (m) { return m.conversation_id === c.id; });
    return { id: c.id, otherId: oid, taskId: c.task_id, n: p.n, l: p.l, bg: p.bg, fg: p.fg, img: p.img, task: tm[c.task_id] || lm[c.listing_id] || 'Task',
      unread: ms.filter(function (m) { return m.sender_id !== me && !m.read_at; }).length,
      msgs: ms.map(function (m) { return { id: m.id, me: m.sender_id === me, t: m.body, ago: ago(m.created_at), at: m.created_at }; }),
      last: ms.length ? ms[ms.length - 1].created_at : c.created_at };
  }).sort(function (a, b) { return new Date(b.last) - new Date(a.last); });
}
async function loadChrome() { await Promise.all([loadNotifs(), loadConvos(), loadContent().catch(function () {})]); }
/* admin-editable bits of the site (dashboard hero pictures and their links) */
async function loadContent() {
  var rows = await qq(sb.from('site_content').select('key,value'));
  var m = {}; (rows || []).forEach(function (r) { m[r.key] = r.value; });
  S.content = m;
}

async function loadBoard() {
  var rows = await qq(sb.from('tasks').select('*').eq('status', 'open').order('created_at', { ascending: false }).limit(300));
  var me = uid();
  S.board = rows.filter(function (r) { return r.customer_id !== me; }).map(shapeTask);
  S.board_loaded = true;
}
async function loadMyTasks() {
  var rows = await qq(sb.from('tasks').select('*').eq('customer_id', uid()).order('created_at', { ascending: false }));
  S.tasks = rows.map(shapeTask);
}
async function loadMyApps() {
  var rows = await qq(sb.from('applications').select('task_id,status').eq('tasker_id', uid()));
  S.myApps = {}; rows.forEach(function (a) { S.myApps[a.task_id] = a.status; });
}
async function loadUpdates(taskId) {
  var rows = await qq(sb.from('progress_updates').select('*').eq('task_id', taskId).eq('archived', false).order('created_at', { ascending: true }));
  return rows.map(function (u) { return { id: u.id, kind: u.kind, text: u.note, img: u.image_url, ms: u.milestone, ago: ago(u.created_at), at: u.created_at }; });
}
async function loadTaskerHome() {
  var me = uid();
  await Promise.all([loadBoard(), loadMyApps()]);
  var mine = await qq(sb.from('tasks').select('*').eq('tasker_id', me).order('created_at', { ascending: false }));
  var shaped = mine.map(shapeTask);
  S.completed = shaped.filter(function (t) { return t.raw === 'completed'; });
  S.earned = S.completed.reduce(function (a, t) { return a + youEarn(t.price); }, 0);
  S.actives = shaped.filter(function (t) { return t.raw === 'in_progress' || t.raw === 'awaiting_confirmation'; });
  S.active = S.actives.filter(function (t) { return t.id === S.activeId; })[0] || S.actives[0] || null;
  S.activeId = S.active ? S.active.id : '';
  S.updates = []; S.activeCustomer = null;
  if (S.active) {
    S.updates = await loadUpdates(S.active.id);
    var pm = await profilesByIds([S.active.customer_id]);
    S.activeCustomer = pm[S.active.customer_id] || { id: S.active.customer_id };
  }
}
async function loadReviewsFor(userId) {
  var rows = await qq(sb.from('reviews').select('*').eq('reviewee_id', userId).order('created_at', { ascending: false }).limit(100));
  var pm = await profilesByIds(rows.map(function (r) { return r.reviewer_id; }));
  var tk = rows.length ? await qq(sb.from('tasks').select('id,title').in('id', rows.map(function (r) { return r.task_id; }))) : [];
  var tm = {}; tk.forEach(function (t) { tm[t.id] = t.title; });
  S.reviews = rows.map(function (r) { return { id: r.id, n: (pm[r.reviewer_id] || {}).full_name || 'Royce member', stars: r.rating, text: r.comment, ago: ago(r.created_at), task: tm[r.task_id] || '' }; });
}
async function loadTaskDetail(id) {
  var rows = await qq(sb.from('tasks').select('*').eq('id', id));
  S.cur = rows.length ? shapeTask(rows[0]) : null; S.poster = null;
  if (S.cur) { var pm = await profilesByIds([S.cur.customer_id]); S.poster = pm[S.cur.customer_id] || null; }
  await loadMyApps();
}
async function loadApplicationsPage(id) {
  await loadMyTasks();
  var t = S.tasks.filter(function (x) { return x.id === id; })[0] || S.tasks[0] || null;
  S.pickId = t ? t.id : ''; S.apps = []; S.updates = []; S.myReview = null;
  if (!t) return;
  if (t.tasker_id) {
    var pm = await profilesByIds([t.tasker_id]), p = pm[t.tasker_id] || { id: t.tasker_id }, pr = person(p);
    var rv = await qq(sb.from('reviews').select('*').eq('reviewee_id', t.tasker_id).order('created_at', { ascending: false }).limit(1));
    var rpm = await profilesByIds(rv.map(function (r) { return r.reviewer_id; }));
    var last = rv[0];
    S.apps = [{ id: t.tasker_id, taskerId: t.tasker_id, n: pr.n, l: pr.l, bg: pr.bg, fg: pr.fg, img: pr.img, loc: p.location || 'Nigeria', r: Number(p.rating_avg) || 0, rv: p.review_count || 0,
      done: p.completed_count || 0, since: p.created_at ? since(p.created_at) : '', verified: !!p.verified,
      bio: p.bio || 'This tasker has not added a bio yet.', skills: p.skills || [],
      rev: last ? [(rpm[last.reviewer_id] || {}).full_name || 'Royce member', last.comment || 'Rated ' + last.rating + ' stars', ago(last.created_at), last.rating] : null }];
    S.updates = await loadUpdates(t.id);
    var mine = await qq(sb.from('reviews').select('*').eq('task_id', t.id).eq('reviewer_id', uid()));
    S.myReview = mine[0] || null;
  }
}
async function ensureData(r) {
  var tasks = [];
  if (S.session) tasks.push(loadChrome());
  if (r === 'dashboard' || r === 'my-tasks') tasks.push(loadMyTasks());
  else if (r === 'applications') tasks.push(loadApplicationsPage(S.pickId));
  else if (r === 'tasker' || r === 'progress') tasks.push(loadTaskerHome().then(function () { return loadReviewsFor(uid()); }));
  else if (r === 'new-tasks') tasks.push(Promise.all([loadBoard(), loadMyApps()]));
  else if (r === 'task-detail') tasks.push(loadTaskDetail(S.viewId));
  else if (r === 'completed') tasks.push(loadTaskerHome());
  else if (r === 'reviews') tasks.push(loadReviewsFor(uid()));
  else if (r === 'browse' || r === 'landing') tasks.push(loadBoardPublic());
  if (window.SHOP && ['shop','product','cart','checkout','my-orders','sell'].indexOf(r) > -1) tasks.push(SHOP.load(r));
  await Promise.all(tasks);
}
async function loadBoardPublic() {
  try {
    var rows = await qq(sb.from('tasks').select('*').eq('status', 'open').order('created_at', { ascending: false }).limit(100));
    S.board = rows.map(shapeTask);
  } catch (e) { S.board = []; }
}

/* ---------- uploads ---------- */
async function uploadFile(bucket, file) {
  if (file.size > 5 * 1024 * 1024) throw new Error('Choose a file under 5MB.');
  var ext = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
  var id = (window.crypto && crypto.randomUUID) ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2);
  var path = uid() + '/' + id + '.' + ext;
  var up = await sb.storage.from(bucket).upload(path, file, { contentType: file.type, upsert: false });
  if (up.error) throw up.error;
  return sb.storage.from(bucket).getPublicUrl(path).data.publicUrl;
}

/* ---------- realtime ---------- */
var chan = null;
function startRealtime() {
  stopRealtime();
  var me = uid(); if (!me) return;
  chan = sb.channel('royce-' + me)
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'messages' }, onNewMessage)
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'notifications', filter: 'user_id=eq.' + me }, onNewNotif)
    .subscribe();
}
function stopRealtime() { if (chan) { try { sb.removeChannel(chan); } catch (e) {} chan = null; } }
async function onNewMessage(p) {
  var m = p.new, me = uid(); if (!m) return;
  var c = S.convos.filter(function (x) { return x.id === m.conversation_id; })[0];
  if (!c) { await loadConvos(); softRefresh(); return; }
  if (c.msgs.some(function (x) { return x.id === m.id; })) return;
  c.msgs.push({ id: m.id, me: m.sender_id === me, t: m.body, ago: 'just now', at: m.created_at }); c.last = m.created_at;
  var viewing = route() === 'messages' && S.convoId === c.id && (S.mOpen || window.innerWidth > 900);
  if (m.sender_id !== me) { if (viewing) { sb.rpc('mark_read', { p_conversation_id: c.id }); } else { c.unread++; } }
  S.convos.sort(function (a, b) { return new Date(b.last) - new Date(a.last); });
  softRefresh();
}
async function onNewNotif() { try { await loadNotifs(); } catch (e) {} softRefresh(); }
function softRefresh() {
  if (route() === 'messages' || route() === 'notifications') { renderKeepInput(); } else { updateChrome(); }
}
function renderKeepInput() {
  var el = document.getElementById('msg-in'), val = el ? el.value : '', had = el && document.activeElement === el;
  render(true);
  var n = document.getElementById('msg-in'); if (n && val) { n.value = val; if (had) n.focus(); }
}
function updateChrome() {
  var nav = document.querySelector('.side .nav');
  if (nav && S.session) nav.innerHTML = navHTML(navItems(S.activeNav));
  var b = document.querySelector('.bell'); if (b) b.classList.toggle('has', unreadN() > 0);
}

/* ---------- auth ---------- */
function homeRoute() { return S.role === 'tasker' ? 'tasker' : 'dashboard'; }
async function afterSignIn() {
  try { await loadMe(); } catch (e) { console.error(e); toast('Could not load your profile: ' + msg(e)); S.loadErr = msg(e); }
  if (S.me && S.me.banned) {
    S.banMsg = 'Your account has been suspended.' + (S.me.banned_reason ? ' Reason: ' + S.me.banned_reason : '') + ' Contact support@royce.app if you think this is a mistake.';
    try { await sb.auth.signOut(); } catch (e) {}
    clearSession(); return false;
  }
  try { await loadChrome(); } catch (e) { console.error(e); }
  startRealtime();
  return true;
}
function clearSession() {
  stopRealtime();
  S.session = null; S.me = null; S.priv = {}; S.role = 'user'; S.name = '';
  S.kyc = null; S.content = {}; S.tasks = []; S.apps = []; S.notifs = []; S.convos = []; S.myApps = {}; S.active = null; S.actives = []; S.activeId = ''; S.updates = []; S.completed = []; S.reviews = [];
}
