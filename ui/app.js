'use strict';

const RESOURCE = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'Unique_Clothe';
const CHUNK = 36;
const PAY_TIMEOUT = 12000;

const DOCK_ORDER = ['tshirt', 'torso', 'pants', 'shoes', 'mask', 'bproof', 'chain', 'helmet', 'glasses', 'watches', 'bracelets', 'bag', 'ears', 'arms'];

const $ = (id) => document.getElementById(id);
const el = {
  app: $('app'), tabs: $('tabs'), grid: $('grid'), empty: $('empty'), emptyText: $('emptyText'), search: $('search'),
  subtitle: $('subtitle'), pickName: $('pickName'), pickPrice: $('pickPrice'), btnAdd: $('btnAdd'), btnAddText: $('btnAddText'),
  variants: $('variants'), vgrid: $('vgrid'), vcount: $('variantCount'), cartPill: $('btnCart'), badge: $('cartBadge'),
  mini: $('miniTotal'), drawer: $('drawer'), scrim: $('scrim'), cartList: $('cartList'), cartTotal: $('cartTotal'),
  btnTry: $('btnTry'), btnPay: $('btnPay'), btnPayText: $('btnPayText'), btnClear: $('btnClear'), dock: $('dock'),
  layoutPop: $('layoutPop'), btnLayout: $('btnLayout'), toasts: $('toasts'),
};

const S = {
  categories: [], current: null, pending: null, imageServer: 'items',
  items: [], view: [], rendered: 0, sort: 'id', query: '',
  group: null, variant: null, variantList: [],
  picked: {},
  cart: [], payPending: false, payTimer: null,
  off: {},
  cols: 3,
  mode: 'shop', ui: {}, types: {}, digits: 'latn', dir: 'ltr', worn: {},
};

function post(endpoint, body) {
  return fetch(`https://${RESOURCE}/${endpoint}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body === undefined ? {} : body),
  }).catch(() => {});
}
const money = (n) => '$' + Math.round(Number(n) || 0).toLocaleString('en-US');
const num = (n) => (S.digits === 'arab' ? String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]) : String(n));
const t = (key, ...args) => {
  const s = S.ui[key] !== undefined ? String(S.ui[key]) : key;
  return s.replace(/%s/g, () => (args.length ? args.shift() : ''));
};

function applyLocale(loc) {
  if (!loc) return;
  S.ui = loc.ui || {}; S.types = loc.types || {}; S.digits = loc.digits || 'latn'; S.dir = loc.dir === 'rtl' ? 'rtl' : 'ltr';
  document.documentElement.lang = loc.lang || 'en';
  document.documentElement.dir = S.dir;
  document.querySelectorAll('[data-i18n]').forEach((n) => { n.textContent = t(n.dataset.i18n); });
  document.querySelectorAll('[data-i18n-aria]').forEach((n) => { n.setAttribute('aria-label', t(n.dataset.i18nAria)); });
  document.querySelectorAll('[data-i18n-placeholder]').forEach((n) => { n.setAttribute('placeholder', t(n.dataset.i18nPlaceholder)); });
  document.querySelectorAll('#colsSeg button').forEach((b) => { b.textContent = num(b.dataset.cols); });
}
function norm(s) {
  return String(s || '').toLowerCase()
    .replace(/[۰-۹]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d)).replace(/[٠-٩]/g, (d) => '٠١٢٣٤٥٦٧٨٩'.indexOf(d))
    .replace(/ي/g, 'ی').replace(/ك/g, 'ک').replace(/\u200c/g, ' ').replace(/\s+/g, ' ').trim();
}
function svg(id, cls) {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  s.setAttribute('class', 'ico' + (cls ? ' ' + cls : ''));
  const u = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  u.setAttribute('href', '#' + id);
  s.appendChild(u);
  return s;
}
function node(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text !== undefined) n.textContent = text;
  return n;
}

function cardEl(role) {
  const c = node('div', 'card');
  c.setAttribute('role', role); c.tabIndex = 0;
  c.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); c.click(); } });
  return c;
}
function iconUrl(cat) { return `url(/ui/icons/${cat}.svg)`; }
function imgUrl(entry, cat) { return entry.img || `${S.imageServer}/clothes/${cat}/${entry.name}.png`; }

function thumb(entry, cat) {
  const box = node('div', 'thumb');
  const img = new Image();
  img.alt = '';
  img.decoding = 'async';
  img.loading = 'lazy';
  img.onload = () => { img.classList.add('ready'); box.classList.add('loaded'); };
  img.onerror = () => {
    img.remove();
    box.classList.add('loaded', 'fallback');
    const ph = node('span', 'ph');
    ph.style.setProperty('--icon', iconUrl(cat));
    box.appendChild(ph);
  };
  img.src = imgUrl(entry, cat);
  box.appendChild(img);
  return box;
}

function ripple(e) {
  const b = e.currentTarget, r = b.getBoundingClientRect(), d = Math.max(r.width, r.height);
  const s = node('span', 'rip');
  s.style.cssText = `width:${d}px;height:${d}px;left:${e.clientX - r.left - d / 2}px;top:${e.clientY - r.top - d / 2}px`;
  b.appendChild(s);
  setTimeout(() => s.remove(), 650);
}
document.querySelectorAll('.btn').forEach((b) => b.addEventListener('pointerdown', ripple));

function toast(message, type) {
  type = type || 'info';
  const toastEl = node('div', 'toast glass ' + type);
  toastEl.appendChild(svg(type === 'success' ? 'i-check' : type === 'error' ? 'i-alert' : 'i-info'));
  toastEl.appendChild(node('span', '', message));
  el.toasts.appendChild(toastEl);
  while (el.toasts.children.length > 3) el.toasts.firstChild.remove();
  setTimeout(() => { toastEl.classList.add('out'); setTimeout(() => toastEl.remove(), 320); }, 3200);
}

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.worn) { S.worn = d.worn; markWorn(); syncAddButton(); }
  if (d.display) {
    if (d.imageServer) S.imageServer = d.imageServer;
    applyLocale(d.locale);
    S.mode = d.mode === 'wardrobe' ? 'wardrobe' : 'shop';
    S.worn = d.worn || {};
    openShop(d.category || []);
  }
  if (d.hide) hideShop();
  if (d.loadClothe) onItems(d.loadClothe.type, d.loadClothe.data || []);
  if (d.loadColor) onColors(d.loadColor);
  if (d.notification) onNotification(d.notification, d.purchasedItems);
});

function onNotification(n, purchased) {
  toast(n.message || '', n.type === 'success' ? 'success' : n.type === 'error' ? 'error' : 'info');

  if (purchased && typeof purchased === 'object') {
    S.cart = S.cart.filter((c) => !purchased[c.name]);
    renderCart();
    syncAddButton();
    if (!S.cart.length) closeDrawer();
  }
  if (S.payPending) endPay();
}

function openShop(cats) {
  S.categories = cats;
  Object.assign(S, { current: null, pending: null, items: [], view: [], rendered: 0, group: null, variant: null, variantList: [], picked: {}, cart: [], off: {}, query: '' });
  el.search.value = '';
  endPay();
  closeDrawer();
  closePop();
  el.app.classList.remove('hidden');
  el.app.classList.toggle('mode-wardrobe', S.mode === 'wardrobe');
  $('title').textContent = t(S.mode === 'wardrobe' ? 'wardrobe_title' : 'title');
  el.btnAdd.querySelector('use').setAttribute('href', S.mode === 'wardrobe' ? '#i-hanger' : '#i-cart');
  buildTabs();
  buildDock();
  clearGrid(t('pick_category_hint'));
  el.subtitle.textContent = t('pick_category');
  clearPick();
  hideVariants();
  renderCart();
  const first = el.tabs.querySelector('.tab');
  if (first) first.focus({ preventScroll: true });
}
function hideShop() { el.app.classList.add('hidden'); }
function closeShop() { hideShop(); post('close'); }

function buildTabs() {
  el.tabs.textContent = '';
  S.categories.forEach((c, i) => {
    const b = node('button', 'tab');
    b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', 'false');
    b.dataset.name = c.name; b.style.setProperty('--i', i);
    const ic = node('span', 'cat-ico'); ic.style.setProperty('--icon', iconUrl(c.name));
    b.append(ic, node('span', '', c.label || S.types[c.name] || c.name));
    b.addEventListener('click', () => selectCategory(c.name, b));
    el.tabs.appendChild(b);
  });
}
el.tabs.addEventListener('keydown', (e) => {
  if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
  const list = [...el.tabs.querySelectorAll('.tab')], i = list.indexOf(document.activeElement);
  if (i < 0) return;
  e.preventDefault(); e.stopPropagation();
  const n = list[(i + ((e.key === 'ArrowLeft') === (S.dir === 'rtl') ? 1 : -1) + list.length) % list.length];
  n.focus();
});
el.tabs.addEventListener('wheel', (e) => { if (Math.abs(e.deltaY) > Math.abs(e.deltaX)) { el.tabs.scrollLeft += (S.dir === 'rtl' ? -1 : 1) * e.deltaY; e.preventDefault(); } }, { passive: false });

function selectCategory(name, btn) {
  if (S.pending === name || (S.current === name && !S.pending)) return;
  el.tabs.querySelectorAll('.tab').forEach((t) => t.setAttribute('aria-selected', String(t === btn)));
  btn.scrollIntoView({ inline: 'center', block: 'nearest', behavior: 'smooth' });
  S.pending = name; S.current = name;
  S.group = null; S.variant = null;
  el.search.value = ''; S.query = '';
  hideVariants(); clearPick();
  el.subtitle.textContent = S.types[name] || name;
  showSkeleton();
  post('loadClothe', { name });
}

function clearGrid(text) {
  el.grid.textContent = '';
  el.empty.classList.toggle('off', !text);
  if (text) el.emptyText.textContent = text;
}
function showSkeleton() {
  el.grid.textContent = '';
  el.empty.classList.add('off');
  for (let i = 0; i < 9; i++) el.grid.appendChild(node('div', 'skel'));
}

function onItems(type, list) {
  if (type !== S.pending) return;
  S.pending = null;
  S.items = list;
  applyView(true);
  const saved = S.picked[type];
  if (saved != null) {
    const g = list.find((x) => x.id === saved);
    if (g) { ensureRendered(g.id); selectGroup(g, true); }
  }
}

function applyView(resetScroll) {
  const q = norm(S.query);
  let v = S.items;
  if (q) v = v.filter((g) => norm(g.label).includes(q) || String(g.id) === q);
  if (S.sort === 'asc') v = v.slice().sort((a, b) => a.price - b.price || a.id - b.id);
  else if (S.sort === 'desc') v = v.slice().sort((a, b) => b.price - a.price || a.id - b.id);
  S.view = v; S.rendered = 0;
  el.grid.textContent = '';
  if (resetScroll) el.grid.scrollTop = 0;
  if (!v.length) { clearGrid(q ? t('no_results') : t('empty_category')); return; }
  el.empty.classList.add('off');
  renderChunk();
}

let sentinelObs = null;
function renderChunk() {
  const old = el.grid.querySelector('.sentinel'); if (old) old.remove();
  const end = Math.min(S.view.length, S.rendered + CHUNK);
  const frag = document.createDocumentFragment();
  for (let i = S.rendered; i < end; i++) {
    const g = S.view[i];
    const c = cardEl('button');
    c.dataset.id = g.id; c.style.setProperty('--i', Math.min(i - S.rendered, 20));
    c.setAttribute('aria-label', `${g.label}, ${money(g.price)}`);
    c.appendChild(thumb(g, S.current));
    if (g.variants > 1) c.appendChild(node('span', 'cols', t('n_colors', num(g.variants))));
    const m = node('div', 'meta'); m.append(node('span', 'nm', g.label), node('span', 'pr', money(g.price)));
    c.appendChild(m);
    if (S.group && S.group.id === g.id) c.classList.add('picked');
    c.addEventListener('click', () => selectGroup(g));
    c.classList.toggle('worn', S.mode === 'wardrobe' && (g.members || [g.name]).some((n) => S.worn[n]));
    frag.appendChild(c);
  }
  S.rendered = end;
  el.grid.appendChild(frag);
  if (end < S.view.length) {
    const s = node('div', 'sentinel'); el.grid.appendChild(s);
    if (sentinelObs) sentinelObs.disconnect();
    sentinelObs = new IntersectionObserver((en) => { if (en[0].isIntersecting) renderChunk(); }, { root: el.grid, rootMargin: '300px' });
    sentinelObs.observe(s);
  }
}
function ensureRendered(id) {
  const idx = S.view.findIndex((g) => g.id === id);
  while (idx >= S.rendered && S.rendered < S.view.length) renderChunk();
}

function selectGroup(g, scroll) {
  S.group = g; S.variant = g; S.variantList = [];
  S.picked[S.current] = g.id;
  el.grid.querySelectorAll('.card.picked').forEach((c) => c.classList.remove('picked'));
  const card = el.grid.querySelector(`.card[data-id="${g.id}"]`);
  if (card) { card.classList.add('picked'); if (scroll) card.scrollIntoView({ block: 'center' }); }
  updatePick();
  markOn(S.current);
  post('preview', { num: g.num });
  post('loadColor', g.id);
}

function onColors(list) {
  if (!S.group) return;
  S.variantList = list;
  el.vgrid.textContent = '';
  if (list.length <= 1) { hideVariants(); return; }
  el.variants.classList.remove('hidden');
  el.vcount.textContent = num(list.length);
  list.forEach((v, i) => {
    const c = cardEl('option');
    c.setAttribute('aria-label', `${t('color_n', num(i + 1))}, ${money(v.price)}`);
    c.style.setProperty('--i', Math.min(i, 14)); c.dataset.name = v.name;
    c.appendChild(thumb(v, S.current));
    const m = node('div', 'meta'); m.append(node('span', 'nm', t('color_n', num(i + 1))), node('span', 'pr', money(v.price)));
    c.appendChild(m);
    const on = S.variant && S.variant.name === v.name;
    c.classList.toggle('picked', !!on); c.setAttribute('aria-selected', String(!!on));
    c.classList.toggle('worn', S.mode === 'wardrobe' && !!S.worn[v.name]);
    c.addEventListener('click', () => selectVariant(v, c));
    el.vgrid.appendChild(c);
  });
}
function selectVariant(v, card) {
  S.variant = v;
  el.vgrid.querySelectorAll('.card').forEach((c) => { c.classList.remove('picked'); c.setAttribute('aria-selected', 'false'); });
  card.classList.add('picked'); card.setAttribute('aria-selected', 'true');
  updatePick();
  markOn(S.current);
  post('preview', { num: v.num });
}
function hideVariants() { el.variants.classList.add('hidden'); el.vgrid.textContent = ''; }

function markWorn() {
  el.grid.querySelectorAll('.card').forEach((c) => {
    const g = S.view.find((x) => String(x.id) === c.dataset.id);
    c.classList.toggle('worn', !!(g && (g.members || [g.name]).some((n) => S.worn[n])));
  });
  el.vgrid.querySelectorAll('.card').forEach((c) => c.classList.toggle('worn', !!S.worn[c.dataset.name]));
}

function clearPick() {
  el.pickName.textContent = t('no_item');
  el.pickPrice.textContent = '—';
  syncAddButton();
}
function updatePick() {
  const v = S.variant, g = S.group;
  if (!v || !g) return clearPick();
  const idx = S.variantList.findIndex((x) => x.name === v.name);
  el.pickName.textContent = g.label + (S.variantList.length > 1 && idx >= 0 ? ` • ${t('color_n', num(idx + 1))}` : '');
  el.pickPrice.textContent = money(v.price);
  syncAddButton();
}

let searchTimer = null;
el.search.addEventListener('input', () => {
  clearTimeout(searchTimer);
  searchTimer = setTimeout(() => { S.query = el.search.value; if (S.current) applyView(true); }, 120);
});
$('sortSeg').addEventListener('click', (e) => {
  const b = e.target.closest('button'); if (!b) return;
  S.sort = b.dataset.sort;
  $('sortSeg').querySelectorAll('button').forEach((x) => x.classList.toggle('on', x === b));
  if (S.current && S.items.length) applyView(true);
});

function setCols(n) {
  S.cols = n;
  el.grid.className = 'grid cols-' + n;
  $('colsSeg').querySelectorAll('button').forEach((b) => b.classList.toggle('on', Number(b.dataset.cols) === n));
  try { localStorage.setItem('uc_cols', String(n)); } catch (_) {}
}
$('colsSeg').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) setCols(Number(b.dataset.cols)); });
function closePop() { el.layoutPop.classList.add('hidden'); el.btnLayout.setAttribute('aria-expanded', 'false'); }
el.btnLayout.addEventListener('click', (e) => {
  e.stopPropagation();
  const open = el.layoutPop.classList.toggle('hidden') === false;
  el.btnLayout.setAttribute('aria-expanded', String(open));
});
document.addEventListener('click', (e) => { if (!e.target.closest('.pop-wrap')) closePop(); });
try { const c = parseInt(localStorage.getItem('uc_cols'), 10); if (c >= 2 && c <= 4) setCols(c); } catch (_) {}

function inCart(v) { return !!v && S.cart.some((c) => c.name === v.name); }
function syncAddButton() {
  const v = S.variant;
  el.btnAdd.disabled = !v;
  const have = inCart(v);
  el.btnAddText.textContent = S.mode === 'wardrobe' ? (S.worn[v && v.name] ? t('take_off') : t('wear')) : (have ? t('view_cart') : t('add_to_cart'));
  el.btnAdd.classList.remove('done');
}
el.btnAdd.addEventListener('click', () => {
  const v = S.variant; if (!v) return;
  if (S.mode === 'wardrobe') return post('wear', { name: v.name });
  if (inCart(v)) return openDrawer();
  const ci = S.variantList.findIndex((x) => x.name === v.name);
  S.cart.push({ name: v.name, id: v.id, price: v.price, label: S.group ? S.group.label : v.label, sub: S.variantList.length > 1 && ci >= 0 ? t('color_n', num(ci + 1)) : '', category: S.current, img: imgUrl(v, S.current) });
  renderCart();
  el.btnAdd.classList.add('done');
  el.btnAddText.textContent = t('added');
  el.cartPill.classList.remove('bump'); void el.cartPill.offsetWidth; el.cartPill.classList.add('bump');
  setTimeout(syncAddButton, 900);
});

function renderCart() {
  const total = S.cart.reduce((s, c) => s + (c.price || 0), 0);
  el.badge.textContent = num(S.cart.length);
  el.badge.classList.toggle('has', S.cart.length > 0);
  el.mini.textContent = money(total);
  el.cartTotal.textContent = money(total);
  el.btnTry.disabled = el.btnClear.disabled = !S.cart.length;
  el.btnPay.disabled = !S.cart.length || S.payPending;

  el.cartList.textContent = '';
  if (!S.cart.length) {
    const e = node('div', 'cart-empty'); e.appendChild(svg('i-cart', 'big')); e.appendChild(node('p', '', t('cart_empty')));
    el.cartList.appendChild(e);
    return;
  }
  S.cart.forEach((c, i) => {
    const r = node('div', 'row'); r.style.animationDelay = i * 40 + 'ms';
    const box = node('div', 'rt'); box.appendChild(thumb(c, c.category));
    box.firstChild.style.cssText = 'width:100%;height:100%;aspect-ratio:auto';
    const info = node('div', 'ri'); info.append(node('span', 'rn', c.label)); if (c.sub) info.append(node('span', 'rs', c.sub)); info.append(node('span', 'rp', money(c.price)));
    const rm = node('button', 'icon-btn'); rm.type = 'button'; rm.setAttribute('aria-label', t('remove', c.label)); rm.appendChild(svg('i-close'));
    rm.addEventListener('click', () => { S.cart.splice(i, 1); renderCart(); syncAddButton(); });
    r.append(box, info, rm);
    el.cartList.appendChild(r);
  });
}
function openDrawer() { el.drawer.classList.remove('hidden'); el.scrim.classList.remove('hidden'); renderCart(); el.btnPay.focus({ preventScroll: true }); }
function closeDrawer() { el.drawer.classList.add('hidden'); el.scrim.classList.add('hidden'); }
el.cartPill.addEventListener('click', openDrawer);
el.scrim.addEventListener('click', closeDrawer);
$('btnDrawerClose').addEventListener('click', closeDrawer);
el.btnClear.addEventListener('click', () => { S.cart = []; renderCart(); syncAddButton(); toast(t('cart_cleared'), 'info'); });

el.btnTry.addEventListener('click', () => {
  if (!S.cart.length) return;
  closeDrawer();
  post('tryout', S.cart.map((c) => ({ name: c.name })));
  S.cart.forEach((c) => { S.off[c.category] = false; });
  syncDock();
});

function endPay() {
  S.payPending = false;
  clearTimeout(S.payTimer);
  el.btnPay.replaceChildren(svg('i-card'), node('span', '', t('pay')));
  el.btnPay.disabled = !S.cart.length;
}
el.btnPay.addEventListener('click', () => {
  if (!S.cart.length || S.payPending) return;
  S.payPending = true;
  el.btnPay.disabled = true;
  el.btnPay.replaceChildren(node('span', 'spin'));
  clearTimeout(S.payTimer);
  S.payTimer = setTimeout(() => { if (S.payPending) { endPay(); toast(t('no_reply'), 'error'); } }, PAY_TIMEOUT);
  post('buy', S.cart.map((c) => ({ name: c.name })));
});

function buildDock() {
  el.dock.textContent = '';
  DOCK_ORDER.forEach((cat) => {
    const b = node('button', 'tg'); b.type = 'button'; b.dataset.cat = cat;
    const ic = node('span', 'cat-ico'); ic.style.setProperty('--icon', iconUrl(cat));
    b.appendChild(ic);
    b.addEventListener('click', () => toggleCat(cat));
    el.dock.appendChild(b);
  });
  syncDock();
}
function syncDock() {
  el.dock.querySelectorAll('.tg').forEach((b) => {
    const off = !!S.off[b.dataset.cat], name = S.types[b.dataset.cat] || b.dataset.cat;
    b.classList.toggle('off', off);
    b.dataset.tip = t(off ? 'dock_put_on' : 'dock_take_off', name);
    b.setAttribute('aria-label', b.dataset.tip);
    b.setAttribute('aria-pressed', String(off));
  });
}
function toggleCat(cat) {
  S.off[cat] = !S.off[cat];
  post(S.off[cat] ? 'undress' : 'restoreClothing', { category: cat });
  syncDock();
}
function markOn(cat) { if (S.off[cat]) { S.off[cat] = false; syncDock(); } }

let holdTimer = null;
function startHold(dir) { stopHold(); post('rotation', dir); holdTimer = setInterval(() => post('rotation', dir), 40); }
function stopHold() { if (holdTimer) { clearInterval(holdTimer); holdTimer = null; } }
document.querySelectorAll('.hold').forEach((b) => {
  b.addEventListener('pointerdown', () => startHold(Number(b.dataset.rot)));
});
window.addEventListener('pointerup', stopHold);
window.addEventListener('blur', stopHold);
$('btnZoomIn').addEventListener('click', () => post('zoom', 1));
$('btnZoomOut').addEventListener('click', () => post('zoom', -1));
$('btnCam').addEventListener('click', () => post('resetCamera'));

const stage = $('stage');
let dragX = null, acc = 0;
stage.addEventListener('pointerdown', (e) => { dragX = e.clientX; acc = 0; stage.setPointerCapture(e.pointerId); });
stage.addEventListener('pointermove', (e) => {
  if (dragX === null) return;
  acc += e.clientX - dragX; dragX = e.clientX;
  while (Math.abs(acc) >= 6) { post('rotation', acc > 0 ? -1 : 1); acc -= Math.sign(acc) * 6; }
});
const endDrag = () => { dragX = null; };
stage.addEventListener('pointerup', endDrag); stage.addEventListener('pointercancel', endDrag);
stage.addEventListener('wheel', (e) => { post('zoom', e.deltaY < 0 ? 1 : -1); e.preventDefault(); }, { passive: false });

$('btnClose').addEventListener('click', closeShop);
let lastKeyRot = 0;
document.addEventListener('keydown', (e) => {
  if (el.app.classList.contains('hidden')) return;
  if (e.key === 'Escape') {
    e.preventDefault();
    if (!el.layoutPop.classList.contains('hidden')) closePop();
    else if (!el.drawer.classList.contains('hidden')) closeDrawer();
    else if (document.activeElement === el.search && el.search.value) { el.search.value = ''; S.query = ''; if (S.current) applyView(true); }
    else closeShop();
    return;
  }
  const typing = /^(INPUT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '');
  if (typing || e.target.closest('.tabs')) return;
  if ((e.key === 'ArrowLeft' || e.key === 'ArrowRight') && Date.now() - lastKeyRot > 30) {
    lastKeyRot = Date.now();
    post('rotation', e.key === 'ArrowRight' ? -1 : 1);
  }
});
['dragstart', 'drop', 'dragover', 'contextmenu'].forEach((t) => document.addEventListener(t, (e) => e.preventDefault()));

buildDock();
