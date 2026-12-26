/* Royce Marketplace: browse, product, cart, checkout, my orders, sell.
   Hooks used by app.js: SHOP.click(el), SHOP.submit(id, form), SHOP.input(el), SHOP.change(el), SHOP.load(route). */
var SHOP_CATS = ['Fashion', 'Electronics', 'Phones & Accessories', 'Home & Kitchen', 'Beauty & Health', 'Groceries', 'Baby & Kids', 'Sports & Fitness', 'Vehicles & Parts', 'Books & Stationery', 'Other'];
var SHOP = window.SHOP = {};
var SS = { list: [], sellers: {}, rates: {}, q: '', cat: 'All', scope: 'all', sort: 'new', price: 'any', cond: 'all', f: {}, loaded: false };
var SP = { l: null, seller: null, reviews: [], gi: 0, qty: 1, err: '' };           // product page
var SC = { rows: [], sellers: {}, co: null, err: '', fulfil: 'pickup', method: '', form: null };                            // cart + checkout
var SO = { buy: [], sell: [], events: [], oid: null, ask: '', err: '', rev: {}, dt: {}, dfee: 3000 };  // orders
var SL = { mine: [], tab: 'listings', edit: null, filter: 'todo', err: '' };      // seller hub
var OS = { awaiting_payment: ['Awaiting payment', 'warn'], processing: ['Processing', 'info'], shipped: ['On the way', 'info'], delivered: ['Delivered', 'info'], completed: ['Completed', 'ok'], cancelled: ['Cancelled', 'bad'], disputed: ['In dispute', 'warn'] };
var EV = { placed: 'Order placed', paid: 'Payment held in escrow', ship: 'Sent by the seller', deliver: 'Marked delivered', confirm: 'Buyer confirmed delivery', complete: 'Completed (paid on delivery)', delivery_task: 'Delivery task posted for a Royce tasker', cancel: 'Order cancelled', dispute: 'Buyer opened a dispute', admin_release: 'Royce released the payment to the seller', admin_refund: 'Royce refunded the buyer', admin_cancel: 'Royce cancelled the order' };

/* ---------- cart (kept on this device) ---------- */
var CART_MEM = null;
function cartGet() {
  if (CART_MEM) return CART_MEM;
  try { var c = JSON.parse(localStorage.getItem('royce-cart') || '[]'); CART_MEM = Array.isArray(c) ? c.filter(function (x) { return x && typeof x.id === 'string' && x.qty > 0; }) : []; } catch (e) { CART_MEM = []; }
  return CART_MEM;
}
function cartSet(c) { CART_MEM = c; try { localStorage.setItem('royce-cart', JSON.stringify(c)); } catch (e) {} updateCartBadges(); }
function cartN() { return cartGet().reduce(function (a, x) { return a + x.qty; }, 0); }
function cartAdd(id, q) {
  var c = cartGet().slice(), r = c.filter(function (x) { return x.id === id; })[0];
  if (r) r.qty = Math.min(99, r.qty + q); else c.push({ id: id, qty: q });
  cartSet(c);
}
function updateCartBadges() { document.querySelectorAll('[data-cartn]').forEach(function (e) { var n = cartN(); e.textContent = n; e.style.display = n ? '' : 'none'; }); }
function cartBtn() { var n = cartN(); return '<button class="cartb" aria-label="Cart" data-go="cart">' + ic('bag') + '<span data-cartn class="cnt" style="' + (n ? '' : 'display:none') + '">' + n + '</span></button>'; }

/* ---------- small helpers ---------- */
function shopFrame(active, body) { return S.session ? shell(active, body) : pubPage('shop', body); }
function sImg(l) { return (l.images && l.images[0]) || 'img/box.jpg'; }
function oPill(s) { var x = OS[s] || [s, '']; return '<span class="os ' + x[1] + '">' + x[0] + '</span>'; }
function payBadges(l) {
  return (l.allow_escrow ? '<span class="eb">' + ic('shield') + 'Escrow enabled</span>' : '') + (l.allow_cod ? '<span class="eb cod">Pay on delivery</span>' : '');
}
function placeOf(l) { return [l.city, l.state].filter(Boolean).join(', '); }
function rateOf(id) { var r = SS.rates[id]; return r ? { avg: r.sum / r.n, n: r.n } : { avg: 0, n: 0 }; }
function sellerName(id) { var p = SS.sellers[id] || SC.sellers[id] || (SP.seller && SP.seller.id === id ? SP.seller : null); return p ? (p.full_name || 'Seller') : 'Seller'; }
function vBadge(p) { return p && p.kyc_status === 'approved' ? '<span class="vb" title="Identity verified">' + ic('shieldf') + 'Verified</span>' : ''; }
function stateOpts(cur, first) { return '<option value="">' + first + '</option>' + NG_STATES.map(function (x) { return '<option' + (x === cur ? ' selected' : '') + '>' + x + '</option>'; }).join(''); }
function sErr(id, m) { var e = document.getElementById(id); if (e) e.textContent = m || ''; }
function eb(ok) { return ok ? '' : ''; }
function field(id, label, html, extra) { return '<div' + (extra ? ' style="' + extra + '"' : '') + '><label class="fl" for="' + id + '">' + label + '</label>' + html + '</div>'; }
function sIn(id, ph, v, attrs) { return '<div class="in"><input id="' + id + '" placeholder="' + esc(ph || '') + '" value="' + esc(v == null ? '' : v) + '" ' + (attrs || '') + '></div>'; }
function stepper(id, n, max) { return '<div class="qty"><button type="button" data-sh="' + id + ':-1" aria-label="Less">&minus;</button><b>' + n + '</b><button type="button" data-sh="' + id + ':1" aria-label="More"' + (n >= max ? ' disabled' : '') + '>+</button></div>'; }

/* ---------- data loading ---------- */
async function loadSellers(ids) {
  ids = ids.filter(function (x, i, a) { return x && a.indexOf(x) === i; });
  if (!ids.length) return {};
  var rows = await qq(sb.from('profiles').select('id,full_name,avatar_url,city,state,created_at,kyc_status').in('id', ids)), m = {};
  rows.forEach(function (p) { m[p.id] = p; });
  return m;
}
async function loadShop() {
  var rows = await qq(sb.from('listings').select('*').eq('status', 'active').order('created_at', { ascending: false }).limit(300));
  SS.list = rows; SS.sellers = await loadSellers(rows.map(function (l) { return l.seller_id; }));
  try {
    var rv = await qq(sb.from('order_reviews').select('seller_id,rating').in('seller_id', Object.keys(SS.sellers)));
    SS.rates = {}; rv.forEach(function (r) { var x = SS.rates[r.seller_id] || (SS.rates[r.seller_id] = { sum: 0, n: 0 }); x.sum += r.rating; x.n++; });
  } catch (e) { SS.rates = {}; }
  SS.loaded = true;
}
async function loadProduct() {
  SP.l = null; SP.err = '';
  if (!S.pid) return;
  var l = await qq(sb.from('listings').select('*').eq('id', S.pid).maybeSingle());
  if (!l) return;
  SP.l = l; if (SP.gi >= l.images.length) SP.gi = 0;
  var sm = await loadSellers([l.seller_id]); SP.seller = sm[l.seller_id] || { id: l.seller_id };
  var rv = await qq(sb.from('order_reviews').select('*').eq('seller_id', l.seller_id).order('created_at', { ascending: false }).limit(20));
  var bm = await loadSellers(rv.map(function (r) { return r.buyer_id; }));
  SP.reviews = rv.map(function (r) { return Object.assign({}, r, { who: (bm[r.buyer_id] || {}).full_name || 'Buyer' }); });
  SP.rating = { n: rv.length, avg: rv.length ? rv.reduce(function (a, r) { return a + r.rating; }, 0) / rv.length : 0 };
}
async function loadCart() {
  try { SO.dfee = +(await qq(sb.rpc('delivery_task_fee'))) || 3000; } catch (e) {}
  var c = cartGet(); SC.rows = []; SC.sellers = {};
  if (!c.length) return;
  var rows = await qq(sb.from('listings').select('*').in('id', c.map(function (x) { return x.id; })));
  SC.sellers = await loadSellers(rows.map(function (l) { return l.seller_id; }));
  SC.rows = c.map(function (x) { var l = rows.filter(function (r) { return r.id === x.id; })[0]; return { id: x.id, qty: x.qty, l: l && l.status === 'active' ? l : null }; });
}
async function attachItems(orders) {
  if (!orders.length) return orders;
  var items = await qq(sb.from('order_items').select('*').in('order_id', orders.map(function (o) { return o.id; })));
  orders.forEach(function (o) { o.items = items.filter(function (i) { return i.order_id === o.id; }); });
  return orders;
}
async function loadOrders() {
  SO.buy = await attachItems(await qq(sb.from('orders').select('*').eq('buyer_id', uid()).order('created_at', { ascending: false }).limit(100)));
  SC.sellers = Object.assign(SC.sellers, await loadSellers(SO.buy.map(function (o) { return o.seller_id; })));
  try { SO.dfee = +(await qq(sb.rpc('delivery_task_fee'))) || 3000; } catch (e) {}
  SO.dt = {};
  var tids = SO.buy.map(function (o) { return o.delivery_task_id; }).filter(Boolean);
  if (tids.length) { try { var tk = await qq(sb.from('tasks').select('id,status,tasker_id,budget').in('id', tids)); var tp = await loadSellers(tk.map(function (t) { return t.tasker_id; })); tk.forEach(function (t) { t.tasker = (tp[t.tasker_id] || {}).full_name || ''; SO.dt[t.id] = t; }); } catch (e) {} }
  await loadEvents();
}
async function loadEvents() {
  SO.events = []; if (!SO.oid) return;
  SO.events = await qq(sb.from('order_events').select('*').eq('order_id', SO.oid).order('created_at'));
  try { var rv = await qq(sb.from('order_reviews').select('*').eq('order_id', SO.oid).maybeSingle()); SO.rev[SO.oid] = rv || null; } catch (e) {}
}
async function loadSell() {
  SL.mine = await qq(sb.from('listings').select('*').eq('seller_id', uid()).neq('status', 'deleted').order('created_at', { ascending: false }));
  SO.sell = await attachItems(await qq(sb.from('orders').select('*').eq('seller_id', uid()).order('created_at', { ascending: false }).limit(200)));
  await loadEvents();
  if (SL.pending) { var pl = SL.mine.filter(function (r) { return r.id === SL.pending; })[0]; SL.pending = ''; if (pl) { SL.edit = Object.assign({}, pl, { images: (pl.images || []).slice() }); SL.tab = 'edit'; } }
}
SHOP.load = function (r) {
  if (r === 'shop') return loadShop();
  if (r === 'product') return loadProduct();
  if (r === 'cart' || r === 'checkout') return loadCart();
  if (r === 'my-orders') return loadOrders();
  if (r === 'sell') return loadSell();
  return Promise.resolve();
};

/* ---------- browse ---------- */
var PRICE_BANDS = { any: [0, 1e12, 'Any price'], u5: [0, 5000, 'Under ' + '₦5,000'], m20: [5000, 20000, '₦5,000 to ₦20,000'], m50: [20000, 50000, '₦20,000 to ₦50,000'], o50: [50000, 1e12, 'Over ₦50,000'] };
function shopFilter() {
  var q = SS.q.trim().toLowerCase(), me = S.me || {}, now = Date.now(), b = PRICE_BANDS[SS.price] || PRICE_BANDS.any;
  var r = SS.list.filter(function (l) {
    if (SS.cat !== 'All' && l.category !== SS.cat) return false;
    if (SS.scope === 'mine') { if (l.state !== me.state) return false; } else if (SS.scope !== 'all' && l.state !== SS.scope) return false;
    if (l.price < b[0] || l.price > b[1]) return false;
    if (SS.cond !== 'all' && l.condition !== SS.cond) return false;
    if (SS.f.escrow && !l.allow_escrow) return false;
    if (SS.f.cod && !l.allow_cod) return false;
    if (SS.f.stock && l.stock < 1) return false;
    if (SS.f.fresh && now - new Date(l.created_at).getTime() > 7 * 864e5) return false;
    return !q || (l.title + ' ' + l.category + ' ' + l.city + ' ' + l.state + ' ' + l.description).toLowerCase().indexOf(q) > -1;
  });
  if (SS.sort === 'low') r.sort(function (a, b2) { return a.price - b2.price; });
  else if (SS.sort === 'high') r.sort(function (a, b2) { return b2.price - a.price; });
  else r.sort(function (a, b2) { return new Date(b2.created_at) - new Date(a.created_at); });
  return r;
}
function pcard(l) {
  var sold = l.stock < 1;
  return '<button class="pc" data-sh="open:' + l.id + '"><span class="pci"><img loading="lazy" src="' + esc(sImg(l)) + '" alt="">' + (sold ? '<span class="sold">Sold out</span>' : '') + '</span><span class="pcb"><b class="pct">' + esc(l.title) + '</b><span class="pcp">' + money(l.price) + '</span><span class="pcl">' + ic('pin') + esc(placeOf(l) || 'Nigeria') + '</span><span class="pcbd">' + payBadges(l) + '</span></span></button>';
}
function shopResults() {
  var l = shopFilter();
  if (l.length) return '<div class="sg">' + l.map(pcard).join('') + '</div>';
  return '<p class="empty">' + (SS.list.length ? 'No items match your filters.' : 'No items for sale yet. Be the first to list something.') + '</p>' + (SS.scope !== 'all' || SS.cat !== 'All' ? '<p style="text-align:center"><button class="btn btn-o btn-sm" data-sh="clear">Clear filters</button></p>' : '');
}
function shopMeta() { var n = shopFilter().length; return n + (n === 1 ? ' item' : ' items') + (SS.scope === 'all' ? ' across Nigeria' : ' in ' + (SS.scope === 'mine' ? ((S.me || {}).state || '') : SS.scope)); }
function shopPage() {
  var me = S.me || {};
  function q(k, t) { return '<button class="chipb ' + (SS.f[k] ? 'on' : '') + '" data-sh="qf:' + k + '">' + t + '</button>'; }
  function so(v, t, cur) { return '<option value="' + esc(v) + '"' + (cur === v ? ' selected' : '') + '>' + esc(t) + '</option>'; }
  var where = (S.session && me.state ? so('mine', 'My state: ' + me.state, SS.scope) : '') + so('all', 'Nationwide', SS.scope) + '<optgroup label="Other states">' + NG_STATES.map(function (x) { return so(x, x, SS.scope); }).join('') + '</optgroup>';
  var cats = ['All'].concat(SHOP_CATS).map(function (c) { return '<button class="chipb ' + (SS.cat === c ? 'on' : '') + '" data-sh="cat:' + esc(c) + '">' + esc(c) + '</button>'; }).join('');
  var body = '<div class="pg-h"><div><h1>Marketplace</h1><p class="muted">Buy and sell from verified people across Nigeria. Look for the <b>Escrow enabled</b> badge: your money is held until the item arrives.</p></div><div style="display:flex;gap:10px;flex-wrap:wrap">' + (S.session ? '<button class="btn btn-o" data-go="cart">' + ic('bag') + 'Cart <span data-cartn class="cnt" style="position:static;margin-left:4px;' + (cartN() ? '' : 'display:none') + '">' + cartN() + '</span></button>' : '') + '<button class="btn btn-p" data-sh="newlisting">' + ic('plus') + 'Sell an item</button></div></div>' +
    '<div class="tools shopf"><label class="in">' + ic('search') + '<input id="sh-q" type="search" placeholder="Search items, places, categories..." value="' + esc(SS.q) + '" aria-label="Search items"></label>' +
    '<label class="in" style="flex:0 1 210px"><select id="sh-state" aria-label="Where">' + where + '</select>' + ic('chev') + '</label>' +
    '<label class="in" style="flex:0 1 190px"><select id="sh-price" aria-label="Price">' + Object.keys(PRICE_BANDS).map(function (k) { return so(k, PRICE_BANDS[k][2], SS.price); }).join('') + '</select>' + ic('chev') + '</label>' +
    '<label class="in" style="flex:0 1 190px"><select id="sh-sort" aria-label="Sort">' + so('new', 'Newest', SS.sort) + so('low', 'Price: low to high', SS.sort) + so('high', 'Price: high to low', SS.sort) + '</select>' + ic('chev') + '</label></div>' +
    '<div class="chips chs" style="margin-bottom:8px">' + cats + '</div>' +
    '<div class="chips chs">' + q('escrow', 'Escrow enabled') + q('cod', 'Pay on delivery') + q('stock', 'In stock') + q('fresh', 'Listed this week') + '<button class="chipb ' + (SS.cond === 'new' ? 'on' : '') + '" data-sh="cond:new">Brand new</button><button class="chipb ' + (SS.cond === 'used' ? 'on' : '') + '" data-sh="cond:used">Used</button></div>' +
    '<p class="muted" id="sh-meta" style="margin:12px 2px;font-size:13.5px">' + shopMeta() + '</p><div id="sh-res">' + shopResults() + '</div>';
  return shopFrame('shop', body);
}

/* ---------- product ---------- */
function productPage() {
  var l = SP.l;
  if (!l || (l.status !== 'active' && l.seller_id !== uid())) return shopFrame('shop', '<button class="back" data-go="shop">&larr; Marketplace</button><section class="panel"><p class="empty">This item is not available any more.</p></section>');
  var own = S.session && l.seller_id === uid(), sold = l.stock < 1, s = SP.seller || {}, r = SP.rating || { n: 0, avg: 0 };
  var thumbs = l.images.length > 1 ? '<div class="thumbs">' + l.images.map(function (u, i) { return '<button class="' + (i === SP.gi ? 'on' : '') + '" data-sh="thumb:' + i + '" aria-label="Picture ' + (i + 1) + '"><img src="' + esc(u) + '" alt=""></button>'; }).join('') + '</div>' : '';
  var how = (l.allow_escrow ? '<div class="shw esc"><b>' + ic('shield') + 'Escrow enabled</b><span>Pay now and Royce holds your money. The seller only gets it after you confirm the item arrived. If something is wrong, open a dispute.</span></div>' : '') + (l.allow_cod ? '<div class="shw"><b>Pay on delivery</b><span>Pay the seller when the item is handed to you.</span></div>' : '');
  var buy = own ? '<p class="muted">This is your listing.</p><button class="btn btn-o btn-block" data-sh="editlisting:' + l.id + '">Edit listing</button>'
    : sold ? '<p style="font-weight:700;color:var(--warn)">Sold out</p>'
    : '<div style="display:flex;gap:12px;align-items:center;margin-bottom:12px"><span class="muted">Quantity</span>' + stepper('pqty', SP.qty, l.stock) + '<span class="muted" style="font-size:13px">' + l.stock + ' available</span></div><div style="display:flex;gap:10px;flex-wrap:wrap"><button class="btn btn-p" style="flex:1" data-sh="buy">Buy now</button><button class="btn btn-o" style="flex:1" data-sh="add">Add to cart</button></div><button class="btn btn-o btn-block" style="margin-top:10px" data-sh="chat">' + ic('msg') + 'Message seller</button>';
  var rv = SP.reviews.length ? SP.reviews.map(function (x) { return '<div class="rvw"><b>' + esc(x.who) + '</b> ' + stars(x.rating) + '<span class="muted" style="font-size:12px"> ' + ago(x.created_at) + '</span>' + (x.comment ? '<p>' + esc(x.comment) + '</p>' : '') + '</div>'; }).join('') : '<p class="muted" style="font-size:14px">No reviews for this seller yet.</p>';
  var body = '<button class="back" data-go="shop">&larr; Marketplace</button><div class="pdp"><div><div class="pmain"><img src="' + esc(l.images[SP.gi] || sImg(l)) + '" alt="' + esc(l.title) + '"></div>' + thumbs + '</div>' +
    '<div class="panel"><div class="pcbd" style="margin-bottom:8px">' + payBadges(l) + '<span class="eb cod">' + (l.condition === 'used' ? 'Used' : 'Brand new') + '</span></div><h1 style="font-size:26px;font-weight:800;line-height:1.15;margin:0 0 6px">' + esc(l.title) + '</h1><div style="font-size:28px;font-weight:800;margin-bottom:4px">' + money(l.price) + '</div>' +
    '<p class="muted" style="font-size:13.5px;margin:0 0 14px">' + ic('pin') + esc(placeOf(l)) + ' &bull; Pick up, or a Royce tasker can deliver it (choose at checkout)' + '</p>' + how + '<div style="margin-top:14px">' + buy + '</div><p class="err" id="pd-err" role="alert"></p></div></div>' +
    '<div class="grid2" style="margin-top:16px"><section class="panel"><h3 style="font-size:18px;font-weight:800;margin:0 0 8px">Description</h3><p style="white-space:pre-wrap;overflow-wrap:anywhere;margin:0">' + esc(l.description || 'The seller has not added a description.') + '</p></section>' +
    '<section class="panel"><h3 style="font-size:18px;font-weight:800;margin:0 0 12px">Seller</h3><div style="display:flex;gap:12px;align-items:center;margin-bottom:10px">' + avatar(person(s), 52) + '<div><b>' + esc(s.full_name || 'Seller') + '</b> ' + vBadge(s) + '<div class="muted" style="font-size:13px">' + (r.n ? stars(Math.round(r.avg)) + ' ' + r.avg.toFixed(1) + ' (' + r.n + ')' : 'New seller') + (s.created_at ? ' &bull; Joined ' + since(s.created_at) : '') + '</div></div></div>' + rv + '</section></div>';
  return shopFrame('shop', body);
}

/* ---------- cart + checkout ---------- */
function cartGroups() {
  var g = {};
  SC.rows.forEach(function (x) { if (!x.l) return; (g[x.l.seller_id] = g[x.l.seller_id] || []).push(x); });
  return g;
}
function totals(items) {
  var sub = items.reduce(function (a, x) { return a + x.l.price * x.qty; }, 0), del = SC.fulfil === 'royce' ? SO.dfee : 0;
  return { sub: sub, del: del, total: sub + del };
}
function cartPage() {
  var g = cartGroups(), ids = Object.keys(g), gone = SC.rows.filter(function (x) { return !x.l; });
  var body = '<div class="pg-h"><div><h1>Your cart</h1><p class="muted">Items from different sellers are ordered separately.</p></div><button class="btn btn-o" data-go="shop">Keep shopping</button></div>';
  if (!SC.rows.length) body += '<section class="panel"><p class="empty">Your cart is empty.</p><p style="text-align:center"><button class="btn btn-p" data-go="shop">Browse the marketplace</button></p></section>';
  ids.forEach(function (sid) {
    var items = g[sid], t = totals(items);
    body += '<section class="panel" style="margin-bottom:14px"><h3 style="font-size:17px;font-weight:800;margin:0 0 10px">From ' + esc(sellerName(sid)) + '</h3>' + items.map(function (x) {
      return '<div class="crow"><img src="' + esc(sImg(x.l)) + '" alt=""><div style="flex:1;min-width:0"><b class="pct">' + esc(x.l.title) + '</b><div class="muted" style="font-size:13px">' + money(x.l.price) + ' each</div><div class="pcbd" style="margin-top:4px">' + payBadges(x.l) + '</div></div><div style="text-align:right">' + stepper('cq:' + x.id, x.qty, x.l.stock).replace(/data-sh="cq:([^:]+):/g, 'data-sh="cq:$1:') + '<div style="font-weight:800;margin-top:6px">' + money(x.l.price * x.qty) + '</div><button class="link" data-sh="cr:' + x.id + '" style="font-size:12.5px">Remove</button></div></div>';
    }).join('') + '<div class="tot big"><span>Items</span><b>' + money(t.sub) + '</b></div><p class="muted" style="font-size:13px;margin:4px 0 0">Choose pick-up or Royce tasker delivery at checkout.</p><button class="btn btn-p btn-block" style="margin-top:12px;height:48px;border-radius:12px" data-sh="checkout:' + sid + '">Checkout this order</button></section>';
  });
  if (gone.length) body += '<section class="panel"><p class="muted" style="margin:0 0 8px">Some items are no longer available:</p>' + gone.map(function (x) { return '<div class="crow"><div style="flex:1">An item that was removed or sold</div><button class="link" data-sh="cr:' + x.id + '">Remove</button></div>'; }).join('') + '</section>';
  return shopFrame('shop', body);
}
function checkoutPage() {
  var sid = SC.co, items = (cartGroups()[sid] || []);
  if (!items.length) return shopFrame('shop', '<button class="back" data-go="cart">&larr; Cart</button><section class="panel"><p class="empty">Nothing to check out here.</p></section>');
  var me = S.me || {}, pv = S.priv || {}, f = SC.form || {}, t0 = SC.fulfil;
  var escOK0 = items.every(function (x) { return x.l.allow_escrow; });
  if (SC.fulfil === 'royce' && S.role === 'tasker') SC.fulfil = 'pickup';
  var t = totals(items), royce = SC.fulfil === 'royce';
  var escOK = items.every(function (x) { return x.l.allow_escrow; }), codOK = items.every(function (x) { return x.l.allow_cod; });
  var pay = royce ? '<label class="radio"><input type="radio" id="co-m-escrow" name="co-m" value="escrow" checked><span><b>' + ic('shield') + 'Pay now through Royce</b><small>Royce holds your money and pays the seller once the delivery is confirmed.</small></span></label>' : (!escOK && !codOK) ? '<p class="err" style="min-height:0">These items have no payment option in common. Order them separately.</p>' :
    (escOK ? '<label class="radio"><input type="radio" id="co-m-escrow" name="co-m" value="escrow" ' + (royce || SC.method !== 'cod' || !codOK ? 'checked' : '') + '><span><b>' + ic('shield') + 'Pay now with escrow</b><small>Your money is held by Royce and only released to the seller after you confirm delivery.</small></span></label>' : '') +
    (codOK ? '<label class="radio"><input type="radio" id="co-m-cod" name="co-m" value="cod" ' + (royce ? 'disabled' : (!escOK || SC.method === 'cod' ? 'checked' : '')) + '><span><b>Pay on delivery</b><small>Pay the seller when the item is handed to you.</small></span></label>' : '');
  var body = '<button class="back" data-go="cart">&larr; Cart</button><div class="pg-h"><div><h1>Checkout</h1><p class="muted">Order from ' + esc(sellerName(sid)) + '</p></div></div><div class="cols"><form id="sh-checkout" class="panel" novalidate><h3 style="font-size:18px;font-weight:800;margin:0 0 12px">Delivery details</h3><div class="fgrid">' +
    field('co-name', 'Receiver name', sIn('co-name', 'Full name', f.name != null ? f.name : me.full_name, 'autocomplete="name" maxlength="80"')) + field('co-phone', 'Phone number', sIn('co-phone', '0801 234 5678', f.phone != null ? f.phone : pv.phone, 'type="tel" autocomplete="tel" maxlength="20"')) +
    field('co-state', 'State', '<div class="in"><select id="co-state">' + stateOpts(f.state != null ? f.state : (me.state || ''), 'Select state') + '</select></div>') + field('co-city', 'City or town', sIn('co-city', 'e.g. Ikeja', f.city != null ? f.city : me.city, 'maxlength="60"')) + '</div>' +
    field('co-addr', 'Full address', sIn('co-addr', 'House number, street, landmark', f.addr || '', 'maxlength="200"')) + field('co-note', 'Note to the seller (optional)', sIn('co-note', 'e.g. call before you arrive', f.note || '', 'maxlength="300"')) +
    '<h3 style="font-size:18px;font-weight:800;margin:18px 0 10px">How do you want to get it?</h3>' +
    '<label class="radio"><input type="radio" id="co-f-pickup" name="co-f" value="pickup" ' + (!royce ? 'checked' : '') + '><span><b>' + ic('pin') + 'I will pick it up or arrange it with the seller</b><small>No delivery charge. After you order, message the seller (or they message you) to agree where and when.</small></span></label>' +
    '<label class="radio"><input type="radio" id="co-f-royce" name="co-f" value="royce" ' + (royce ? 'checked' : '') + (S.role !== 'tasker' ? '' : ' disabled') + '><span><b>' + ic('truck') + 'Deliver it to me with a Royce tasker (+' + money(SO.dfee) + ')</b><small>' + (S.role === 'tasker' ? 'Use a customer account to order Royce delivery.' : 'We post a pick-up and delivery task. A tasker collects it from the seller and brings it to you, and you chat with them. You pay through Royce, which holds the money and pays the seller after delivery, so it works even if the seller only offers pay on delivery. Added to your total.') + '</small></span></label>' +
    '<h3 style="font-size:18px;font-weight:800;margin:18px 0 10px">How do you want to pay?</h3>' + pay + '<p class="err" id="co-err" role="alert"></p><button class="btn btn-p btn-block" id="co-btn" style="height:50px;border-radius:12px"' + (!escOK && !codOK ? ' disabled' : '') + '>Place order</button></form>' +
    '<aside class="panel"><h3 style="font-size:18px;font-weight:800;margin:0 0 10px">Order summary</h3>' + items.map(function (x) { return '<div class="crow"><img src="' + esc(sImg(x.l)) + '" alt=""><div style="flex:1;min-width:0"><b class="pct">' + esc(x.l.title) + '</b><div class="muted" style="font-size:13px">Qty ' + x.qty + '</div></div><b>' + money(x.l.price * x.qty) + '</b></div>'; }).join('') +
    '<div class="tot"><span>Items</span><b>' + money(t.sub) + '</b></div><div class="tot"><span>' + (royce ? 'Royce tasker delivery' : 'Pick-up / arranged with seller') + '</span><b>' + (t.del ? money(t.del) : 'Free') + '</b></div><div class="tot big"><span>Total</span><b>' + money(t.total) + '</b></div></aside></div>';
  return shopFrame('shop', body);
}

/* ---------- orders (buyer) ---------- */
function itemsHTML(o) { return (o.items || []).map(function (i) { return '<div class="crow"><img src="' + esc(i.image || 'img/box.jpg') + '" alt=""><div style="flex:1;min-width:0"><b class="pct">' + esc(i.title) + '</b><div class="muted" style="font-size:13px">' + money(i.price) + ' &times; ' + i.qty + '</div></div><b>' + money(i.price * i.qty) + '</b></div>'; }).join(''); }
function payNote(o) {
  if (o.payment_method === 'escrow') return { unpaid: 'Not paid yet', held: 'Paid. Royce is holding the money until delivery is confirmed.', released: 'Released to the seller', refunded: 'Refunded to the buyer' }[o.payment_status] || '';
  return { cod_due: 'Pay ' + money(o.total) + ' to the seller when it is handed over', cod_paid: 'Paid on delivery', unpaid: '' }[o.payment_status] || '';
}
function timeline() {
  return '<div class="otl">' + SO.events.map(function (e) { return '<div><b>' + esc(EV[e.kind] || e.kind) + '</b><span class="muted"> ' + ago(e.created_at) + '</span>' + (e.note && e.kind !== 'placed' && e.kind !== 'paid' ? '<div class="muted" style="font-size:13px">' + esc(e.note) + '</div>' : '') + '</div>'; }).join('') + '</div>';
}
function orderHead(o, whoLbl, whoName) {
  return '<div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-bottom:6px"><h2 style="font-size:22px;font-weight:800;margin:0">Order #' + o.id.slice(0, 8).toUpperCase() + '</h2>' + oPill(o.status) + (o.payment_method === 'escrow' ? '<span class="eb">' + ic('shield') + 'Escrow</span>' : '<span class="eb cod">Pay on delivery</span>') + '</div><p class="muted" style="margin:0 0 12px;font-size:13.5px">Placed ' + ago(o.created_at) + (whoName ? ' &bull; ' + whoLbl + ': ' + esc(whoName) : '') + '</p>';
}
function totalsHTML(o) { return '<div class="tot"><span>Items</span><b>' + money(o.subtotal) + '</b></div><div class="tot"><span>' + (o.fulfil === 'royce' ? 'Royce tasker delivery' : o.delivery_fee ? 'Delivery' : 'Pick-up / arranged with seller') + '</span><b>' + (o.fulfil === 'royce' ? money(o.task_fee) : o.delivery_fee ? money(o.delivery_fee) : 'Free') + '</b></div><div class="tot big"><span>Total</span><b>' + money(o.total) + '</b></div><p class="muted" style="font-size:13.5px;margin:8px 0 0">' + esc(payNote(o)) + '</p>'; }
var TSTAT = { open: 'Waiting for a tasker to accept', in_progress: 'Accepted', awaiting_confirmation: 'Delivered, waiting for your confirmation', completed: 'Completed', cancelled: 'Cancelled' };
function deliveryBox(o) {
  var t = o.delivery_task_id ? SO.dt[o.delivery_task_id] : null;
  if (o.fulfil === 'royce') {
    if (!t) return '<div class="shw"><b>' + ic('truck') + 'Royce delivery</b><span>' + (o.status === 'awaiting_payment' ? 'Pay to post your delivery task. A tasker will collect the item from the seller.' : 'Your delivery task will appear here.') + '</span></div>';
    return '<div class="shw esc"><b>' + ic('truck') + 'Royce delivery task</b><span>' + esc(TSTAT[t.status] || t.status) + (t.tasker ? ' &bull; Tasker: ' + esc(t.tasker) : '') + '. Price ' + money(t.budget) + ' (included in your total). Chat with your tasker from the task.</span><button class="btn btn-o btn-sm" style="margin-top:10px" data-sh="viewdel:' + t.id + '">View delivery task</button></div>';
  }
  return '<div class="shw"><b>' + ic('pin') + 'Pick-up or arranged with the seller</b><span>Message the seller to agree where and when you collect it, or how they send it.</span><button class="btn btn-o btn-sm" style="margin-top:10px" data-sh="ochat:' + o.id + '">' + ic('msg') + 'Message seller</button></div>';
}
function buyerOrderDetail(o) {
  var sid = o.seller_id, rv = SO.rev[o.id], act = '';
  if (o.status === 'awaiting_payment') act = '<div class="shw esc"><b>Pay ' + money(o.total) + ' into escrow</b><span>Test mode: no real card is charged. When Royce goes live this opens Paystack. The seller will only send the item after you pay.</span><button class="btn btn-p" style="margin-top:10px" data-sh="pay:' + o.id + '">Pay ' + money(o.total) + ' (test)</button></div>';
  if (o.status !== 'cancelled' && o.status !== 'completed') act += deliveryBox(o);
  if (o.status === 'shipped' || o.status === 'delivered') act += '<div class="shw"><b>Did it arrive?</b><span>' + (o.payment_method === 'escrow' ? 'Confirm only when you have the item. This releases your money to the seller.' : 'Confirm once you have the item and have paid the seller.') + '</span><div style="display:flex;gap:10px;flex-wrap:wrap;margin-top:10px"><button class="btn btn-p" data-sh="orcv:' + o.id + '">I received it</button>' + (o.payment_method === 'escrow' && o.payment_status === 'held' ? '<button class="btn btn-o" data-sh="dispute-ask">Report a problem</button>' : '') + '</div></div>';
  if (SO.ask === 'dispute') act += '<form id="sh-dispute" class="shw"><b>What went wrong?</b><textarea class="in" id="od-note" rows="3" maxlength="300" placeholder="Describe the problem"></textarea><p class="err" id="od-err"></p><div style="display:flex;gap:10px"><button class="btn btn-p">Open dispute</button><button type="button" class="btn btn-o" data-sh="ask-no">Cancel</button></div><span class="muted" style="font-size:12.5px">Your payment stays in escrow while Royce reviews.</span></form>';
  if (o.status === 'awaiting_payment' || o.status === 'processing') act += SO.ask === 'cancel' ? '<form id="sh-cancel" class="shw"><b>Cancel this order?</b><input class="in" id="oc-note" maxlength="200" placeholder="Reason (optional)"><p class="err" id="oc-err"></p><div style="display:flex;gap:10px"><button class="btn btn-p">Yes, cancel</button><button type="button" class="btn btn-o" data-sh="ask-no">Keep it</button></div>' + (o.payment_status === 'held' ? '<span class="muted" style="font-size:12.5px">Your money goes back to you.</span>' : '') + '</form>' : '<button class="link" data-sh="cancel-ask" style="margin-top:6px">Cancel this order</button>';
  if (o.status === 'completed') act += rv ? '<div class="shw"><b>Your review</b>' + stars(rv.rating) + (rv.comment ? '<span>' + esc(rv.comment) + '</span>' : '') + '</div>' : '<form id="sh-review" class="shw"><b>Rate the seller</b><select class="in" id="or-rate"><option value="5">5 stars: excellent</option><option value="4">4 stars: good</option><option value="3">3 stars: okay</option><option value="2">2 stars: poor</option><option value="1">1 star: bad</option></select><input class="in" id="or-note" maxlength="300" placeholder="Say a little about the item and the seller (optional)"><p class="err" id="or-err"></p><button class="btn btn-p">Submit review</button></form>';
  if (o.status === 'cancelled' && o.cancel_reason) act += '<p class="muted">Reason: ' + esc(o.cancel_reason) + '</p>';
  return '<button class="back" data-sh="ordback">&larr; My orders</button><section class="panel">' + orderHead(o, 'Seller', sellerName(sid)) + itemsHTML(o) + totalsHTML(o) +
    '<h3 style="font-size:16px;font-weight:800;margin:16px 0 6px">Delivery</h3><p style="margin:0;font-size:14px">' + esc(o.buyer_name) + ', ' + esc(o.buyer_phone) + '<br>' + esc(o.address) + ', ' + esc(o.city) + ', ' + esc(o.state) + '</p>' + (o.tracking_note ? '<p style="font-size:14px"><b>Seller note:</b> ' + esc(o.tracking_note) + '</p>' : '') +
    '<p class="err" id="od-top" role="alert">' + esc(SO.err) + '</p>' + act + '<h3 style="font-size:16px;font-weight:800;margin:16px 0 6px">Progress</h3>' + timeline() + '</section>';
}
function myOrdersPage() {
  var o = SO.oid ? SO.buy.filter(function (x) { return x.id === SO.oid; })[0] : null;
  if (o) return shell('orders', buyerOrderDetail(o));
  var rows = SO.buy.length ? SO.buy.map(function (x) {
    return '<button class="orow" data-sh="ord:' + x.id + '"><img src="' + esc((x.items[0] || {}).image || 'img/box.jpg') + '" alt=""><div style="flex:1;min-width:0;text-align:left"><b class="pct">' + esc((x.items[0] || {}).title || 'Order') + (x.items.length > 1 ? ' +' + (x.items.length - 1) + ' more' : '') + '</b><div class="muted" style="font-size:13px">' + esc(sellerName(x.seller_id)) + ' &bull; ' + ago(x.created_at) + '</div></div><div style="text-align:right"><b>' + money(x.total) + '</b><div style="margin-top:4px">' + oPill(x.status) + '</div></div></button>';
  }).join('') : '<p class="empty">You have not bought anything yet.</p><p style="text-align:center"><button class="btn btn-p" data-go="shop">Browse the marketplace</button></p>';
  return shell('orders', '<div class="pg-h"><div><h1>My orders</h1><p class="muted">Items you bought on Royce.</p></div><button class="btn btn-p" data-go="shop">Marketplace</button></div><section class="panel"><div class="rows">' + rows + '</div></section>');
}

/* ---------- sell ---------- */
function blankListing() { return { id: '', title: '', category: SHOP_CATS[0], condition: 'new', price: '', stock: 1, delivery_fee: 0, state: (S.me || {}).state || '', city: (S.me || {}).city || '', description: '', images: [], allow_escrow: true, allow_cod: false }; }
function readEdit() {
  var e = SL.edit; if (!e || !document.getElementById('sh-listing')) return;
  function v(id) { var x = document.getElementById(id); return x ? x.value : ''; }
  e.title = v('ls-title'); e.category = v('ls-cat') || e.category; e.price = v('ls-price'); e.stock = v('ls-stock'); e.state = v('ls-state'); e.city = v('ls-city'); e.description = v('ls-desc');
  var c = document.querySelector('input[name="ls-cond"]:checked'); if (c) e.condition = c.value;
  e.allow_escrow = !!(document.getElementById('ls-esc') || {}).checked; e.allow_cod = !!(document.getElementById('ls-cod') || {}).checked;
}
function listingForm() {
  var e = SL.edit;
  var imgs = e.images.map(function (u, i) { return '<div class="ith"><img src="' + esc(u) + '" alt=""><button type="button" data-sh="rmimg:' + i + '" aria-label="Remove picture">&times;</button></div>'; }).join('') + (e.images.length < 5 ? '<label class="iadd" for="sh-imgs">' + ic('cam') + '<span>Add</span></label>' : '');
  return '<button class="back" data-sh="stab:listings">&larr; My listings</button><form id="sh-listing" class="panel" novalidate><h2 style="font-size:22px;font-weight:800;margin:0 0 14px">' + (e.id ? 'Edit listing' : 'New listing') + '</h2>' +
    '<span class="fl">Pictures (1 to 5)</span><div class="ithw">' + imgs + '</div><input id="sh-imgs" type="file" accept="image/jpeg,image/png,image/webp" multiple class="hide">' +
    field('ls-title', 'Item name', sIn('ls-title', 'e.g. Nike Air Max, size 43', e.title, 'maxlength="120"')) +
    '<div class="fgrid">' + field('ls-cat', 'Category', '<div class="in"><select id="ls-cat">' + SHOP_CATS.map(function (c) { return '<option' + (c === e.category ? ' selected' : '') + '>' + esc(c) + '</option>'; }).join('') + '</select></div>') +
    '<div><span class="fl">Condition</span><div style="display:flex;gap:16px;padding:12px 0"><label><input type="radio" name="ls-cond" value="new" ' + (e.condition !== 'used' ? 'checked' : '') + '> Brand new</label><label><input type="radio" name="ls-cond" value="used" ' + (e.condition === 'used' ? 'checked' : '') + '> Used</label></div></div>' +
    field('ls-price', 'Price (₦)', sIn('ls-price', 'e.g. 15000', e.price, 'type="number" min="100" inputmode="numeric"')) + field('ls-stock', 'How many in stock', sIn('ls-stock', '1', e.stock, 'type="number" min="0" inputmode="numeric"')) +
    field('ls-state', 'State the item is in', '<div class="in"><select id="ls-state">' + stateOpts(e.state, 'Select state') + '</select></div>') + field('ls-city', 'City or town', sIn('ls-city', 'e.g. Yaba', e.city, 'maxlength="60"')) + '</div>' +
    '<label class="fl" for="ls-desc">Description</label><textarea class="in" id="ls-desc" rows="5" maxlength="4000" placeholder="Size, colour, what is included, any faults...">' + esc(e.description) + '</textarea>' +
    '<h3 style="font-size:16px;font-weight:800;margin:18px 0 8px">How do you want to get paid? (pick at least one)</h3>' +
    '<label class="radio"><input type="checkbox" id="ls-esc" ' + (e.allow_escrow ? 'checked' : '') + '><span><b>' + ic('shield') + 'Escrow (buyer pays before delivery)</b><small>Your listing gets the <b>Escrow enabled</b> badge. Buyers pay first, Royce holds the money, and you get paid when the buyer confirms delivery. Royce keeps a small fee.</small></span></label>' +
    '<label class="radio"><input type="checkbox" id="ls-cod" ' + (e.allow_cod ? 'checked' : '') + '><span><b>Pay on delivery</b><small>The buyer pays you directly when the item is handed over. No Royce fee on these orders.</small></span></label>' +
    '<label class="radio" style="margin-top:12px"><input type="checkbox" id="ls-ok"><span><small style="color:inherit">I confirm this item is mine to sell and is allowed on Royce. No weapons, drugs, counterfeit, stolen or illegal goods.</small></span></label>' +
    '<p class="err" id="ls-err" role="alert"></p><button class="btn btn-p" id="ls-btn" style="height:48px;border-radius:12px">' + (e.id ? 'Save changes' : 'Publish listing') + '</button></form>';
}
function myListingsTab() {
  if (!SL.mine.length) return '<p class="empty">You have no listings yet.</p><p style="text-align:center"><button class="btn btn-p" data-sh="newlisting">' + ic('plus') + 'List your first item</button></p>';
  return '<div class="rows">' + SL.mine.map(function (l) {
    var st = l.status === 'active' ? '<span class="os ok">Live</span>' : l.status === 'paused' ? '<span class="os warn">Paused</span>' : '<span class="os bad">Removed</span>';
    return '<div class="lrow"><img src="' + esc(sImg(l)) + '" alt=""><div style="min-width:0;text-align:left"><b class="pct">' + esc(l.title) + '</b><div class="muted" style="font-size:13px">' + money(l.price) + ' &bull; ' + l.stock + ' in stock</div><div class="pcbd" style="margin-top:4px">' + st + payBadges(l) + '</div>' + (l.status === 'removed' ? '<div class="err" style="margin:4px 0 0;min-height:0">Removed by Royce: ' + esc(l.removed_reason) + '</div>' : '') + '</div>' +
      (l.status === 'removed' ? '' : '<div class="lact"><button class="btn btn-o btn-sm" data-sh="editlisting:' + l.id + '">Edit</button><button class="btn btn-o btn-sm" data-sh="lstatus:' + l.id + ':' + (l.status === 'active' ? 'paused' : 'active') + '">' + (l.status === 'active' ? 'Pause' : 'Go live') + '</button><button class="btn btn-o btn-sm" data-sh="ldel:' + l.id + '">Delete</button></div>') + '</div>';
  }).join('') + '</div>';
}
function sellerOrderDetail(o) {
  var act = '';
  if (o.status === 'awaiting_payment') act += '<p class="muted">Waiting for the buyer to pay. Do not send the item yet.</p>';
  act += o.fulfil === 'royce' ? '<div class="shw esc"><b>' + ic('truck') + 'Royce tasker delivery</b><span>' + (o.status === 'awaiting_payment' ? 'Once the buyer pays, a Royce tasker is booked to collect this order from you.' : 'A Royce tasker will collect this order from you. Have it packed, check their name in the chat, then mark it sent when you hand it over.') + '</span></div>' : '<div class="shw"><b>' + ic('pin') + 'Pick-up or arranged with you</b><span>The buyer will collect it or contact you to arrange delivery.</span><button class="btn btn-o btn-sm" style="margin-top:10px" data-sh="ochat:' + o.id + '">' + ic('msg') + 'Message buyer</button></div>';
  if (o.status === 'processing') act += '<form id="sh-ship" class="shw"><b>' + (o.payment_method === 'escrow' ? 'Paid. Send the item' : 'Send the item') + '</b><input class="in" id="sp-note" maxlength="200" placeholder="Courier or rider and tracking details (optional)"><p class="err" id="sp-err"></p><button class="btn btn-p">Mark as sent</button></form>';
  if (o.status === 'shipped') act += '<div class="shw"><b>Handed over?</b><span>Mark it delivered when the buyer has the item.</span><div style="display:flex;gap:10px;flex-wrap:wrap;margin-top:10px"><button class="btn btn-p" data-sh="sdeliver:' + o.id + '">Mark delivered</button>' + (o.payment_method === 'cod' ? '<button class="btn btn-o" data-sh="scomplete:' + o.id + '">Delivered and paid</button>' : '') + '</div></div>';
  if (o.status === 'delivered' && o.payment_method === 'cod') act += '<div class="shw"><b>Did you get paid?</b><button class="btn btn-p" style="margin-top:8px" data-sh="scomplete:' + o.id + '">I received the money</button></div>';
  if (o.status === 'delivered' && o.payment_method === 'escrow') act += '<p class="muted">Waiting for the buyer to confirm. Your money is released when they do, or Royce steps in if there is a dispute.</p>';
  if (o.status === 'disputed') act += '<p class="muted" style="color:var(--warn)">The buyer opened a dispute. Royce is reviewing. The payment stays in escrow until a decision.</p>';
  if (o.status === 'awaiting_payment' || o.status === 'processing') act += SO.ask === 'cancel' ? '<form id="sh-cancel" class="shw"><b>Cancel this order?</b><input class="in" id="oc-note" maxlength="200" placeholder="Reason for the buyer (required)"><p class="err" id="oc-err"></p><div style="display:flex;gap:10px"><button class="btn btn-p">Yes, cancel</button><button type="button" class="btn btn-o" data-sh="ask-no">Keep it</button></div></form>' : '<button class="link" data-sh="cancel-ask" style="margin-top:6px">Cancel this order</button>';
  var net = o.payment_method === 'escrow' ? '<div class="tot"><span>Royce fee (' + o.fee_pct + '%)</span><b>-' + money(o.fee_amount) + '</b></div><div class="tot big"><span>You earn</span><b>' + money(o.seller_net) + '</b></div>' : '<div class="tot big"><span>You collect</span><b>' + money(o.total) + '</b></div>';
  return '<button class="back" data-sh="ordback">&larr; Orders</button><section class="panel">' + orderHead(o, 'Buyer', o.buyer_name) + itemsHTML(o) + totalsHTML(o) + net +
    '<h3 style="font-size:16px;font-weight:800;margin:16px 0 6px">Deliver to</h3><p style="margin:0;font-size:14px"><b>' + esc(o.buyer_name) + '</b> &bull; <a href="tel:' + esc(o.buyer_phone) + '">' + esc(o.buyer_phone) + '</a><br>' + esc(o.address) + ', ' + esc(o.city) + ', ' + esc(o.state) + '</p>' + (o.note ? '<p style="font-size:14px"><b>Buyer note:</b> ' + esc(o.note) + '</p>' : '') +
    '<p class="err" id="od-top" role="alert">' + esc(SO.err) + '</p>' + act + '<h3 style="font-size:16px;font-weight:800;margin:16px 0 6px">Progress</h3>' + timeline() + '</section>';
}
function sellerOrdersTab() {
  var list = SO.sell.filter(function (o) { return SL.filter === 'all' || ['processing', 'shipped', 'delivered', 'disputed'].indexOf(o.status) > -1 && !(o.status === 'delivered' && o.payment_method === 'escrow'); });
  var f = '<div class="chips" style="margin-bottom:10px"><button class="chipb ' + (SL.filter === 'todo' ? 'on' : '') + '" data-sh="sfilter:todo">Needs action</button><button class="chipb ' + (SL.filter === 'all' ? 'on' : '') + '" data-sh="sfilter:all">All orders</button></div>';
  return f + (list.length ? '<div class="rows">' + list.map(function (x) {
    return '<button class="orow" data-sh="sord:' + x.id + '"><img src="' + esc((x.items[0] || {}).image || 'img/box.jpg') + '" alt=""><div style="flex:1;min-width:0;text-align:left"><b class="pct">' + esc((x.items[0] || {}).title || 'Order') + (x.items.length > 1 ? ' +' + (x.items.length - 1) + ' more' : '') + '</b><div class="muted" style="font-size:13px">' + esc(x.buyer_name) + ' &bull; ' + ago(x.created_at) + '</div></div><div style="text-align:right"><b>' + money(x.total) + '</b><div style="margin-top:4px">' + oPill(x.status) + '</div></div></button>';
  }).join('') + '</div>' : '<p class="empty">' + (SL.filter === 'todo' ? 'Nothing needs your attention right now.' : 'No orders yet.') + '</p>');
}
function earningsTab() {
  var sum = function (f, k) { return SO.sell.filter(f).reduce(function (a, o) { return a + o[k]; }, 0); };
  var released = sum(function (o) { return o.payment_method === 'escrow' && o.payment_status === 'released'; }, 'seller_net');
  var held = sum(function (o) { return o.payment_status === 'held'; }, 'seller_net');
  var cod = sum(function (o) { return o.payment_status === 'cod_paid'; }, 'total');
  var codDue = sum(function (o) { return o.payment_status === 'cod_due' && o.status !== 'cancelled'; }, 'total');
  function st(l, v, sub) { return '<div class="stat"><span class="muted" style="font-size:13px">' + l + '</span><b>' + money(v) + '</b><small class="muted">' + sub + '</small></div>'; }
  return '<div class="sts">' + st('Released escrow earnings', released, 'After the Royce fee') + st('Waiting in escrow', held, 'Released when buyers confirm') + st('Collected on delivery', cod, 'Paid to you directly') + st('To collect on delivery', codDue, 'Orders still open') + '</div><p class="muted" style="font-size:13.5px;margin-top:14px">Bank payouts for released escrow earnings are coming soon. Until then, contact Royce support to withdraw.</p>';
}
function sellPage() {
  var body;
  if (SL.tab === 'edit' && SL.edit) body = listingForm();
  else if (SO.oid && SL.tab === 'orders' && SO.sell.filter(function (x) { return x.id === SO.oid; })[0]) body = sellerOrderDetail(SO.sell.filter(function (x) { return x.id === SO.oid; })[0]);
  else {
    var todo = SO.sell.filter(function (o) { return o.status === 'processing' || o.status === 'disputed'; }).length;
    function tb(k, l) { return '<button class="' + (SL.tab === k ? 'on' : '') + '" data-sh="stab:' + k + '">' + l + '</button>'; }
    body = '<div class="pg-h"><div><h1>Sell on Royce</h1><p class="muted">List items, get orders, and track your earnings.</p></div><button class="btn btn-p" data-sh="newlisting">' + ic('plus') + 'New listing</button></div><div class="tabs">' + tb('listings', 'My listings (' + SL.mine.length + ')') + tb('orders', 'Orders' + (todo ? ' (' + todo + ')' : '')) + tb('earnings', 'Earnings') + '</div><section class="panel">' + (SL.tab === 'orders' ? sellerOrdersTab() : SL.tab === 'earnings' ? earningsTab() : myListingsTab()) + '</section>';
  }
  return shell('sell', (SL.tab === 'edit' ? '' : kycBanner()) + body);
}

PAGES.ride = ridePage; PAGES.shop = shopPage; PAGES.product = productPage; PAGES.cart = cartPage; PAGES.checkout = checkoutPage; PAGES['my-orders'] = myOrdersPage; PAGES.sell = sellPage;

/* ---------- actions ---------- */
function rerender() { render(true); }
async function reload(r) { try { await SHOP.load(r || route()); } catch (e) { toast(msg(e)); } render(true); }
async function orderAct(id, action, note, okMsg) {
  SO.err = '';
  try { await qq(sb.rpc('order_action', { p_order: id, p_action: action, p_note: note || '' })); SO.ask = ''; await reload(); if (okMsg) toast(okMsg); }
  catch (e) { SO.err = msg(e); render(true); toast(msg(e)); }
}
SHOP.click = function (t) {
  var parts = String(t.dataset.sh).split(':'), a = parts[0], x = parts[1], y = parts[2];
  if (a === 'open') { S.pid = x; SP.gi = 0; SP.qty = 1; go('product'); return; }
  if (a === 'clear') { SS.cat = 'All'; SS.scope = 'all'; SS.f = {}; SS.price = 'any'; SS.cond = 'all'; SS.q = ''; render(true); return; }
  if (a === 'cat') { SS.cat = parts.slice(1).join(':'); render(true); return; }
  if (a === 'cond') { SS.cond = SS.cond === x ? 'all' : x; render(true); return; }
  if (a === 'qf') { SS.f[x] = !SS.f[x]; render(true); return; }
  if (a === 'thumb') { SP.gi = +x; render(true); return; }
  if (a === 'pqty') { SP.qty = Math.max(1, Math.min((SP.l || {}).stock || 1, SP.qty + (+x))); render(true); return; }
  if (a === 'add' || a === 'buy') {
    if (!SP.l) return; cartAdd(SP.l.id, SP.qty);
    if (a === 'buy') { if (!S.session) { toast('Log in to place your order.'); go('login'); return; } SC.co = SP.l.seller_id; SC.method = ''; SC.fulfil = 'pickup'; SC.form = null; go('checkout'); return; }
    toast('Added to cart'); render(true); return;
  }
  if (a === 'chat') {
    if (!S.session) { toast('Log in to message the seller.'); go('login'); return; }
    safe(async function () { var cid = await qq(sb.rpc('start_product_chat', { p_listing: SP.l.id })); await loadConvos(); S.convoId = cid; S.mOpen = true; go('messages'); });
    return;
  }
  if (a === 'cq') { var c = cartGet().map(function (r) { return r.id === x ? { id: r.id, qty: Math.max(1, Math.min(99, r.qty + (+y))) } : r; }); cartSet(c); var row = SC.rows.filter(function (r) { return r.id === x; })[0]; if (row) { row.qty = c.filter(function (r) { return r.id === x; })[0].qty; if (row.l && row.qty > row.l.stock) { row.qty = row.l.stock; cartSet(c.map(function (r) { return r.id === x ? { id: r.id, qty: row.qty } : r; })); } } render(true); return; }
  if (a === 'cr') { cartSet(cartGet().filter(function (r) { return r.id !== x; })); SC.rows = SC.rows.filter(function (r) { return r.id !== x; }); render(true); return; }
  if (a === 'checkout') { if (!S.session) { go('login'); return; } SC.co = x; SC.method = ''; SC.fulfil = 'pickup'; SC.form = null; go('checkout'); return; }
  if (a === 'ord') { SO.oid = x; SO.ask = ''; SO.err = ''; safe(async function () { await loadEvents(); render(true); }); return; }
  if (a === 'sord') { SO.oid = x; SO.ask = ''; SO.err = ''; SL.tab = 'orders'; safe(async function () { await loadEvents(); render(true); }); return; }
  if (a === 'ordback') { SO.oid = null; SO.ask = ''; SO.err = ''; render(true); return; }
  if (a === 'cancel-ask') { SO.ask = 'cancel'; render(true); return; }
  if (a === 'dispute-ask') { SO.ask = 'dispute'; render(true); return; }
  if (a === 'ask-no') { SO.ask = ''; render(true); return; }
  if (a === 'pay') { t.disabled = true; t.textContent = 'Processing...'; safe(async function () { try { await qq(sb.rpc('pay_order', { p_order: x })); await reload(); toast('Payment received and held in escrow'); } catch (e) { SO.err = msg(e); render(true); toast(msg(e)); } }); return; }
  if (a === 'orcv') { t.disabled = true; orderAct(x, 'confirm', '', 'Thanks for confirming'); return; }
  if (a === 'sdeliver') { t.disabled = true; orderAct(x, 'deliver', '', 'Marked as delivered'); return; }
  if (a === 'scomplete') { t.disabled = true; orderAct(x, 'complete', '', 'Order completed'); return; }
  if (a === 'ochat') { safe(async function () { var cid = await qq(sb.rpc('start_order_chat', { p_order: x })); await loadConvos(); S.convoId = cid; S.mOpen = true; go('messages'); }); return; }
  if (a === 'viewdel') { S.pickId = x; go('applications'); return; }
  if (a === 'sfilter') { SL.filter = x; render(true); return; }
  if (a === 'stab') { readEdit(); SL.tab = x; SL.edit = null; SO.oid = null; render(true); return; }
  if (a === 'newlisting') { SL.edit = blankListing(); SL.tab = 'edit'; if (route() !== 'sell') go('sell'); else render(true); return; }
  if (a === 'editlisting') { if (route() !== 'sell') { SL.pending = x; go('sell'); return; } var l = SL.mine.filter(function (r) { return r.id === x; })[0]; if (!l) { safe(async function () { await loadSell(); var l2 = SL.mine.filter(function (r) { return r.id === x; })[0]; if (l2) { SL.edit = Object.assign({}, l2); SL.tab = 'edit'; } render(true); }); return; } SL.edit = Object.assign({}, l, { images: (l.images || []).slice() }); SL.tab = 'edit'; render(true); return; }
  if (a === 'rmimg') { readEdit(); SL.edit.images.splice(+x, 1); render(true); return; }
  if (a === 'lstatus') { safe(async function () { await qq(sb.rpc('set_listing_status', { p_id: x, p_status: y })); await reload(); toast(y === 'paused' ? 'Listing paused' : 'Listing is live'); }); return; }
  if (a === 'ldel') { if (!t.dataset.armed) { t.dataset.armed = '1'; t.textContent = 'Tap again'; setTimeout(function () { if (t.isConnected) { delete t.dataset.armed; t.textContent = 'Delete'; } }, 4000); return; } safe(async function () { await qq(sb.rpc('set_listing_status', { p_id: x, p_status: 'deleted' })); await reload(); toast('Listing deleted'); }); return; }
};
SHOP.input = function (t) {
  if (t.id === 'sh-q') { SS.q = t.value; var r = document.getElementById('sh-res'); if (r) { r.innerHTML = shopResults(); var m = document.getElementById('sh-meta'); if (m) m.textContent = shopMeta(); } }
};
SHOP.change = function (t) {
  if (t.id === 'co-f-pickup' || t.id === 'co-f-royce' || t.id === 'co-m-escrow' || t.id === 'co-m-cod') {
    SC.form = { name: val('co-name'), phone: val('co-phone'), state: val('co-state'), city: val('co-city'), addr: val('co-addr'), note: val('co-note') };
    if (t.id === 'co-f-royce') SC.fulfil = 'royce'; else if (t.id === 'co-f-pickup') SC.fulfil = 'pickup'; else SC.method = t.value;
    render(true); return true;
  }
  if (t.id === 'sh-state') { SS.scope = t.value; render(true); return true; }
  if (t.id === 'sh-price') { SS.price = t.value; render(true); return true; }
  if (t.id === 'sh-sort') { SS.sort = t.value; render(true); return true; }
  if (t.id === 'sh-imgs') {
    readEdit(); var e = SL.edit, files = Array.prototype.slice.call(t.files || []);
    if (!e || !files.length) return true;
    var room = 5 - e.images.length; if (files.length > room) { toast('You can add ' + room + ' more picture' + (room === 1 ? '' : 's') + '.'); files = files.slice(0, room); }
    toast('Uploading...');
    safe(async function () {
      for (var i = 0; i < files.length; i++) {
        var f = files[i];
        if (!/^image\/(jpeg|png|webp)$/.test(f.type)) { toast('Use JPG, PNG or WebP pictures.'); continue; }
        try { e.images.push(await uploadFile('listings', f)); } catch (er) { toast(msg(er)); }
      }
      render(true);
    });
    return true;
  }
  return false;
};
SHOP.submit = async function (id, f) {
  if (id === 'sh-checkout') {
    var fu = (document.querySelector('input[name="co-f"]:checked') || {}).value || 'pickup';
    var g = document.querySelector('input[name="co-m"]:checked'), items = cartGroups()[SC.co] || [];
    var name = val('co-name'), phone = val('co-phone'), st = val('co-state'), city = val('co-city'), addr = val('co-addr'), note = val('co-note');
    if (!g) return sErr('co-err', 'Choose how you want to pay.');
    if (name.length < 2) return sErr('co-err', 'Enter the receiver name.');
    if (phone.replace(/\D/g, '').length < 10) return sErr('co-err', 'Enter a valid phone number.');
    if (!st) return sErr('co-err', 'Choose the delivery state.');
    if (city.length < 2) return sErr('co-err', 'Enter the city or town.');
    if (addr.length < 5) return sErr('co-err', 'Enter the full delivery address.');
    sErr('co-err', ''); busy('co-btn', true, 'Placing order...');
    try {
      var oid = await qq(sb.rpc('place_order', { p_items: items.map(function (x) { return { id: x.id, qty: x.qty }; }), p_method: g.value, p_name: name, p_phone: phone, p_address: addr, p_state: st, p_city: city, p_note: note, p_fulfil: fu }));
      var ids = items.map(function (x) { return x.id; }); cartSet(cartGet().filter(function (r) { return ids.indexOf(r.id) < 0; }));
      SO.oid = oid; SO.ask = ''; SO.err = ''; await loadNotifs().catch(function () {}); toast(g.value === 'escrow' ? 'Order placed. Complete your payment.' : 'Order placed'); go('my-orders');
    } catch (e) { busy('co-btn', false); sErr('co-err', msg(e)); }
    return;
  }
  if (id === 'sh-listing') {
    readEdit(); var e = SL.edit;
    if (e.title.trim().length < 3) return sErr('ls-err', 'Give the item a name.');
    if (!e.images.length) return sErr('ls-err', 'Add at least one picture.');
    if (!(+e.price >= 100)) return sErr('ls-err', 'The price must be at least ₦100.');
    if (!(+e.stock >= 0) || e.stock === '') return sErr('ls-err', 'Enter how many you have in stock.');
    if (!e.state || e.city.trim().length < 2) return sErr('ls-err', 'Choose the state and city.');
    if (!e.allow_escrow && !e.allow_cod) return sErr('ls-err', 'Choose at least one way to get paid.');
    if (!document.getElementById('ls-ok').checked) return sErr('ls-err', 'Tick the box to confirm the item is allowed.');
    sErr('ls-err', ''); busy('ls-btn', true, 'Saving...');
    try {
      await qq(sb.rpc('upsert_listing', { p: { id: e.id || null, title: e.title.trim(), description: e.description, category: e.category, price: +e.price, stock: +e.stock, condition: e.condition, images: e.images, state: e.state, city: e.city.trim(), delivery_fee: 0, allow_escrow: !!e.allow_escrow, allow_cod: !!e.allow_cod } }));
      SL.edit = null; SL.tab = 'listings'; await loadSell(); toast(e.id ? 'Listing saved' : 'Listing published'); render(true);
    } catch (er) { busy('ls-btn', false); sErr('ls-err', msg(er)); }
    return;
  }
  if (id === 'sh-ship') { orderAct(SO.oid, 'ship', val('sp-note'), 'Marked as sent'); return; }
  if (id === 'sh-cancel') {
    var n = val('oc-note'); var mine = SO.sell.some(function (o) { return o.id === SO.oid; });
    if (mine && n.length < 3) return sErr('oc-err', 'Tell the buyer why.');
    orderAct(SO.oid, 'cancel', n, 'Order cancelled'); return;
  }
  if (id === 'sh-dispute') { var d = val('od-note'); if (d.length < 5) return sErr('od-err', 'Describe what went wrong.'); orderAct(SO.oid, 'dispute', d, 'Dispute opened. Royce will review it.'); return; }
  if (id === 'sh-review') {
    try { await qq(sb.rpc('submit_order_review', { p_order: SO.oid, p_rating: +val('or-rate'), p_comment: val('or-note') })); await loadEvents(); toast('Thanks for your review'); render(true); }
    catch (e) { sErr('or-err', msg(e)); }
  }
};
