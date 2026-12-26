/* Royce signed-in pages */
'use strict';

function navItems(active) {
  var um = unreadM(), un = unreadN();
  if (S.role === 'tasker') {
    return [
      { i: 'home', l: 'Dashboard', on: active === 'dash', go: 'tasker' },
      { i: 'searchc', l: 'New Tasks', badge: market().length, on: active === 'new', go: 'new-tasks' },
      { i: 'cc', l: 'My Tasks', on: active === 'progress', go: 'progress' },
      { i: 'trophy', l: 'Completed Tasks', on: active === 'completed', go: 'completed' },
      { i: 'starl', l: 'Reviews', on: active === 'reviews', go: 'reviews' },
      { i: 'bag', l: 'Marketplace', on: active === 'shop', go: 'shop' },
      { i: 'truck', l: 'My Orders', on: active === 'orders', go: 'my-orders' },
      { i: 'wallet', l: 'Sell on Royce', on: active === 'sell', go: 'sell' },
      { i: 'msg', l: 'Messages', badge: um, red: 1, on: active === 'messages', go: 'messages' },
      { i: 'bell', l: 'Notifications', badge: un, red: 1, on: active === 'notifications', go: 'notifications' },
      { i: 'gear', l: 'Profile Settings', on: active === 'settings', go: 'profile-settings' },
      { i: 'headset', l: 'Help &amp; Support', on: active === 'help', go: 'help' }];
  }
  return [
    { i: 'home', l: 'Home', on: active === 'home', go: 'dashboard' },
    { i: 'tasks', l: 'My Tasks', on: active === 'mytasks', go: 'my-tasks', sub: [['All Tasks', 'my-tasks', '', 'all'], ['Active Tasks', 'my-tasks', '', 'active'], ['Completed Tasks', 'my-tasks', '', 'done']] },
    { i: 'plus', l: 'Post a Task', scroll: 'post-form', go: 'dashboard' },
    { i: 'bag', l: 'Marketplace', on: active === 'shop', go: 'shop' },
    { i: 'truck', l: 'My Orders', on: active === 'orders', go: 'my-orders' },
    { i: 'wallet', l: 'Sell on Royce', on: active === 'sell', go: 'sell' },
    { i: 'msg', l: 'Messages', badge: um, red: 1, on: active === 'messages', go: 'messages' },
    { i: 'bell', l: 'Notifications', badge: un, red: 1, on: active === 'notifications', go: 'notifications' },
    { i: 'gear', l: 'Settings', on: active === 'settings', go: 'profile-settings' },
    { i: 'headset', l: 'Help &amp; Support', on: active === 'help', go: 'help' }];
}
function navHTML(items) {
  return items.map(function (it) {
    var h = '<button class="ni ' + (it.on ? 'on' : '') + '" ' + (it.go ? 'data-go="' + it.go + '"' : '') + (it.scroll ? ' data-scroll="' + it.scroll + '"' : '') + '>' + ic(it.i) + it.l + (it.badge ? '<span class="bd ' + (it.red ? 'red' : '') + '">' + it.badge + '</span>' : '') + '</button>';
    if (it.sub) { h += '<div class="sub-n">' + it.sub.map(function (s) { return '<button data-go="' + s[1] + '" data-mf="' + s[3] + '">' + s[0] + '</button>'; }).join('') + '</div>'; }
    return h;
  }).join('');
}
function helpCard() { return '<div class="help">' + ic('headset') + '<b>Need Help?</b><p>Our support team is always here for you.</p><button class="btn btn-o btn-sm" data-go="help">Contact Support</button></div>'; }
function shell(active, body) {
  S.activeNav = active;
  var av = S.me && S.me.avatar_url ? '<img src="' + esc(S.me.avatar_url) + '" alt="" style="width:100%;height:100%;object-fit:cover">' : esc((S.name || 'R').charAt(0).toUpperCase());
  return '<div class="app"><aside class="side">' + logo() + '<nav class="nav" aria-label="App">' + navHTML(navItems(active)) + '</nav><div class="sp"></div>' + helpCard() + '<button class="ni" data-logout>' + ic('logout') + 'Log Out</button></aside><main class="main">' +
    '<div class="top">' + (S.role === 'tasker' ? '<label class="search">' + ic('search') + '<input id="g-search" type="search" placeholder="Search for tasks..." value="' + esc(S.q) + '" aria-label="Search"></label>' : '<span style="flex:1"></span>') + '<div class="r">' + themeBtn() + cartBtn() + '<button class="bell' + (unreadN() ? ' has' : '') + '" aria-label="Notifications" data-go="notifications">' + ic('bell') + '</button><button class="avt" aria-label="Account settings" data-go="profile-settings" data-stab="profile"><b style="overflow:hidden">' + av + '</b>' + ic('chev') + '</button></div></div>' + body + '</main></div>';
}
function localNow() { var d = new Date(Date.now() - new Date().getTimezoneOffset() * 6e4); return d.toISOString().slice(0, 16); }
function dueLabel(t) { return 'Due ' + fmtDue(t.dueAt); }
function reachedN(ups) { return ups.filter(function (u) { return u.kind === 'milestone'; }).length; }
function evImg(url) { return url ? '<a href="' + esc(url) + '" target="_blank" rel="noopener"><img class="evimg" src="' + esc(url) + '" alt="Evidence photo" loading="lazy"></a>' : ''; }
function mediaBox(t) {
  if (!t.media) return '';
  return '<div class="tmedia-w">' + (isVideo(t.media) ? '<video class="tmedia" src="' + esc(t.media) + '" controls playsinline preload="metadata"></video>' : '<a href="' + esc(t.media) + '" target="_blank" rel="noopener"><img class="tmedia" src="' + esc(t.media) + '" alt="Task photo"></a>') + '</div>';
}
function detailBlocks(t) {
  var h = '<div class="body-t"><h3>Task Description</h3><p class="desc">' + esc(t.desc) + '</p></div>' + mediaBox(t);
  if (t.reqs.length) h += '<hr class="hr"><div class="body-t"><h3>Requirements</h3><ul class="reqs">' + t.reqs.map(function (r) { return '<li>' + ic('cf') + '<span>' + esc(r) + '</span></li>'; }).join('') + '</ul></div>';
  if (t.mss.length) h += '<hr class="hr"><div class="body-t"><h3>Milestones</h3><p class="muted" style="font-size:14px;margin-bottom:10px">The customer wants a photo update at each of these steps.</p><ol class="mslist">' + t.mss.map(function (m, i) { return '<li><span>' + (i + 1) + '</span>' + esc(m) + '</li>'; }).join('') + '</ol></div>';
  return h;
}
function updateTitle(k) { return { started: 'Task started', midway: 'Update', completed: 'Marked as completed' }[k] || 'Update'; }
function updList() {
  var g = S.updates.filter(function (u) { return u.kind !== 'milestone' && u.kind !== 'accepted' && u.kind !== 'completed'; });
  if (!g.length) return '';
  return '<h4 class="subh">Other updates</h4><div class="upds">' + g.map(function (u) { return '<div class="upd"><div class="upd-h"><b>' + esc(updateTitle(u.kind)) + '</b><span class="muted">' + u.ago + '</span></div>' + (u.text ? '<p>' + esc(u.text) + '</p>' : '') + evImg(u.img) + '</div>'; }).join('') + '</div>';
}
function msForm(n) {
  return '<form class="msf" id="ms-form" data-ms="' + n + '" novalidate><label class="up" for="ms-file">' + ic('upload') + '<div id="ms-file-l">Add a photo as evidence</div><small>Images, max 5MB</small></label><input id="ms-file" type="file" accept="image/*" class="hide"><div class="in" style="margin-top:10px"><input id="ms-note" maxlength="300" placeholder="Add a note (optional)" aria-label="Note"></div><p class="err" id="ms-err" role="alert" style="margin-top:6px"></p><button class="btn btn-p btn-block" id="ms-btn" type="submit" style="height:46px;border-radius:12px;margin-top:6px">Submit milestone</button></form>';
}
function msTimeline(t, mode) {
  var ups = S.updates, acc = ups.filter(function (u) { return u.kind === 'accepted'; })[0], done = reachedN(ups), total = t.mss.length;
  var h = '<div class="it ok"><span class="nd ok">' + ic('cc-check') + '</span><div><b>Task accepted</b><small>' + (acc ? when(acc.at) : '') + '</small></div></div>';
  t.mss.forEach(function (name, i) {
    var u = ups.filter(function (x) { return x.kind === 'milestone' && x.ms === i + 1; })[0], next = !u && i === done && t.raw === 'in_progress', b = '<b>' + esc(name) + '</b>';
    if (u) b += '<small>Reached ' + u.ago + '</small>' + (u.text ? '<p class="msnote">' + esc(u.text) + '</p>' : '') + evImg(u.img);
    else if (next && mode === 'tasker') b += '<small>Next milestone. Upload a photo as evidence.</small>' + msForm(i + 1);
    else b += '<small>' + (next ? 'Waiting for the tasker' : 'Not reached yet') + '</small>';
    h += '<div class="it ' + (u ? 'ok' : '') + '">' + (u ? '<span class="nd ok">' + ic('cc-check') + '</span>' : '<span class="nd ' + (next ? 'cu' : 'pd') + '">' + (next ? '' : (i + 1)) + '</span>') + '<div>' + b + '</div></div>';
  });
  var fin = t.raw === 'completed', wait = t.raw === 'awaiting_confirmation';
  h += '<div class="it ' + (fin ? 'ok' : '') + '">' + (fin ? '<span class="nd ok">' + ic('cc-check') + '</span>' : '<span class="nd ' + (wait ? 'cu' : 'pd') + '">' + (wait ? '' : (total + 1)) + '</span>') + '<div><b>Task completed</b><small>' + (fin ? 'Confirmed by the customer' : wait ? 'Waiting for the customer to confirm' : 'The tasker marks the task done after the last milestone') + '</small></div></div>';
  return '<div class="tl">' + h + '</div>';
}
function loadingBox(msg) { return '<div class="empty">' + esc(msg || 'Loading...') + '</div>'; }

/* ---------- customer home ---------- */
function dashboard() {
  var act = S.tasks.filter(function (t) { return t.raw !== 'completed' && t.raw !== 'cancelled'; }).length;
  var comp = S.tasks.filter(function (t) { return t.raw === 'completed'; });
  var spent = comp.reduce(function (a, t) { return a + t.price; }, 0);
  var rows = S.tasks.slice(0, 5).map(function (t) { return '<button class="row" data-go="applications" data-pick="' + t.id + '">' + th(t.img) + '<div class="tt"><b>' + esc(t.t) + '</b><div class="meta">' + ic('pin') + esc(t.loc) + ' • ' + ic('cal') + dueLabel(t) + '</div></div>' + tagFor(t.status) + '<span class="amt">' + money(t.price) + '</span><span class="more" aria-hidden="true">•••</span></button>'; }).join('') || '<p class="empty">You have not posted any tasks yet. Use the form to post your first one.</p>';
  var form = '<aside class="panel" id="post-form"><div class="pf-title"><span class="pi">' + ic('plus') + '</span><h3 style="font-size:21px;font-weight:800">Post a New Task</h3></div><p class="muted" style="font-size:13px">Tell us what you need done and get matched with trusted taskers.</p>' +
    '<form id="post-task" novalidate><label class="fl" for="pt-name">Tasking Name <i>*</i></label><div class="in"><input id="pt-name" maxlength="120" placeholder="e.g. Buy groceries from Shoprite"></div>' +
    '<div class="two"><div><label class="fl" for="pt-budget">Budget <i>*</i></label><div class="in"><b style="font-size:15px">₦</b><input id="pt-budget" type="number" min="100" inputmode="numeric" placeholder="Enter budget"></div></div>' +
    '<div><label class="fl" for="pt-cat">Category <i>*</i></label><div class="in"><select id="pt-cat"><option value="">Select category</option>' + CATS.map(function (c) { return '<option>' + esc(c[0]) + '</option>'; }).join('') + '</select>' + ic('chev') + '</div></div></div>' +
    '<label class="fl" for="pt-due">Deadline (date and time) <i>*</i></label><div class="in">' + ic('cal') + '<input id="pt-due" type="datetime-local" min="' + localNow() + '"></div>' +
    '<div class="fgrid"><div><label class="fl" for="pt-state">State <i>*</i></label><div class="in">' + ic('pin') + '<select id="pt-state">' + '<option value="">Select state</option>' + NG_STATES.map(function (x) { return '<option' + (x === ((S.me && S.me.state) || '') ? ' selected' : '') + '>' + x + '</option>'; }).join('') + '</select>' + '</div></div><div><label class="fl" for="pt-city">City / town <i>*</i></label><div class="in">' + ic('pin') + '<input id="pt-city" maxlength="60" placeholder="e.g. Ikeja" value="' + esc((S.me && S.me.city) || '') + '"></div></div></div>' +
    '<label class="fl" for="pt-loc">Address / landmark <i>*</i></label><div class="in">' + ic('pin') + '<input id="pt-loc" maxlength="200" placeholder="Enter location"><button type="button" data-fill-loc aria-label="Use my location" style="border:0;background:none;display:grid;padding:0">' + ic('target') + '</button></div>' +
    '<span class="fl">Add Media (Optional)</span><label class="up" for="pt-file">' + ic('upload') + '<div id="pt-file-l">Click to upload or drag and drop</div><small>Images, videos (Max 5MB)</small></label><input id="pt-file" type="file" accept="image/*,video/mp4,video/quicktime" class="hide">' +
    '<label class="fl" for="pt-desc">Description <i>*</i></label><textarea class="ta" id="pt-desc" placeholder="Describe what you need..."></textarea>' +
    '<label class="fl" for="pt-req">Requirements (optional)</label><textarea class="ta" id="pt-req" style="min-height:90px" placeholder="One requirement per line, for example:&#10;Bring the receipt&#10;Call me before you arrive"></textarea>' +
    '<label class="fl" for="pt-mcount">Progress milestones</label><div class="in"><select id="pt-mcount" aria-label="Number of milestones"><option value="0">No milestones</option>' + [1, 2, 3, 4, 5, 6].map(function (n) { return '<option value="' + n + '">' + n + (n === 1 ? ' milestone' : ' milestones') + '</option>'; }).join('') + '</select>' + ic('chev') + '</div><p class="muted" style="font-size:12.5px;margin-top:6px">Choose how many updates you want to receive. Your tasker uploads a photo as evidence when each one is reached.</p><div id="pt-ms"></div><p class="muted" style="font-size:12.5px;margin:10px 0 0">If you default (for example you abandon a task after a tasker has started, or refuse to confirm finished work), you can lose the funds held for that task and your account can be suspended.</p><p class="err" id="pt-err" role="alert" style="margin-top:8px"></p><button class="btn btn-p btn-block" id="pt-btn" type="submit" style="height:50px;border-radius:12px">Post Task</button></form></aside>';
  var body = '<div class="cols"><div><section class="welcome"><span class="pill"><i></i>Welcome back, ' + esc(S.name) + ' 👋</span><h1>Get things done<br>with <span class="brand">Royce.</span></h1><p>Post tasks, get help from trusted people,<br>and make everyday life easier.</p><button class="btn btn-p" data-scroll="post-form">Post a New Task ' + ic('arrow') + '</button>' + welcomeArt('user') + '</section>' +
    '<div class="stats s3"><div class="stat"><div class="si">' + ic('cc') + '</div><b>' + act + '</b><span>My Tasks</span></div><div class="stat"><div class="si">' + ic('clock') + '</div><b>' + comp.length + '</b><span>Completed</span></div><div class="stat"><div class="si">' + ic('wallet') + '</div><b>' + money(spent) + '</b><span>Total Spent</span></div></div>' +
    '<section class="panel" id="my-tasks"><div class="ph"><h3>My Tasks</h3><button class="link" data-go="my-tasks">View All ' + ic('arrow') + '</button></div><div class="rows">' + rows + '</div></section></div>' + form + '</div>';
  return shell('home', kycBanner() + body);
}

/* ---------- my tasks (customer) ---------- */
function myRows() {
  var f = S.myFilter, q = S.q.trim().toLowerCase();
  var l = S.tasks.filter(function (t) { var done = t.raw === 'completed' || t.raw === 'cancelled'; return (f === 'all' || (f === 'active' && !done) || (f === 'done' && t.raw === 'completed')) && (!q || t.t.toLowerCase().indexOf(q) > -1); });
  if (!l.length) return '<p class="empty">No tasks here yet.</p>';
  return l.map(function (t) { return '<button class="row" data-go="applications" data-pick="' + t.id + '">' + th(t.img) + '<div class="tt"><b>' + esc(t.t) + '</b><div class="meta">' + ic('pin') + esc(t.loc) + ' • ' + ic('cal') + dueLabel(t) + '</div></div>' + tagFor(t.status) + '<span class="amt">' + money(t.price) + '</span></button>'; }).join('');
}
function myTasks() {
  var f = S.myFilter, all = S.tasks.length, done = S.tasks.filter(function (t) { return t.raw === 'completed'; }).length, act = S.tasks.filter(function (t) { return t.raw !== 'completed' && t.raw !== 'cancelled'; }).length;
  function tb(k, l) { return '<button class="' + (f === k ? 'on' : '') + '" data-mf="' + k + '">' + l + '</button>'; }
  return shell('mytasks', '<div class="pg-h"><div><h1>My Tasks</h1><p class="muted">Everything you have posted on Royce.</p></div><button class="btn btn-p" data-go="dashboard" data-scroll="post-form">Post a New Task ' + ic('arrow') + '</button></div><div class="tools"><div class="filters">' + tb('all', 'All (' + all + ')') + tb('active', 'Active (' + act + ')') + tb('done', 'Completed (' + done + ')') + '</div><label class="in"><span style="display:grid">' + ic('search') + '</span><input id="my-q" type="search" placeholder="Search my tasks..." value="' + esc(S.q) + '" aria-label="Search my tasks"></label></div><section class="panel"><div class="rows" id="my-res">' + myRows() + '</div></section>');
}

/* ---------- task page (customer): task details, who accepted it, progress ---------- */
function applications() {
  var t = S.tasks.filter(function (x) { return x.id === S.pickId; })[0];
  if (!t) return shell('mytasks', '<div class="pg-h"><div><h1>Task</h1></div></div><section class="panel">' + loadingBox('Pick a task from My Tasks to see it here.') + '<p style="text-align:center"><button class="btn btn-p" data-go="my-tasks">Go to My Tasks</button></p></section>');
  var a = S.apps[0], open = t.raw === 'open';
  var statusTag = '<span class="tag ' + (open ? 'prog' : 'done') + '" style="padding:8px 18px;font-size:13px"><span style="width:8px;height:8px;border-radius:50%;background:' + (open ? 'var(--ok)' : 'var(--info)') + ';margin-right:8px;display:inline-block"></span>' + esc(t.status) + '</span>';
  var details = '<div class="facts"><div class="fact"><span class="fi">' + ic('wallet') + '</span><div><b>' + money(t.price) + '</b><span>Budget</span></div></div><div class="fact"><span class="fi">' + ic('cal') + '</span><div><b style="font-size:14px">' + fmtDue(t.dueAt) + '</b><span>Deadline</span></div></div><div class="fact"><span class="fi">' + ic('pin') + '</span><div><b style="font-size:14px">' + esc(t.loc) + '</b><span>Location</span></div></div><div class="fact"><span class="fi">' + ic('brief') + '</span><div><b style="font-size:14px">' + esc(t.cat) + '</b><span>Category</span></div></div></div><hr class="hr">' + detailBlocks(t);
  var wait = open ? '<div class="drop" style="margin-top:18px">' + ic('clock') + '<div><b style="font-size:14px">Waiting for a tasker</b><small>The first tasker to accept gets the task. You will be notified straight away.</small></div></div>' : '';
  var prof;
  if (!a) { prof = '<aside class="panel"><h3 style="font-size:21px;font-weight:800">Your Tasker</h3><p class="empty">No tasker yet. Taskers near you can see this task and accept it.</p></aside>'; }
  else {
    prof = '<aside class="panel"><h3 style="font-size:21px;font-weight:800">Your Tasker</h3><hr class="hr" style="margin-top:12px"><div class="tp-h">' + avatar(a, 92) + '<div><div style="font-size:22px;font-weight:800;display:flex;gap:6px;align-items:center">' + esc(a.n) + (a.verified ? ic('cf', 'vf') : '') + '</div><div class="muted" style="display:flex;gap:6px;align-items:center;margin-block:4px">' + ic('pin') + esc(a.loc) + '</div><div style="display:flex;gap:6px;align-items:center"><span style="color:var(--star)">' + ic('star') + '</span><b>' + (a.r ? a.r.toFixed(1) : 'New') + '</b><span class="muted">(' + a.rv + ' reviews)</span></div></div></div><div class="tp-stats"><div><b>' + a.done + '</b><span>Completed<br>Tasks</span></div><div><b>' + (a.r ? a.r.toFixed(1) : '\u2013') + '</b><span>Rating</span></div><div><b style="font-size:15px">' + esc(a.since || '\u2013') + '</b><span>Member since</span></div></div><h4 style="font-size:18px;font-weight:800">About</h4><p style="margin-top:8px;font-size:15px">' + esc(a.bio) + '</p>' + (a.skills.length ? '<div class="skills">' + a.skills.map(function (s) { return '<span>' + esc(s) + '</span>'; }).join('') + '</div>' : '') +
      '<hr class="hr"><button class="btn btn-p btn-block" style="height:52px;border-radius:14px" data-msgto="' + a.taskerId + '" data-msgtask="' + t.id + '">' + ic('msgd') + 'Message Tasker</button></aside>';
  }
  return shell('mytasks', '<div class="cols" style="grid-template-columns:minmax(0,1fr) 380px"><div style="display:flex;flex-direction:column;gap:16px;min-width:0"><section class="panel"><button class="back" data-go="my-tasks" style="padding-top:0">' + ic('back') + 'Back to My Tasks</button><div class="tkhead">' + th(t.img) + '<div><h2>' + esc(t.t) + '</h2><div class="meta">' + ic('pin') + esc(t.loc) + ' \u2022 ' + ic('cal') + dueLabel(t) + '<span>|</span><b>' + money(t.price) + '</b></div></div>' + statusTag + '</div>' + wait + details + '</section>' + (open ? '' : progressPanel(t)) + '</div>' + prof + '</div>');
}
function progressPanel(t) {
  var done = reachedN(S.updates), total = t.mss.length, action = '';
  if (t.raw === 'awaiting_confirmation') action = '<div class="drop" style="margin-top:14px">' + ic('cc-check') + '<div><b style="font-size:14px">Your tasker says the task is done</b><small>Confirm to release it and close the task.</small></div></div><button class="btn btn-p btn-block" style="margin-top:12px;height:50px;border-radius:12px" data-confirm="' + t.id + '">' + ic('cc-check') + 'Confirm &amp; Pay</button>';
  else if (t.raw === 'completed') {
    if (S.myReview) action = '<div class="drop" style="margin-top:14px">' + stars(S.myReview.rating) + '<div><b style="font-size:14px">Thanks for your review</b><small>' + esc(S.myReview.comment || '') + '</small></div></div>';
    else action = '<form id="review-form" style="margin-top:14px"><b>Rate your tasker</b><div class="chips" style="margin-block:8px">' + [1, 2, 3, 4, 5].map(function (n) { return '<button type="button" class="chipb ' + (S.reviewStars === n ? 'on' : '') + '" data-stars="' + n + '">' + n + ' ★</button>'; }).join('') + '</div><textarea class="ta" id="rv-text" maxlength="500" placeholder="Say a few words about the service (optional)"></textarea><button class="btn btn-p" style="margin-top:10px;border-radius:12px;height:46px" id="rv-btn">Submit review</button></form>';
  }
  return '<section class="panel"><div class="ph"><h3>Task Progress</h3>' + (total ? '<span class="muted" style="font-size:13.5px">' + done + ' of ' + total + ' milestones</span>' : '') + '</div>' + (total ? '<div class="pbar"><i style="width:' + Math.round(done / total * 100) + '%"></i></div>' : '') + msTimeline(t, 'customer') + updList() + action + '</section>';
}

/* ---------- tasker home ---------- */
function switcher() {
  if (S.actives.length < 2) return '';
  return '<div class="chips" style="margin:0" role="tablist" aria-label="Your active tasks">' + S.actives.map(function (t) { return '<button class="chipb ' + (t.id === S.activeId ? 'on' : '') + '" data-activate="' + t.id + '">' + esc(t.t.length > 26 ? t.t.slice(0, 26) + '\u2026' : t.t) + '</button>'; }).join('') + '</div>';
}
function tasker() {
  var list = market().slice(0, 3).map(function (t) { return '<div class="row" style="cursor:default">' + th(t.img) + '<div class="tt"><b>' + esc(t.t) + '</b><div class="meta">' + ic('pin') + esc(t.loc) + ' • ' + ic('cal') + dueLabel(t) + '</div></div><span class="amt">' + money(t.price) + '</span><button class="btn btn-p btn-sm" data-go="task-detail" data-view="' + t.id + '" style="padding-inline:1.4rem">' + 'View Task' + '</button></div>'; }).join('') || '<p class="empty">No open tasks right now. Check back soon.</p>';
  var a = S.active, ongoing;
  if (a) {
    var done = a.raw === 'awaiting_confirmation', total = a.mss.length, got = reachedN(S.updates), nextName = a.mss[got];
    var prog = total ? '<div style="margin-top:14px"><div style="display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap;font-size:13px"><b>' + got + ' of ' + total + ' milestones</b><span class="muted">' + (got < total ? 'Next: ' + esc(nextName) : 'All reached') + '</span></div><div class="pbar"><i style="width:' + Math.round(got / total * 100) + '%"></i></div></div>' : '';
    ongoing = '<div class="mini">' + th(a.img) + '<div><b style="font-size:16px">' + esc(a.t) + '</b><div style="margin-top:6px;display:flex;gap:10px;align-items:center;flex-wrap:wrap">' + (done ? '<span class="tag done">Awaiting confirmation</span>' : '<span class="tag open" style="padding:5px 14px;font-size:12px">In Progress</span>') + '<span class="muted" style="font-size:13px">' + dueLabel(a) + '</span></div></div></div>' + prog + '<div class="drop">' + ic('pin') + '<div><b style="font-size:13px">Location</b><small>' + esc(a.loc) + '</small></div></div>' +
      (done ? '<button class="btn btn-o btn-block" style="margin-top:14px;height:46px;border-radius:12px" disabled>Waiting for the customer to confirm</button>' : '<button class="btn btn-p btn-block" style="margin-top:14px;height:46px;border-radius:12px" data-go="progress">' + ic('upload') + (total && got < total ? 'Post milestone evidence' : (total ? 'Mark as completed' : 'Post an update')) + '</button>');
  } else { ongoing = '<p class="empty">No active task. Accept a task to get started.</p><button class="btn btn-o btn-block" data-go="new-tasks">Browse New Tasks</button>'; }
  var applied = S.completed.length + S.actives.length, rating = Number(S.me && S.me.rating_avg) || 0, rc = (S.me && S.me.review_count) || 0, lastR = S.reviews[0];
  var body = '<section class="welcome" style="padding:20px 26px"><h2 style="font-size:32px">Welcome back, ' + esc(S.name) + '!</h2><p>Keep finding great tasks and grow your reputation on Royce.</p><button class="btn btn-p" data-scroll="new-tasks">Browse New Tasks ' + ic('arrow') + '</button>' + welcomeArt('tasker') + '</section>' +
    '<div class="stats s4"><div class="stat"><div class="si">' + ic('doc') + '</div><b>' + market().length + '</b><span>New Tasks</span></div><div class="stat"><div class="si">' + ic('brieff') + '</div><b>' + applied + '</b><span>My Tasks</span></div><div class="stat"><div class="si">' + ic('target') + '</div><b>' + S.actives.length + '</b><span>Active Tasks</span></div><div class="stat"><div class="si">' + ic('wallet') + '</div><b>' + money(S.earned) + '</b><span>Total Earned</span></div></div>' +
    '<div class="cols" style="grid-template-columns:minmax(0,1.15fr) minmax(0,1fr)"><section class="panel" id="new-tasks"><div class="ph"><h3>New Tasks</h3><button class="link" data-go="new-tasks">View All ' + ic('arrow') + '</button></div><div class="rows">' + list + '</div></section>' +
    '<section class="panel"><div class="ph"><h3>Ongoing Task' + (S.actives.length > 1 ? 's (' + S.actives.length + ')' : '') + '</h3>' + (a ? '<button class="link" data-go="progress">View Details ' + ic('arrow') + '</button>' : '') + '</div>' + ongoing + '</section></div>' +
    '<div class="cols" style="grid-template-columns:minmax(0,1.15fr) minmax(0,1fr);margin-top:16px"><section class="panel"><div class="ph"><h3>' + ic('starl', 'brand') + ' Your Rating &amp; Reviews</h3><button class="link" data-go="reviews">View All ' + ic('arrow') + '</button></div><div class="rate"><div><big>' + (rating ? rating.toFixed(1) : '–') + '</big></div><div>' + stars(rating) + '<div style="font-size:13px;margin-top:6px">Based on ' + rc + ' review' + (rc === 1 ? '' : 's') + '</div></div>' + (lastR ? '<div class="quote"><span class="q">“</span><div style="font-size:13.5px">“' + esc(lastR.text || 'Rated ' + lastR.stars + ' stars') + '”<div class="muted" style="margin-top:6px">— ' + esc(lastR.n) + '</div></div></div>' : '') + '</div></section>' +
    '<section class="panel"><div class="ph"><h3>' + ic('userf', 'brand') + ' Update Your Bio</h3><button class="btn btn-o btn-sm" data-go="profile-settings" data-stab="profile">Update Bio ' + ic('arrow') + '</button></div><p class="muted" style="font-size:13.5px">Tell clients about your skills and experience.</p><div class="biobox">' + ic('brieff') + '<span>' + esc((S.me && S.me.bio) || 'You have not added a bio yet.') + '</span></div></section></div>';
  return shell('dash', kycBanner() + body);
}
function newTasks() {
  return shell('new', kycBanner() + '<div class="pg-h"><div><h1>New Tasks</h1><p class="muted">Pick a task that fits your skills and accept it in one tap.</p></div></div>' + tools() + chips() + qfChips() + '<p class="muted" id="res-meta" style="margin:10px 2px 0;font-size:13.5px">' + resMeta() + '</p><div class="panel" style="margin-top:10px"><div class="rows" id="res">' + resHTML(false) + '</div></div>');
}

/* ---------- task detail + accept ---------- */
function taskDetail() {
  var t = S.cur;
  if (!t) return shell('new', '<section class="panel"><button class="back" data-go="new-tasks" style="padding-top:0">' + ic('back') + 'Back to Tasks</button>' + loadingBox('This task is no longer available.') + '</section>');
  var mine = t.tasker_id === uid();
  var poster = S.poster ? person(S.poster) : { n: 'Royce member', l: 'R' };
  var canApply = t.raw === 'open' && S.role === 'tasker' && !mine;
  var body = '<div class="cols" style="grid-template-columns:minmax(0,1fr) 380px"><div style="min-width:0"><section class="panel"><button class="back" data-go="new-tasks" style="padding-top:0">' + ic('back') + 'Back to Tasks</button>' +
    '<div class="tdhead"><div><span class="chip">' + ic('truck') + esc(t.cat === 'Deliveries' ? 'Delivery' : t.cat) + '</span><h1>' + esc(t.t) + '</h1><div class="meta muted" style="display:flex;gap:8px 18px;font-size:15px;flex-wrap:wrap"><span style="display:flex;gap:8px;align-items:center">' + ic('pin') + esc(place(t)) + '</span><span style="display:flex;gap:8px;align-items:center">' + ic('clock') + dueLabel(t) + '</span></div></div></div>' +
    '<div class="facts"><div class="fact"><span class="fi">' + ic('wallet') + '</span><div><b>' + money(t.price) + '</b><span>Budget</span></div></div><div class="fact"><span class="fi">' + ic('cal') + '</span><div><b style="font-size:14px">' + fmtDue(t.dueAt) + '</b><span>Deadline</span></div></div><div class="fact"><span class="fi"><svg class="ic" viewBox="0 0 24 24"><path d="M5 20v-6M12 20V8M19 20v-9" stroke-width="3.5"/></svg></span><div><b>' + t.pri + '</b><span>Priority</span></div></div><div class="fact"><span class="fi">' + ic('brief') + '</span><div><b style="font-size:14px">' + esc(t.cat) + '</b><span>Category</span></div></div></div><hr class="hr">' +
    detailBlocks(t) + '<hr class="hr"><div class="body-t"><h3>Additional Info</h3><p style="display:flex;gap:10px;align-items:center;font-size:14.5px">' + ic('info') + 'Message the customer after you accept if you need more details.</p><div class="tags">' + t.tags.map(function (x) { return '<span>' + esc(x) + '</span>'; }).join('') + (t.urgent ? '<span class="urg">Urgent</span>' : '') + '</div></div></section>' +
    '<div class="postedby"><div><span class="av2">' + esc(poster.l) + '</span><div><span class="muted" style="font-size:12px">Posted by</span><div style="font-weight:700;display:flex;gap:6px;align-items:center;font-size:17px">' + esc(poster.n) + (S.poster && S.poster.verified ? ic('cf', 'vf') : '') + '</div></div></div><div>' + ic('star') + '<b style="font-size:17px;color:var(--fg)">' + (S.poster && Number(S.poster.rating_avg) ? Number(S.poster.rating_avg).toFixed(1) : 'New') + '</b> <span class="muted">(' + ((S.poster && S.poster.review_count) || 0) + ' reviews)</span></div><div class="muted" style="font-size:13.5px">Member since ' + (S.poster ? since(S.poster.created_at) : '') + '</div></div></div>' +
    '<div class="sidecol"><aside class="panel"><h2 style="font-size:23px;font-weight:800">Accept this task</h2><p class="muted" style="font-size:14.5px;margin-block:10px 18px">' + (t.raw === 'open' ? 'The first tasker to accept gets the task. Once it is yours you can message the customer' + (t.mss.length ? ' and post a photo at each milestone.' : ' and post updates.') + ' You can cancel within ' + GRACE_MIN + ' minutes of accepting. After that you must deliver, or your account may be suspended.' : (mine ? 'This task is yours. Open it to post updates.' : 'This task has already been taken.')) + '</p>' +
    (S.role === 'tasker' && t.raw === 'open' && !mine ? feeBox(t) : '') + '<p class="err" id="ap-err" role="alert" style="margin-bottom:8px"></p>' + (canApply ? '<button class="btn btn-p btn-block" id="ap-submit" data-accept="' + t.id + '" style="height:52px;border-radius:12px;font-size:16px">' + ic('cc-check') + 'Accept Task</button>' : (mine ? '<button class="btn btn-p btn-block" data-go="progress" style="height:52px;border-radius:12px">Open my task</button>' : '<button class="btn btn-o btn-block" disabled style="height:52px;border-radius:12px">' + (S.role === 'tasker' ? 'No longer available' : 'Taskers only') + '</button>')) + '<p class="secure">' + ic('lock') + 'Payment is held until the customer confirms the work</p></aside><button class="report" data-report="' + t.id + '">' + ic('flag') + 'Report Task</button></div></div>';
  return shell('new', kycBanner() + body);
}

/* ---------- tasker progress ---------- */
function graceLeft(a) { return a.acceptedAt ? new Date(a.acceptedAt).getTime() + GRACE_MIN * 6e4 - Date.now() : -1; }
function fmtLeft(ms) { var s = Math.max(0, Math.ceil(ms / 1000)), m = Math.floor(s / 60); return m + ':' + ('0' + (s % 60)).slice(-2); }
function graceBox(a, awaiting) {
  if (awaiting) return '';
  var left = graceLeft(a), strikes = (S.me && S.me.strikes) || 0;
  var started = reachedN(S.updates) > 0 || (S.updates || []).some(function (u) { return u.kind !== 'accepted'; });
  var warn = '<p class="muted" style="font-size:13px;margin-top:10px">Strikes: <b>' + strikes + ' of 3</b>. Defaulting (cancelling late or not delivering) can lead to loss of funds and a suspended account.</p>';
  var h = '<aside class="panel" id="grace-box"><h3 style="font-size:19px;font-weight:800;margin-bottom:10px">Cancel this task</h3>';
  if (left > 0 && !started) {
    if (S.relAsk === a.id) h += '<p style="font-size:14px;margin-bottom:12px">Release this task back to the list? Other taskers will be able to accept it. You will not be able to accept it again.</p><div style="display:flex;gap:10px"><button class="btn btn-p" style="flex:1" data-release-yes="' + a.id + '">Yes, release</button><button class="btn btn-o" style="flex:1" data-release-no>Keep it</button></div>';
    else h += '<p class="muted" style="font-size:13.5px;margin-bottom:12px">You can still cancel for free. Time left: <b id="grace-left" data-until="' + (new Date(a.acceptedAt).getTime() + GRACE_MIN * 6e4) + '">' + fmtLeft(left) + '</b></p><button class="btn btn-o btn-block" style="height:48px;border-radius:12px" data-release="' + a.id + '">Cancel and release task</button>';
    h += '<p class="err" id="rel-err" role="alert"></p>';
  } else if (left > 0 && started) h += '<p class="muted" style="font-size:13.5px">You have already started work on this task, so it can no longer be released. Please finish it.</p>';
  else h += '<p style="font-size:13.5px;color:var(--bad,#C62828)">The ' + GRACE_MIN + '-minute cancel window has ended. You are expected to deliver this task. If you cannot, message the customer and contact support. Not delivering can lead to a suspension.</p>';
  return h + warn + '</aside>';
}
function progress() {
  var a = S.active;
  if (!a) return shell('progress', '<div class="pg-h"><div><h1>My Tasks</h1><p class="muted">Your active tasks and their progress will show here.</p></div></div><section class="panel"><p class="empty">You do not have an active task right now.</p><p style="text-align:center"><button class="btn btn-p" data-go="new-tasks">Browse New Tasks</button></p></section>');
  var awaiting = a.raw === 'awaiting_confirmation', total = a.mss.length, got = reachedN(S.updates), allDone = got >= total;
  var cust = S.activeCustomer ? person(S.activeCustomer) : { n: 'Customer', l: 'C', bg: '#DCE7FF', fg: '#0A55E8', img: '' };
  var head = '<section class="tphead">' + th(a.img) + '<div style="flex:1;min-width:0"><h1>' + esc(a.t) + '</h1><div style="display:flex;align-items:center;gap:10px 14px;margin-block:8px;flex-wrap:wrap"><span class="tag ' + (awaiting ? 'done' : 'open') + '" style="padding:6px 14px;font-size:12.5px">' + (awaiting ? 'Awaiting confirmation' : 'In Progress') + '</span><span class="muted">Task ID: #RT-' + esc(a.id.slice(0, 4).toUpperCase()) + '</span></div><div class="muted" style="display:flex;gap:6px 16px;flex-wrap:wrap;font-size:13.5px"><span style="display:flex;gap:6px;align-items:center">' + ic('pin') + esc(place(a)) + '</span><span style="display:flex;gap:6px;align-items:center">' + ic('cal') + dueLabel(a) + '</span><span style="display:flex;gap:6px;align-items:center">' + ic('wallet') + money(a.price) + '</span></div></div></section>';
  var prog = '<section class="panel"><div class="ph"><h3 style="display:flex;gap:12px;align-items:center"><span style="width:34px;height:34px;border-radius:50%;background:var(--brand);color:var(--brand-fg);display:grid;place-items:center;flex:none">' + ic('bolt') + '</span>Task Progress</h3><button data-refresh style="border:0;background:none;padding:2px;color:var(--fg)" aria-label="Refresh">' + ic('refresh') + '</button></div>' + (total ? '<div class="muted" style="font-size:13.5px;margin-bottom:8px">' + got + ' of ' + total + ' milestones reached</div><div class="pbar"><i style="width:' + Math.round(got / total * 100) + '%"></i></div>' : '') + msTimeline(a, 'tasker') + updList() + '</section>';
  var details = '<section class="panel"><div class="ph"><h3>Task details</h3></div>' + detailBlocks(a) + '</section>';
  var upd = '<section class="panel"><div class="ph"><h3>Send a general update</h3></div><p class="muted" style="font-size:13.5px;margin-bottom:10px">For anything that is not a milestone, like a question or a delay.</p><form class="msgbar" id="upd-form" style="padding:0;border:0;background:none"><label class="in" for="upd-msg" style="min-width:0"><label for="upd-file" style="cursor:pointer;display:grid" aria-label="Attach photo">' + ic('clip') + '</label><input id="upd-msg" placeholder="Add a message or update..." ' + (awaiting ? 'disabled' : '') + '></label><input type="file" id="upd-file" accept="image/*" class="hide"><button class="btn btn-p" id="upd-btn" style="height:50px;border-radius:12px;padding-inline:1.6rem" ' + (awaiting ? 'disabled' : '') + '>Send</button></form><p class="muted" id="upd-file-l" style="font-size:12.5px;margin-top:6px"></p></section>';
  var side = '<div class="sidecol">' + graceBox(a, awaiting) + '<aside class="panel"><h3 style="font-size:19px;font-weight:800;margin-bottom:14px">Customer</h3><div class="tp-h" style="margin-top:0">' + avatar(cust, 64) + '<div><div style="font-size:18px;font-weight:800;display:flex;gap:6px;align-items:center">' + esc(cust.n) + (S.activeCustomer && S.activeCustomer.verified ? ic('cf', 'vf') : '') + '</div><div class="muted" style="font-size:13px">' + esc((S.activeCustomer && S.activeCustomer.location) || '') + '</div></div></div><button class="btn btn-o btn-block" style="height:48px;border-radius:12px;margin-top:14px" data-msgto="' + a.customer_id + '" data-msgtask="' + a.id + '">' + ic('msg') + 'Message ' + esc(cust.n.split(' ')[0] || 'Customer') + '</button></aside>' +
    '<aside class="panel"><h3 style="font-size:19px;font-weight:800;margin-bottom:10px">Finish the task</h3><p class="muted" style="font-size:13.5px;margin-bottom:12px">' + (awaiting ? 'The customer has been asked to confirm.' : (allDone ? 'All milestones are done. You can mark the task as completed.' : 'Post evidence for every milestone first (' + got + ' of ' + total + ' done).')) + '</p><button class="btn btn-p btn-block" style="height:52px;border-radius:12px" data-complete ' + (awaiting || !allDone ? 'disabled' : '') + '>' + ic('cc-check') + (awaiting ? 'Waiting for confirmation' : 'Mark Task as Completed') + '</button></aside></div>';
  return shell('progress', '<div class="cols" style="grid-template-columns:minmax(0,1fr) 380px"><div style="display:flex;flex-direction:column;gap:14px;min-width:0">' + switcher() + '<button class="back" data-go="tasker" style="padding:0 4px">' + ic('back') + 'Back to Dashboard</button>' + head + prog + details + upd + '</div>' + side + '</div>');
}

/* ---------- completed + reviews (tasker) ---------- */
function completed() {
  var rows = S.completed.map(function (t) { return '<div class="row" style="cursor:default"><span class="fi" style="width:46px;height:46px;border-radius:14px;background:var(--okbg);color:var(--ok);display:grid;place-items:center;flex:none">' + ic('cc-check') + '</span><div class="tt"><b>' + esc(t.t) + '</b><div class="meta">' + ic('pin') + esc(t.loc) + '</div></div><span class="amt">' + money(youEarn(t.price)) + '<small class="muted" style="display:block;font-size:11px;font-weight:500;text-align:right">after ' + FEE_PCT + '% fee</small></span></div>'; }).join('') || '<p class="empty">You have not completed any tasks yet.</p>';
  var rating = Number(S.me && S.me.rating_avg) || 0;
  return shell('completed', '<div class="pg-h"><div><h1>Completed Tasks</h1><p class="muted">Your finished work and what you earned.</p></div></div><div class="stats s3" style="margin-top:0"><div class="stat"><div class="si">' + ic('trophy') + '</div><b>' + S.completed.length + '</b><span>Completed</span></div><div class="stat"><div class="si">' + ic('star') + '</div><b>' + (rating ? rating.toFixed(1) : '–') + '</b><span>Average rating</span></div><div class="stat"><div class="si">' + ic('wallet') + '</div><b>' + money(S.earned) + '</b><span>Total Earned</span></div></div><section class="panel"><div class="ph"><h3>Finished tasks</h3></div><div class="rows">' + rows + '</div></section>');
}
function reviews() {
  var f = S.revF, all = S.reviews, list = all.filter(function (r) { return f === 'all' || r.stars === +f; });
  var total = all.length, avg = total ? all.reduce(function (a, r) { return a + r.stars; }, 0) / total : 0;
  var bars = [5, 4, 3, 2, 1].map(function (n) { var c = all.filter(function (r) { return r.stars === n; }).length; return '<div class="br"><span>' + n + ' ★</span><div class="tr"><i style="width:' + (total ? Math.round(c / total * 100) : 0) + '%"></i></div><span class="muted">' + c + '</span></div>'; }).join('');
  function tb(k, l) { return '<button class="' + (f === k ? 'on' : '') + '" data-rev="' + k + '">' + l + '</button>'; }
  var items = list.map(function (r) { return '<div class="row" style="align-items:flex-start;cursor:default"><span class="bigav" style="width:46px;height:46px;font-size:20px;background:var(--infobg);color:var(--info);flex:none">' + esc(r.n.charAt(0)) + '</span><div class="tt"><div style="display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap"><b>' + esc(r.n) + '</b><span class="muted" style="font-size:12px">' + r.ago + '</span></div>' + stars(r.stars) + '<p style="margin-top:4px;font-size:14px">' + esc(r.text) + '</p><div class="meta">' + esc(r.task) + '</div></div></div>'; }).join('') || '<p class="empty">No reviews yet.</p>';
  return shell('reviews', '<div class="pg-h"><div><h1>Reviews</h1><p class="muted">What customers say about your work.</p></div></div><div class="cols" style="grid-template-columns:300px minmax(0,1fr)"><section class="panel"><div class="rate" style="flex-direction:column;align-items:flex-start;gap:8px"><big style="font-size:54px;font-weight:800;line-height:1">' + (total ? avg.toFixed(1) : '–') + '</big>' + stars(avg) + '<span class="muted">Based on ' + total + ' review' + (total === 1 ? '' : 's') + '</span></div><div class="bars" style="display:flex;flex-direction:column;gap:10px;margin-top:18px">' + bars + '</div></section><section class="panel"><div class="filters" style="margin-bottom:10px;overflow-x:auto">' + tb('all', 'All') + tb('5', '5 stars') + tb('4', '4 stars') + tb('3', '3 stars') + '</div><div class="rows">' + items + '</div></section></div>');
}

/* ---------- messages ---------- */
function currentConvo() { return S.convos.filter(function (c) { return c.id === S.convoId; })[0] || S.convos[0] || null; }
function messages() {
  var c = currentConvo();
  if (!S.convos.length) return shell('messages', '<div class="pg-h" style="margin-bottom:12px"><div><h1>Messages</h1></div></div><section class="panel"><p class="empty">No conversations yet. Once you message a tasker or customer about a task, it will show up here.</p></section>');
  S.convoId = c.id;
  var list = S.convos.map(function (x) { var last = x.msgs[x.msgs.length - 1]; return '<button class="cv ' + (x.id === c.id ? 'on' : '') + '" data-conv="' + x.id + '">' + avatar(x, 46) + '<div class="cvt"><b>' + esc(x.n) + '</b><small>' + esc(last ? (last.me ? 'You: ' + last.t : last.t) : 'Say hello') + '</small></div><div class="cvm"><span>' + (last ? last.ago : '') + '</span>' + (x.unread ? '<i class="bd">' + x.unread + '</i>' : '') + '</div></button>'; }).join('');
  var bub = c.msgs.map(function (m) { return '<div class="bub2' + (m.me ? ' me' : '') + '">' + esc(m.t) + '<small>' + m.ago + '</small></div>'; }).join('') || '<p class="empty">No messages yet. Say hello.</p>';
  return shell('messages', '<div class="pg-h" style="margin-bottom:12px"><div><h1>Messages</h1></div></div><div class="msgs' + (S.mOpen ? ' open' : '') + '"><div class="cvl" role="list">' + list + '</div><div class="thr"><div class="thr-h"><button class="mback" data-mback aria-label="Back to conversations">' + ic('back') + '</button>' + avatar(c, 42) + '<div style="min-width:0"><b>' + esc(c.n) + '</b><div class="muted" style="font-size:12.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">' + esc(c.task) + '</div></div></div><div class="thr-b" id="thread-b">' + bub + '</div><form class="thr-f" id="msg-form"><label class="in" for="msg-in">' + ic('clip') + '<input id="msg-in" placeholder="Write a message..." autocomplete="off" maxlength="2000"></label><button class="btn btn-p" style="border-radius:12px" aria-label="Send">' + ic('send') + 'Send</button></form></div></div>');
}

/* ---------- notifications ---------- */
function notifications() {
  var f = S.nf;
  var list = S.notifs.map(function (n, i) { return { n: n, i: i }; }).filter(function (o) { return f === 'all' || !o.n.read; });
  var rows = list.map(function (o) { var n = o.n; return '<button class="nitem ' + (n.read ? '' : 'un') + '" data-notif="' + o.i + '"><span class="ni-i">' + ic(n.i) + '</span><div style="flex:1;min-width:0"><b>' + esc(n.t) + '</b><p>' + esc(n.d) + '</p><small>' + n.ago + '</small></div>' + (n.read ? '' : '<span class="udot" aria-label="Unread"></span>') + '</button>'; }).join('') || '<p class="empty">You’re all caught up.</p>';
  function tb(k, l) { return '<button class="' + (f === k ? 'on' : '') + '" data-nf="' + k + '">' + l + '</button>'; }
  return shell('notifications', '<div class="pg-h"><div><h1>Notifications</h1><p class="muted">Updates on your tasks, payments and messages.</p></div><button class="btn btn-o btn-sm" data-readall>Mark all as read</button></div><div class="tools"><div class="filters">' + tb('all', 'All') + tb('unread', 'Unread (' + unreadN() + ')') + '</div></div><section class="panel"><div class="rows">' + rows + '</div></section>');
}

/* ---------- profile settings ---------- */
function sw(key, on, label, sub) { return '<div class="setrow"><div><b>' + label + '</b><small>' + sub + '</small></div><label class="sw"><input type="checkbox" data-nt="' + key + '" ' + (on ? 'checked' : '') + ' aria-label="' + label + '"><span></span></label></div>'; }
/* picture on the right of the dashboard welcome card: editable by admins (Site tab) */
function welcomeArt(who) {
  var c = S.content || {}, img = c['hero_image_' + who], link = c['hero_link_' + who];
  var ok = function (u) { return /^https:\/\/[^\s<>"']+$/i.test(u || ''); };
  var tag = '<img class="deco' + (ok(img) ? ' custom' : '') + '" src="' + (ok(img) ? esc(img) : 'img/welcome-' + (who === 'tasker' ? 'tasker' : 'user') + '.jpg') + '" alt="">';
  return ok(link) ? '<a href="' + esc(link) + '" target="_blank" rel="noopener noreferrer sponsored" style="display:contents">' + tag + '</a>' : tag;
}
/* ---------- verification (mock KYC) ---------- */
var ID_TYPES = [['nin', 'National ID (NIN)'], ['drivers_license', 'Driver\'s licence'], ['passport', 'International passport'], ['voters_card', 'Voter\'s card (PVC)']];
function idTypeName(k) { var r = ID_TYPES.filter(function (x) { return x[0] === k; })[0]; return r ? r[1] : k; }
function maskId(n) { n = String(n || ''); return n.length > 4 ? new Array(n.length - 3).join('\u2022') + n.slice(-4) : n; }
function kycBanner() {
  var me = S.me || {};
  if (!S.session || me.kyc_status === 'approved') return '';
  var tk = S.role === 'tasker', st = me.kyc_status || 'none';
  if (st === 'pending') return '<div class="note-b" role="status" style="background:var(--warnbg,#FEF3C7);color:var(--warn,#B45309);border-radius:12px;padding:12px 14px;margin-bottom:14px;font-size:14px"><b>Verification under review.</b> ' + (tk ? 'You can accept tasks as soon as it is approved.' : 'We will let you know when it is done.') + '</div>';
  return '<div class="note-b" role="status" style="background:var(--warnbg,#FEF3C7);color:var(--warn,#B45309);border-radius:12px;padding:12px 14px;margin-bottom:14px;font-size:14px;display:flex;gap:10px 14px;align-items:center;flex-wrap:wrap;justify-content:space-between"><span><b>' + (st === 'rejected' ? 'Verification was not approved.' : (tk ? 'Verify your identity to accept tasks.' : 'Verify your identity to build trust.')) + '</b> ' + (tk ? 'Taskers must be verified before they can accept tasks.' : 'Verified customers get more responses.') + '</span><button class="btn btn-p btn-sm" data-go="profile-settings" data-stab="verify">' + (st === 'rejected' ? 'Try again' : 'Verify now') + '</button></div>';
}
function kycPanel() {
  var me = S.me || {}, st = me.kyc_status || 'none', k = S.kyc;
  var head = '<p class="muted" style="font-size:13.5px;margin-top:0">Verification keeps everyone on Royce safe. Your documents are stored privately. Only you and the Royce review team can see them. Never share your documents with anyone in a chat.</p>';
  if (st === 'approved') return head + '<div class="drop" style="margin-top:0">' + ic('cc-check') + '<div><b style="font-size:15px">You are verified</b><small>' + (k ? esc(idTypeName(k.id_type)) + ' ' + esc(maskId(k.id_number)) : '') + '</small></div></div>';
  if (st === 'pending') return head + '<div class="drop" style="margin-top:0">' + ic('clock') + '<div><b style="font-size:15px">Under review</b><small>' + (k ? 'Submitted ' + ago(k.created_at) + ' with ' + esc(idTypeName(k.id_type)) + ' ' + esc(maskId(k.id_number)) + '. ' : '') + 'We will notify you once it is checked.</small></div></div>';
  var rej = st === 'rejected' ? '<div class="note-b" style="background:var(--badbg,#FDE8E8);color:var(--bad,#C62828);border-radius:12px;padding:12px 14px;margin-bottom:14px;font-size:14px"><b>Not approved.</b> ' + esc((k && k.reject_reason) || 'Please check your details and try again.') + '</div>' : '';
  return head + rej + '<form id="kyc-form" novalidate><div class="fgrid"><div><label class="fl" for="kyc-type">ID type</label><div class="in"><select id="kyc-type">' + ID_TYPES.map(function (x) { return '<option value="' + x[0] + '">' + x[1] + '</option>'; }).join('') + '</select>' + ic('chev') + '</div></div><div><label class="fl" for="kyc-num">ID number</label><div class="in">' + ic('doc') + '<input id="kyc-num" maxlength="24" autocomplete="off" placeholder="e.g. 12345678901"></div></div><div><label class="fl" for="kyc-name">Full name on the ID</label><div class="in">' + ic('user') + '<input id="kyc-name" maxlength="100" value="' + esc(me.full_name || '') + '"></div></div><div><label class="fl" for="kyc-dob">Date of birth</label><div class="in">' + ic('cal') + '<input id="kyc-dob" type="date" max="' + new Date(Date.now() - 18 * 365.25 * 864e5).toISOString().slice(0, 10) + '"></div></div></div>' +
    '<span class="fl">Photo of the ID (front)</span><label class="up" for="kyc-id">' + ic('upload') + '<div id="kyc-id-l">Click to upload a clear photo</div><small>JPG, PNG or WebP, max 5MB</small></label><input id="kyc-id" type="file" accept="image/jpeg,image/png,image/webp" class="hide">' +
    '<span class="fl">Selfie holding the ID</span><label class="up" for="kyc-selfie">' + ic('cam') + '<div id="kyc-selfie-l">Click to upload a selfie</div><small>Your face and the ID must both be visible</small></label><input id="kyc-selfie" type="file" accept="image/jpeg,image/png,image/webp" class="hide">' +
    '<label style="display:flex;gap:10px;align-items:flex-start;margin:14px 0;font-size:13.5px"><input type="checkbox" id="kyc-ok" style="margin-top:3px"> <span>I confirm these documents are mine and the details are true. I agree that Royce can review them to keep the platform safe.</span></label><p class="err" id="kyc-err" role="alert"></p><button class="btn btn-p" id="kyc-btn" style="height:48px;border-radius:12px">Submit for verification</button></form>';
}
function feeBox(t) {
  return '<div style="background:var(--soft,#EEF2FA);border-radius:12px;padding:12px 14px;margin-bottom:12px;font-size:14px"><div style="display:flex;justify-content:space-between"><span class="muted">Task budget</span><b>' + money(t.price) + '</b></div><div style="display:flex;justify-content:space-between;margin-top:4px"><span class="muted">Royce fee (' + FEE_PCT + '%)</span><b>-' + money(feeOf(t.price)) + '</b></div><hr class="hr" style="margin:8px 0"><div style="display:flex;justify-content:space-between"><span>You earn</span><b style="font-size:17px">' + money(youEarn(t.price)) + '</b></div></div><p class="muted" style="font-size:12.5px;margin:0 0 10px">Royce takes ' + FEE_PCT + '% of every completed task. If you default (cancel after ' + GRACE_MIN + ' minutes or do not deliver) you can lose your funds for the task and your account can be suspended.</p>';
}
function profileSettings() {
  var t = S.setTab, tk = S.role === 'tasker', me = S.me || {}, pv = S.priv || {}, prefs = pv.notif_prefs || { push: true, email: true, sms: false, promo: false };
  function tb(k, l) { return '<button class="' + (t === k ? 'on' : '') + '" data-stab="' + k + '">' + l + '</button>'; }
  var av = me.avatar_url ? '<img src="' + esc(me.avatar_url) + '" alt="" style="width:84px;height:84px;border-radius:50%;object-fit:cover">' : '<span class="bigav" style="width:84px;height:84px;font-size:38px;background:var(--brand);color:var(--brand-fg)">' + esc((S.name || 'R').charAt(0).toUpperCase()) + '</span>';
  var c = '';
  if (t === 'profile') {
    c = '<form id="st-form" novalidate><div style="display:flex;gap:18px;align-items:center;flex-wrap:wrap;margin-bottom:8px">' + av + '<div><b style="font-size:18px">' + esc(me.full_name || '') + '</b><div class="muted" style="margin-bottom:8px">' + (tk ? 'Tasker' : 'Customer') + (me.created_at ? ' • Member since ' + since(me.created_at) : '') + '</div><label class="btn btn-o btn-sm" for="st-photo" style="cursor:pointer">' + ic('cam') + 'Change photo</label><input type="file" id="st-photo" accept="image/png,image/jpeg,image/webp" class="hide"></div></div>' +
      '<div class="fgrid"><div><label class="fl" for="st-name">Full name</label><div class="in">' + ic('user') + '<input id="st-name" maxlength="80" value="' + esc(me.full_name || '') + '"></div></div><div><label class="fl" for="st-email">Email address</label><div class="in">' + ic('mail') + '<input id="st-email" type="email" value="' + esc(pv.email || '') + '" readonly></div></div><div><label class="fl" for="st-phone">Phone number</label><div class="in">' + ic('phone') + '<input id="st-phone" type="tel" maxlength="30" value="' + esc(pv.phone || '') + '"></div></div><div><label class="fl" for="st-loc">Location</label><div class="in">' + ic('pin') + '<input id="st-loc" maxlength="100" value="' + esc(me.location || '') + '"></div></div><div><label class="fl" for="st-state">' + (tk ? 'Default state' : 'State') + '</label><div class="in">' + ic('pin') + '<select id="st-state">' + '<option value="">Select state</option>' + NG_STATES.map(function (x) { return '<option' + (x === (me.state || '') ? ' selected' : '') + '>' + x + '</option>'; }).join('') + '</select>' + '</div></div><div><label class="fl" for="st-city">City / town</label><div class="in">' + ic('pin') + '<input id="st-city" maxlength="60" value="' + esc(me.city || '') + '"></div></div></div>';
    if (tk) c += '<label class="fl" for="st-bio">Bio</label><textarea class="ta" id="st-bio" maxlength="300">' + esc(me.bio || '') + '</textarea><span class="fl">Skills</span><div class="skills" style="margin-top:0">' + (me.skills || []).map(function (s, i) { return '<span>' + esc(s) + ' <button type="button" data-rmskill="' + i + '" aria-label="Remove ' + esc(s) + '" style="border:0;background:none;color:inherit;padding:0 0 0 4px;font-weight:700">×</button></span>'; }).join('') + '</div><div style="display:flex;gap:10px;margin-top:10px"><div class="in" style="max-width:260px"><input id="st-skill" placeholder="Add a skill" aria-label="Add a skill" maxlength="30"></div><button type="button" class="btn btn-o btn-sm" data-addskill>Add</button></div>';
    c += '<p class="err" id="st-err" role="alert" style="margin-top:12px"></p><button class="btn btn-p" id="st-btn" style="height:48px;border-radius:12px;margin-top:6px">Save changes</button></form>';
  } else if (t === 'verify') {
    c = kycPanel();
  } else if (t === 'account') {
    c = '<form id="acc-form" novalidate>' + (tk ? sw('avail', me.available !== false, 'Available for tasks', 'Show that you are open to new tasks.') + '<label class="fl" for="st-bank">Payout account</label><div class="in"><input id="st-bank" maxlength="80" placeholder="Bank name and account number" value="' + esc(pv.payout_account || '') + '"></div>' : '<p class="muted">Payments are held by Royce and released when you confirm a task. Card payments are added with the payments update.</p>') + '<div class="fgrid"><div><label class="fl" for="st-cur">Currency</label><div class="in"><select id="st-cur"><option>Nigerian Naira (₦)</option></select>' + ic('chev') + '</div></div></div>' + (tk ? '<button class="btn btn-p" style="height:48px;border-radius:12px;margin-top:18px">Save account</button>' : '') + '</form>';
  } else if (t === 'notifs') {
    c = sw('push', prefs.push, 'Push notifications', 'Task updates and new messages.') + sw('email', prefs.email, 'Email updates', 'Receipts and weekly summaries.') + sw('sms', prefs.sms, 'SMS alerts', 'Time-sensitive alerts only.') + sw('promo', prefs.promo, 'Offers and tips', 'Occasional news from Royce.');
  } else {
    c = '<form id="pw-form" novalidate><label class="fl" for="pw-old">Current password</label><div class="in">' + ic('lock') + '<input id="pw-old" type="password" autocomplete="current-password"></div><div class="fgrid"><div><label class="fl" for="pw-new">New password</label><div class="in">' + ic('lock') + '<input id="pw-new" type="password" autocomplete="new-password"></div></div><div><label class="fl" for="pw-new2">Confirm new password</label><div class="in">' + ic('lock') + '<input id="pw-new2" type="password" autocomplete="new-password"></div></div></div><p class="err" id="pw-err" role="alert" style="margin-top:10px"></p><button class="btn btn-p" style="height:48px;border-radius:12px">Update password</button></form><div style="margin-top:22px;border:1px solid var(--warn);border-radius:14px;padding:16px"><b style="color:var(--warn)">Delete account</b><p class="muted" style="font-size:13px;margin:4px 0 12px">This removes your profile, tasks and messages. It cannot be undone.</p>' + (S.delAsk ? '<div style="display:flex;gap:10px;flex-wrap:wrap"><button class="btn btn-sm" style="background:var(--warn);color:#fff" data-del="yes">Yes, delete my account</button><button class="btn btn-o btn-sm" data-del="no">Keep my account</button></div>' : '<button class="btn btn-o btn-sm" style="color:var(--warn);border-color:var(--warn)" data-del="ask">Delete account</button>') + '</div>';
  }
  return shell('settings', '<div class="pg-h"><div><h1>' + (tk ? 'Profile Settings' : 'Settings') + '</h1><p class="muted">Manage your profile, payments and alerts.</p></div></div><div class="filters" style="margin-bottom:14px;overflow-x:auto;max-width:100%">' + tb('profile', 'Profile') + tb('verify', 'Verification' + (me.kyc_status === 'approved' ? ' \u2713' : '')) + tb('account', 'Account') + tb('notifs', 'Notifications') + tb('security', 'Security') + '</div><section class="panel" style="max-width:820px">' + c + '</section>');
}

/* ---------- help ---------- */
function help() {
  var body = '<div class="pg-h"><div><h1>Help &amp; Support</h1><p class="muted">Quick answers, or talk to our team.</p></div></div><div class="g3" style="margin-bottom:16px"><div class="cardx">' + ic('mail') + '<b style="display:block;margin-top:8px">Email</b><span class="muted">support@royce.app</span></div><div class="cardx">' + ic('phone') + '<b style="display:block;margin-top:8px">Phone</b><span class="muted">+234 800 000 0000 • 9 AM–6 PM</span></div><div class="cardx">' + ic('clock') + '<b style="display:block;margin-top:8px">Response time</b><span class="muted">Usually within one working day.</span></div></div>' +
    '<div class="cols" style="grid-template-columns:minmax(0,1.2fr) minmax(0,1fr)"><section class="panel"><div class="ph"><h3>Frequently asked questions</h3></div><label class="in" style="margin-bottom:14px">' + ic('search') + '<input id="faq-q" type="search" placeholder="Search help articles..." aria-label="Search help"></label><div class="faq" id="faq-res">' + faqHTML('') + '</div></section><section class="panel"><div class="ph"><h3>Contact support</h3></div>' + (S.ticket ? ticketDone() : contactForm('hp-form')) + '</section></div>';
  return shell('help', body);
}

var PAGES = { landing: landing, signup: signup, login: login, browse: browse, about: about, faqs: faqs, terms: terms, privacy: privacy, contact: contact, dashboard: dashboard, 'my-tasks': myTasks, applications: applications, tasker: tasker, 'new-tasks': newTasks, 'task-detail': taskDetail, progress: progress, completed: completed, reviews: reviews, messages: messages, notifications: notifications, 'profile-settings': profileSettings, help: help };
