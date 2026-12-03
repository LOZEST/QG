// QG Prépa — widgets et mini-app pour Scriptable (iPhone, iPad, et bureau du Mac).
//
// Première fois : lance ce script dans Scriptable et connecte-toi avec ton compte QG Prépa.
// Le mot de passe n'est jamais enregistré : seul un jeton de connexion est gardé dans le trousseau.
//
// Un seul script pour tous les widgets : ajoute autant de widgets Scriptable que tu veux,
// choisis ce script, puis écris un de ces mots dans « Parameter » :
//   (vide)      résumé : compte à rebours, tâches du jour, prochains événements
//   taches      tes tâches du jour (touche une tâche pour la cocher)
//   planning    les prochaines khôlles et DS
//   focus       minuteur : minutes du jour, série, boutons 25/45/60/90 (focus-45 pour choisir la durée)
//   ds          compte à rebours jusqu'au prochain DS
//   semaine     les 7 prochains jours d'un coup d'œil
//   erreur      une erreur du carnet à revoir (touche pour la réviser)
//   serie       tes jours de travail, façon calendrier de contributions
//   notes       moyenne générale et par matière
//   objectifs   avancement de tes objectifs
//   annee       journée, semaine et année de prépa en barres
//   motivation  une phrase qui change à chaque mise à jour
//   anki        ta série de jours de révision Anki (touche pour ouvrir Anki)
//   surprise    un widget différent à chaque mise à jour
// Lance le script dans l'app (sans widget) pour la mini-app : cocher, ajouter, réviser, lancer un focus.

const SB = 'https://wspfnbihagzlwpzefpfi.supabase.co';
const KEY = 'sb_publishable_w1HqdI560J5vXiCb3M7gOw_hG8AEqDG';
const SITE = 'https://lozest.github.io/QG/';
const KC = 'qgprepa-session';
const REFRESH_MIN = 15;

// ---------- couleurs (sobres, clair et sombre) ----------
const dyn = (l, d) => Color.dynamic(new Color(l), new Color(d));
const C = {
  bg: dyn('#ffffff', '#141414'),
  ink: dyn('#151515', '#ececec'),
  mute: dyn('#8b8b8b', '#8f8f8f'),
  line: dyn('#ececec', '#2a2a2a'),
  red: dyn('#b42318', '#f97066'),
  green: dyn('#2f6f4f', '#7fc8a0'),
};
const AK = dyn('#f2470c', '#ff5314');
const AKH = [C.line, dyn('#ffd3c0', '#4d1a07'), dyn('#ff9f75', '#8f2c0a'), dyn('#ff6a33', '#cc3f0e'), AK];
const HEAT = [dyn('#ececec', '#262626'), dyn('#cfd8d2', '#2f4a3b'), dyn('#97b5a4', '#3f7458'), dyn('#5c8a72', '#5fa27d'), dyn('#2f6f4f', '#8fd4ad')];

// ---------- dates ----------
const pad = n => String(n).padStart(2, '0');
const dk = d => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const addDays = (n, from) => { const d = from ? new Date(from + 'T12:00') : new Date(); d.setHours(12, 0, 0, 0); d.setDate(d.getDate() + n); return d; };
const JOURS = ['dim.', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.'];
const INIT = ['D', 'L', 'M', 'M', 'J', 'V', 'S'];
const MOIS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const today = dk(new Date());
const tomorrow = dk(addDays(1));
const daysTo = k => Math.round((new Date(k + 'T00:00') - new Date(today + 'T00:00')) / 864e5);
const fdate = k => { const d = new Date(k + 'T12:00'); return `${JOURS[d.getDay()]} ${d.getDate()} ${MOIS[d.getMonth()]}`; };
const dayWord = k => k === today ? 'Aujourd’hui' : k === tomorrow ? 'Demain' : fdate(k);
const plural = (n, w) => `${n} ${w}${n > 1 ? 's' : ''}`;
const slot = Math.floor(Date.now() / (REFRESH_MIN * 60000));
const fmtN = n => n == null || isNaN(n) ? '—' : n.toFixed(1).replace('.', ',');
const hm = m => m >= 60 ? `${Math.floor(m / 60)} h${m % 60 ? ' ' + pad(m % 60) : ''}` : `${m} min`;

// ---------- connexion ----------
function session() { try { return Keychain.contains(KC) ? JSON.parse(Keychain.get(KC)) : null; } catch (e) { return null; } }
function keep(r, email) {
  const old = session() || {};
  Keychain.set(KC, JSON.stringify({
    access: r.access_token, refresh: r.refresh_token, exp: Date.now() + (r.expires_in || 3600) * 1000,
    email: email || old.email, uid: (r.user && r.user.id) || old.uid,
  }));
}
async function post(path, body) {
  const q = new Request(SB + path);
  q.method = 'POST';
  q.headers = { apikey: KEY, 'Content-Type': 'application/json' };
  q.body = JSON.stringify(body);
  try { return await q.loadJSON(); } catch (e) { return {}; }
}
async function say(title, message) {
  const a = new Alert();
  a.title = title;
  a.message = message || '';
  a.addAction('OK');
  await a.present();
}
async function token() {
  const s = session();
  if (s && s.access && s.exp > Date.now() + 60000) return s.access;
  if (s && s.refresh) {
    const r = await post('/auth/v1/token?grant_type=refresh_token', { refresh_token: s.refresh });
    if (r.access_token) { keep(r); return r.access_token; }
  }
  if (config.runsInWidget) return null;
  const a = new Alert();
  a.title = 'QG Prépa';
  a.message = 'Connecte-toi avec ton compte QG Prépa. Ton mot de passe ne sera pas enregistré.';
  a.addTextField('E-mail', (s && s.email) || '');
  a.addSecureTextField('Mot de passe');
  a.addAction('Se connecter');
  a.addCancelAction('Annuler');
  if (await a.present() === -1) return null;
  const email = a.textFieldValue(0).trim();
  const r = await post('/auth/v1/token?grant_type=password', { email, password: a.textFieldValue(1) });
  if (!r.access_token) { await say('Connexion impossible', 'Vérifie ton e-mail et ton mot de passe.'); return null; }
  keep(r, email);
  return r.access_token;
}
async function userId(t) {
  const s = session() || {};
  if (s.uid) return s.uid;
  const q = new Request(SB + '/auth/v1/user');
  q.headers = { apikey: KEY, Authorization: 'Bearer ' + t };
  const j = await q.loadJSON();
  if (!j || !j.id) throw new Error('compte introuvable');
  Keychain.set(KC, JSON.stringify({ ...s, uid: j.id }));
  return j.id;
}

// ---------- données (avec copie hors ligne) ----------
const fm = FileManager.local();
const cachePath = fm.joinPath(fm.documentsDirectory(), 'qgprepa-cache.json');
async function fetchState(t) {
  const q = new Request(SB + '/rest/v1/qg_state?select=data');
  q.headers = { apikey: KEY, Authorization: 'Bearer ' + t };
  const j = await q.loadJSON();
  if (Array.isArray(j) && j[0] && j[0].data) { fm.writeString(cachePath, JSON.stringify(j[0].data)); return j[0].data; }
  return null;
}
async function load() {
  const t = await token();
  if (t) { try { const S = await fetchState(t); if (S) return { S, fresh: true }; } catch (e) {} }
  if (fm.fileExists(cachePath)) { try { return { S: JSON.parse(fm.readString(cachePath)), fresh: false }; } catch (e) {} }
  return null;
}
// Modifie les données sur le compte : relit la dernière version, applique le changement, renvoie.
// Le site ouvert ailleurs reçoit la modification tout de suite (et la transmet à Rappels si QG Sync tourne).
async function mutate(change) {
  const t = await token();
  if (!t) throw new Error('non connecté');
  const S = await fetchState(t);
  if (!S) throw new Error('données introuvables');
  if (change(S) === false) return S;
  S.savedAt = Date.now();
  S.virgin = false;
  const uid = await userId(t);
  const q = new Request(`${SB}/rest/v1/qg_state?user_id=eq.${encodeURIComponent(uid)}`);
  q.method = 'PATCH';
  q.headers = { apikey: KEY, Authorization: 'Bearer ' + t, 'Content-Type': 'application/json', Prefer: 'return=minimal' };
  q.body = JSON.stringify({ data: S, device: 'scriptable', updated_at: new Date().toISOString() });
  await q.loadString();
  const code = q.response && q.response.statusCode;
  if (code && code >= 300) throw new Error('enregistrement refusé (' + code + ')');
  fm.writeString(cachePath, JSON.stringify(S));
  return S;
}
const nid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);

// ---------- calculs ----------
const isDS = e => e.type === 'DS' || e.type === 'Concours blanc';
const evTitle = e => `${e.type === 'Colle' ? 'Khôlle' : e.type} ${e.mat || ''}`.trim();
const evShort = e => `${e.type === 'Colle' ? 'Kh' : e.type === 'Concours blanc' ? 'CB' : e.type === 'DS' ? 'DS' : ''} ${(e.mat || e.label || e.type || '').slice(0, 5)}`.trim();
const cmpEv = (a, b) => (a.date + (a.h || '99')).localeCompare(b.date + (b.h || '99'));
function when(e) {
  const d = new Date(e.date + 'T12:00');
  const day = e.date === today ? 'Auj.' : e.date === tomorrow ? 'Demain' : `${JOURS[d.getDay()]} ${d.getDate()}`;
  return e.h ? `${day} ${e.h}` : day;
}
const late = t => t.due && t.due < today;
const PRIO = { haute: 0, normale: 1, basse: 2 };
const cmpTodo = (a, b) => (late(b) - late(a)) || ((PRIO[a.prio] ?? 1) - (PRIO[b.prio] ?? 1)) || (a.due || '9').localeCompare(b.due || '9');

function derive(S) {
  const set = S.set || {};
  const todosAll = (S.todos || []).filter(t => !t.done);
  const todos = todosAll.filter(t => (t.due && t.due <= today) || (!t.due && t.prio === 'haute')).sort(cmpTodo);
  const later = todosAll.filter(t => !todos.includes(t)).sort(cmpTodo);
  const doneToday = (S.todos || []).filter(t => t.done && t.doneAt === today).length;
  const all = (S.events || []).filter(e => e.date >= today).sort(cmpEv);
  const events = all.filter(e => e.type !== 'SI');
  const week = S.week || [];
  const dayItems = k => {
    const idx = (new Date(k + 'T12:00').getDay() + 6) % 7;
    return week.filter(w => +w.day === idx).map(w => ({ ...w, date: k })).concat(all.filter(e => e.date === k)).sort(cmpEv);
  };
  const focus = S.focus || {};
  const fOn = k => Object.values(focus[k] || {}).reduce((a, b) => a + (+b || 0), 0);
  let streak = 0;
  for (let i = fOn(today) ? 0 : 1; i < 400 && fOn(dk(addDays(-i))); i++) streak++;
  const range = n => [...Array(n)].map((_, i) => dk(addDays(-i)));
  const subjMin = n => {
    const m = {};
    for (const k of range(n)) for (const [s, v] of Object.entries(focus[k] || {})) m[s] = (m[s] || 0) + (+v || 0);
    return Object.entries(m).sort((a, b) => b[1] - a[1]);
  };
  const grades = S.grades || [];
  const by = {};
  let tw = 0, tc = 0;
  for (const g of grades) {
    const n = g.v / g.max * 20, c = +g.coef || 0;
    if (isNaN(n)) continue;
    const b = by[g.mat] = by[g.mat] || { w: 0, c: 0, n: 0 };
    b.w += n * c; b.c += c; b.n++; tw += n * c; tc += c;
  }
  let subj = Object.entries(by).map(([m, b]) => [m, b.c ? b.w / b.c : null, b.n]).sort((a, b) => b[2] - a[2]);
  // Moyennes calculées par le site (coefficients d'École Directe, écrit / oral) : on les reprend telles quelles.
  if (S.avg && Array.isArray(S.avg.subj) && S.avg.subj.length) {
    subj = S.avg.subj.map(x => [x.mat, x.avg, x.n]);
    tw = S.avg.gen == null ? 0 : S.avg.gen; tc = S.avg.gen == null ? 0 : 1;
  }
  const errs = (S.errs || []).filter(e => !e.ok);
  const errsDue = errs.filter(e => e.next <= today);
  const goals = (S.goals || []).map(g => ({ ...g, pct: (g.steps || []).length ? g.steps.filter(s => s.d).length / g.steps.length : 0 }));
  const ad = (S.anki && S.anki.d) || {};
  let ast = 0;
  for (let i = ad[today] ? 0 : 1; i < 2000 && ad[dk(addDays(-i))]; i++) ast++;
  let arec = 0, run = 0, prev = null;
  for (const k of Object.keys(ad).filter(k => ad[k] > 0).sort()) { run = prev && dk(addDays(1, prev)) === k ? run + 1 : 1; arec = Math.max(arec, run); prev = k; }
  return {
    anki: { has: !!S.anki, d: ad, st: ast, rec: Math.max(arec, ast), today: ad[today] || 0, n30: [...Array(30)].reduce((a, _, i) => a + (ad[dk(addDays(-i))] || 0), 0) },
    S, set, dl: daysTo(set.concours || '2027-03-01'), cname: set.cname || 'le concours blanc', work: +set.work || 25,
    todos, later, doneToday, events, ds: events.filter(isDS), colles: events.filter(e => e.type === 'Colle'), dayItems,
    fOn, streak, minToday: fOn(today), min7: range(7).reduce((a, k) => a + fOn(k), 0), min30: range(30).reduce((a, k) => a + fOn(k), 0), subjMin,
    grades, avg: tc ? tw / tc : null, subj, errs, errsDue, goals,
  };
}

// ---------- liens ----------
const appUrl = q => `scriptable:///run/${encodeURIComponent(Script.name())}?` + Object.entries(q).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
const siteUrl = h => SITE + (h ? '#' + h : '');

// ---------- dessin ----------
function text(stack, s, size, color, weight, lines) {
  const t = stack.addText(String(s));
  t.font = weight === 'bold' ? Font.semiboldSystemFont(size) : weight === 'light' ? Font.lightSystemFont(size) : weight === 'medium' ? Font.mediumSystemFont(size) : Font.systemFont(size);
  t.textColor = color || C.ink;
  t.lineLimit = lines || 1;
  return t;
}
const hstack = p => { const s = p.addStack(); s.layoutHorizontally(); return s; };
const vstack = p => { const s = p.addStack(); s.layoutVertically(); return s; };
function label(stack, s, right) {
  const r = hstack(stack);
  text(r, s.toUpperCase(), 10, C.mute, 'bold');
  if (right != null) { r.addSpacer(); text(r, right, 10, C.mute, 'bold'); }
  stack.addSpacer(5);
}
function big(stack, value, unit, size) {
  const r = hstack(stack);
  r.bottomAlignContent();
  text(r, value, size || 34, C.ink, 'light').minimumScaleFactor = 0.6;
  if (unit) { r.addSpacer(3); const u = vstack(r); text(u, unit, 12, C.mute); u.addSpacer(5); }
}
function bar(stack, width, pct, color, h) {
  h = h || 5;
  const o = hstack(stack);
  o.size = new Size(width, h);
  o.backgroundColor = C.line;
  o.cornerRadius = h / 2;
  const w = Math.round(width * Math.max(0, Math.min(1, pct || 0)));
  if (w > 0) { const i = o.addStack(); i.size = new Size(Math.max(w, h), h); i.backgroundColor = color || C.ink; i.cornerRadius = h / 2; }
  o.addSpacer();
  return o;
}
function pill(stack, s, url, strong) {
  const p = hstack(stack);
  p.setPadding(4, 9, 4, 9);
  p.cornerRadius = 11;
  p.borderWidth = 1;
  p.borderColor = strong ? C.ink : C.line;
  if (strong) p.backgroundColor = C.ink;
  text(p, s, 12, strong ? C.bg : C.ink, 'medium');
  if (url) p.url = url;
  return p;
}
function more(stack, n) { if (n > 0) text(stack, `+ ${n} autre${n > 1 ? 's' : ''}`, 11, C.mute); }
function empty(stack, s) { text(stack, s, 13, C.mute, null, 2); }
function countdown(stack, x, size) {
  big(stack, x.dl > 0 ? `J-${x.dl}` : x.dl === 0 ? 'Jour J' : 'Fini', null, size || 34);
  stack.addSpacer(1);
  text(stack, x.cname, 11, C.mute);
}
function eventsList(stack, list, n, interactive) {
  if (!list.length) { empty(stack, 'Rien de prévu'); return; }
  for (const e of list.slice(0, n)) {
    const r = hstack(stack);
    text(r, evTitle(e), 13, isDS(e) ? C.red : C.ink, 'bold');
    r.addSpacer();
    text(r, when(e), 12, C.mute);
    if (interactive) r.url = siteUrl('planning');
    stack.addSpacer(3);
  }
}
function todosList(stack, list, n, interactive) {
  if (!list.length) { empty(stack, 'Rien pour aujourd’hui'); return; }
  for (const t of list.slice(0, n)) {
    const r = hstack(stack);
    r.centerAlignContent();
    text(r, '○ ', 13, C.mute);
    text(r, t.t, 13, late(t) ? C.red : C.ink);
    if (t.mat) { r.addSpacer(4); text(r, t.mat, 10, C.mute); }
    r.addSpacer();
    if (interactive) r.url = appUrl({ do: 'done', id: t.id });
    stack.addSpacer(4);
  }
  more(stack, list.length - n);
}
function heatmap(stack, x, weeks, cell, gap) {
  const grid = hstack(stack);
  const start = addDays(-((new Date().getDay() + 6) % 7) - 7 * (weeks - 1)); // lundi, il y a `weeks` semaines
  for (let w = 0; w < weeks; w++) {
    const col = vstack(grid);
    for (let d = 0; d < 7; d++) {
      const day = new Date(start); day.setDate(start.getDate() + w * 7 + d);
      const k = dk(day), m = k > today ? -1 : x.fOn(k);
      const c = col.addStack();
      c.size = new Size(cell, cell);
      c.cornerRadius = Math.max(2, cell / 4);
      c.backgroundColor = m < 0 ? Color.clear() : HEAT[m === 0 ? 0 : m < 25 ? 1 : m < 60 ? 2 : m < 120 ? 3 : 4];
      if (k === today) { c.borderWidth = 1; c.borderColor = C.ink; }
      if (d < 6) col.addSpacer(gap);
    }
    if (w < weeks - 1) grid.addSpacer(gap);
  }
}

// ---------- les widgets ----------
const W = {};

W.resume = (w, x, fam) => {
  const next = x.events[0];
  if (fam === 'small') {
    countdown(w, x);
    w.addSpacer();
    if (next) { text(w, evTitle(next), 13, isDS(next) ? C.red : C.ink, 'bold'); text(w, when(next), 12, C.mute); }
    w.addSpacer(4);
    text(w, `${plural(x.todos.length, 'tâche')} aujourd’hui`, 11, C.mute);
    return;
  }
  if (fam === 'medium') {
    const row = hstack(w);
    const left = vstack(row);
    left.size = new Size(105, 0);
    countdown(left, x);
    left.addSpacer();
    if (x.errsDue.length) text(left, `${plural(x.errsDue.length, 'erreur')} à revoir`, 11, C.mute);
    text(left, `${hm(x.minToday)} de focus`, 11, C.mute);
    row.addSpacer(12);
    const right = vstack(row);
    label(right, 'Aujourd’hui');
    todosList(right, x.todos, 2, true);
    right.addSpacer(6);
    label(right, 'À venir');
    eventsList(right, x.events, 2, true);
    return;
  }
  countdown(w, x);
  w.addSpacer(12);
  label(w, 'Aujourd’hui', x.doneToday ? `${x.doneToday} faite${x.doneToday > 1 ? 's' : ''}` : null);
  todosList(w, x.todos, 5, true);
  w.addSpacer(10);
  label(w, 'À venir');
  eventsList(w, x.events, 5, true);
  w.addSpacer();
  const foot = hstack(w);
  text(foot, `${hm(x.minToday)} de focus · ${plural(x.errsDue.length, 'erreur')} à revoir`, 11, C.mute);
};

W.taches = (w, x, fam) => {
  w.url = appUrl({ open: 'taches' });
  const n = fam === 'small' ? 4 : fam === 'medium' ? 4 : 9;
  if (fam === 'medium') {
    const row = hstack(w);
    const left = vstack(row);
    left.size = new Size(92, 0);
    label(left, 'Tâches');
    big(left, String(x.todos.length), 'à faire');
    left.addSpacer();
    text(left, x.doneToday ? `✓ ${x.doneToday} faite${x.doneToday > 1 ? 's' : ''}` : 'Touche une tâche pour la cocher', 11, x.doneToday ? C.green : C.mute, null, 3);
    row.addSpacer(12);
    const right = vstack(row);
    todosList(right, x.todos, n, true);
    right.addSpacer();
    pill(right, '+ Ajouter', appUrl({ do: 'add' }));
    return;
  }
  label(w, 'Aujourd’hui', String(x.todos.length));
  todosList(w, x.todos, n, fam !== 'small');
  if (fam !== 'small' && x.later.length) {
    w.addSpacer(8);
    label(w, 'Plus tard');
    for (const t of x.later.slice(0, 4)) {
      const r = hstack(w);
      text(r, t.t, 12, C.ink);
      r.addSpacer();
      text(r, t.due ? dayWord(t.due) : '', 11, C.mute);
      r.url = appUrl({ do: 'done', id: t.id });
      w.addSpacer(3);
    }
  }
  w.addSpacer();
  if (fam !== 'small') { const r = hstack(w); pill(r, '+ Ajouter une tâche', appUrl({ do: 'add' })); r.addSpacer(); if (x.doneToday) text(r, `✓ ${x.doneToday} aujourd’hui`, 11, C.green); }
  else if (x.doneToday) text(w, `✓ ${x.doneToday} faite${x.doneToday > 1 ? 's' : ''}`, 11, C.green);
};

W.planning = (w, x, fam) => {
  w.url = siteUrl('planning');
  if (fam === 'small') { label(w, 'À venir'); eventsList(w, x.events, 4); return; }
  if (fam === 'medium') {
    const row = hstack(w);
    const left = vstack(row);
    left.size = new Size(105, 0);
    countdown(left, x);
    left.addSpacer();
    text(left, `${plural(x.colles.filter(e => daysTo(e.date) < 7).length, 'khôlle')} cette semaine`, 11, C.mute);
    row.addSpacer(12);
    const right = vstack(row);
    label(right, 'À venir');
    eventsList(right, x.events, 4, true);
    return;
  }
  label(w, 'Planning');
  let last = '', count = 0;
  for (const e of x.events) {
    if (count >= 11) break;
    if (e.date !== last) { if (last) w.addSpacer(4); text(w, dayWord(e.date), 11, C.mute, 'bold'); w.addSpacer(2); last = e.date; count++; }
    const r = hstack(w);
    text(r, evTitle(e), 13, isDS(e) ? C.red : C.ink, 'bold');
    if (e.label) { r.addSpacer(6); text(r, e.label, 12, C.mute); }
    r.addSpacer();
    text(r, e.h || '', 12, C.mute);
    w.addSpacer(2);
    count++;
  }
  if (!x.events.length) empty(w, 'Rien de prévu');
  w.addSpacer();
};

W.focus = (w, x, fam, opt) => {
  const dur = opt.dur || x.work;
  w.url = siteUrl('focus-' + dur);
  const head = s => {
    label(s, 'Focus', x.streak ? `série ${x.streak} j` : null);
    big(s, String(x.minToday), 'min');
    text(s, 'aujourd’hui', 11, C.mute);
  };
  if (fam === 'small') {
    head(w);
    w.addSpacer();
    text(w, `7 jours : ${hm(x.min7)}`, 11, C.mute);
    w.addSpacer(6);
    const r = hstack(w);
    pill(r, `▶ ${dur} min`, null, true);
    return;
  }
  const row = hstack(w);
  const left = vstack(row);
  left.size = new Size(100, 0);
  head(left);
  left.addSpacer();
  text(left, `7 jours : ${hm(x.min7)}`, 11, C.mute);
  row.addSpacer(12);
  const right = vstack(row);
  label(right, 'Sur 7 jours');
  const top = x.subjMin(7).slice(0, fam === 'medium' ? 3 : 5);
  const mx = top.length ? top[0][1] : 1;
  if (!top.length) empty(right, 'Lance un premier focus');
  for (const [s, m] of top) {
    const r = hstack(right);
    text(r, s, 12, C.ink);
    r.addSpacer();
    text(r, hm(m), 11, C.mute);
    right.addSpacer(2);
    bar(right, fam === 'medium' ? 170 : 175, m / mx, C.green, 4);
    right.addSpacer(5);
  }
  right.addSpacer();
  const btn = hstack(right);
  for (const m of [25, 45, 60, 90]) { pill(btn, String(m), siteUrl('focus-' + m), m === dur); btn.addSpacer(5); }
  if (fam !== 'medium') {
    w.addSpacer(14);
    label(w, '16 semaines', `${hm(x.min30)} sur 30 jours`);
    heatmap(w, x, 16, 14, 4);
    w.addSpacer();
  }
};

W.ds = (w, x, fam) => {
  w.url = siteUrl('planning');
  const next = x.ds[0];
  const head = s => {
    label(s, next && next.type === 'Concours blanc' ? 'Concours blanc' : 'Prochain DS');
    if (!next) { empty(s, 'Aucun DS prévu'); return; }
    const n = daysTo(next.date);
    big(s, n === 0 ? 'Auj.' : n === 1 ? 'Demain' : String(n), n > 1 ? 'jours' : null, n > 1 ? 40 : 28);
    text(s, next.mat || next.label || '', 14, C.red, 'bold');
    text(s, fdate(next.date) + (next.h ? ' · ' + next.h : ''), 11, C.mute);
  };
  if (fam === 'small') { head(w); w.addSpacer(); return; }
  const row = hstack(w);
  const left = vstack(row);
  left.size = new Size(110, 0);
  head(left);
  left.addSpacer();
  row.addSpacer(12);
  const right = vstack(row);
  label(right, 'Ensuite');
  const rest = x.ds.slice(1, fam === 'medium' ? 5 : 8);
  if (!rest.length) empty(right, 'Rien d’autre');
  for (const e of rest) {
    const r = hstack(right);
    text(r, e.mat || e.type, 13, C.ink, 'bold');
    r.addSpacer();
    text(r, `${fdate(e.date)} · J-${daysTo(e.date)}`, 11, C.mute);
    right.addSpacer(4);
  }
  if (fam !== 'medium') {
    w.addSpacer(14);
    label(w, 'Khôlles des 7 prochains jours');
    eventsList(w, x.colles.filter(e => daysTo(e.date) < 7), 6, true);
    w.addSpacer();
  }
};

W.semaine = (w, x, fam) => {
  w.url = siteUrl('planning');
  const days = [...Array(7)].map((_, i) => dk(addDays(i)));
  if (fam === 'small') {
    for (const k of days.slice(0, 2)) {
      label(w, k === today ? 'Aujourd’hui' : 'Demain');
      const it = x.dayItems(k).filter(e => e.type !== 'SI').slice(0, 2);
      if (!it.length) text(w, 'Libre', 12, C.mute);
      for (const e of it) { const r = hstack(w); text(r, evShort(e), 12, isDS(e) ? C.red : C.ink, 'bold'); r.addSpacer(); text(r, e.h || '', 11, C.mute); }
      w.addSpacer(6);
    }
    w.addSpacer();
    return;
  }
  if (fam === 'medium') {
    const row = hstack(w);
    days.forEach((k, i) => {
      const col = vstack(row);
      col.size = new Size(40, 0);
      const d = new Date(k + 'T12:00');
      const h = vstack(col);
      h.setPadding(2, 4, 2, 4);
      h.cornerRadius = 6;
      if (k === today) h.backgroundColor = C.ink;
      text(h, INIT[d.getDay()], 10, k === today ? C.bg : C.mute, 'bold');
      text(h, String(d.getDate()), 14, k === today ? C.bg : C.ink, 'medium');
      col.addSpacer(4);
      const it = x.dayItems(k);
      for (const e of it.slice(0, 5)) { text(col, evShort(e), 9, isDS(e) ? C.red : e.type === 'SI' ? C.mute : C.ink, isDS(e) ? 'bold' : null); col.addSpacer(1); }
      if (it.length > 5) text(col, `+${it.length - 5}`, 9, C.mute);
      col.addSpacer();
      if (i < 6) row.addSpacer(2);
    });
    return;
  }
  label(w, '7 prochains jours');
  for (const k of days) {
    const it = x.dayItems(k);
    const r = hstack(w);
    const dcol = vstack(r);
    dcol.size = new Size(64, 0);
    text(dcol, k === today ? 'Auj.' : fdate(k).replace(/ \S+$/, ''), 12, k === today ? C.ink : C.mute, 'bold');
    const list = vstack(r);
    if (!it.length) text(list, '—', 12, C.mute);
    for (const e of it.slice(0, 3)) {
      const l = hstack(list);
      text(l, evTitle(e), 12, isDS(e) ? C.red : e.type === 'SI' ? C.mute : C.ink, isDS(e) ? 'bold' : null);
      l.addSpacer();
      text(l, e.h || '', 11, C.mute);
    }
    if (it.length > 3) text(list, `+ ${it.length - 3}`, 10, C.mute);
    w.addSpacer(5);
  }
  w.addSpacer();
};

function pickErr(x, id) {
  const pool = x.errsDue.length ? x.errsDue : x.errs;
  if (id) { const e = (x.S.errs || []).find(e => e.id === id); if (e) return e; }
  return pool.length ? pool[slot % pool.length] : null;
}
W.erreur = (w, x, fam) => {
  const e = pickErr(x);
  w.url = e ? appUrl({ do: 'review', id: e.id }) : siteUrl('erreurs');
  label(w, e ? [e.mat, e.chap].filter(Boolean).join(' · ') || 'Erreur' : 'Carnet d’erreurs', x.errsDue.length ? `${x.errsDue.length} à revoir` : null);
  if (!e) { empty(w, 'Aucune erreur notée. Ajoute-les dans le carnet.'); return; }
  text(w, e.err || '', fam === 'small' ? 14 : 16, C.ink, 'medium', fam === 'small' ? 5 : fam === 'medium' ? 3 : 6).minimumScaleFactor = 0.8;
  w.addSpacer();
  if (fam === 'large' && e.fix) {
    w.addSpacer(10);
    label(w, 'Correction');
    text(w, e.fix, 14, C.mute, null, 6);
    w.addSpacer();
  }
  const r = hstack(w);
  text(r, fam === 'large' ? 'Touche pour la réviser' : 'Touche pour voir la correction', 11, C.mute);
  r.addSpacer();
  if (e.type) text(r, e.type, 11, C.mute);
};

W.serie = (w, x, fam) => {
  w.url = siteUrl('aujourdhui');
  if (fam === 'small') {
    label(w, 'Série');
    big(w, String(x.streak), x.streak > 1 ? 'jours' : 'jour');
    text(w, x.minToday ? 'Bravo, aujourd’hui compte.' : 'Un focus aujourd’hui la prolonge.', 11, C.mute, null, 2);
    w.addSpacer();
    heatmap(w, x, 7, 11, 3);
    return;
  }
  if (fam === 'medium') {
    const row = hstack(w);
    const left = vstack(row);
    left.size = new Size(84, 0);
    label(left, 'Série');
    big(left, String(x.streak), 'j');
    left.addSpacer();
    text(left, `${hm(x.min7)}`, 12, C.ink, 'medium');
    text(left, 'sur 7 jours', 11, C.mute);
    row.addSpacer(10);
    heatmap(row, x, 13, 12, 3);
    return;
  }
  label(w, 'Jours de travail', `série ${x.streak} j`);
  heatmap(w, x, 16, 14, 4);
  w.addSpacer(14);
  const best = x.subjMin(30)[0];
  let bestDay = 0;
  for (let i = 0; i < 30; i++) bestDay = Math.max(bestDay, x.fOn(dk(addDays(-i))));
  const stats = hstack(w);
  for (const [v, l] of [[hm(x.min30), '30 jours'], [hm(bestDay), 'meilleur jour'], [best ? best[0] : '—', 'matière n°1']]) {
    const s = vstack(stats);
    text(s, v, 16, C.ink, 'medium');
    text(s, l, 11, C.mute);
    stats.addSpacer();
  }
  w.addSpacer();
};

W.notes = (w, x, fam) => {
  w.url = siteUrl('notes');
  const head = s => {
    label(s, 'Moyenne');
    big(s, fmtN(x.avg), '/20');
    text(s, plural(x.grades.length, 'note'), 11, C.mute);
  };
  const lastG = [...x.grades].sort((a, b) => (a.date < b.date ? 1 : -1));
  if (fam === 'small') {
    head(w);
    w.addSpacer();
    const g = lastG[0];
    if (g) { text(w, `Dernière : ${g.mat}`, 11, C.mute); text(w, `${fmtN(+g.v).replace(',0', '')}/${g.max}`, 14, C.ink, 'medium'); }
    return;
  }
  const row = hstack(w);
  const left = vstack(row);
  left.size = new Size(95, 0);
  head(left);
  left.addSpacer();
  row.addSpacer(12);
  const right = vstack(row);
  label(right, 'Par matière');
  if (!x.subj.length) empty(right, 'Ajoute des notes sur le site');
  for (const [m, a] of x.subj.slice(0, fam === 'medium' ? 4 : 7)) {
    const r = hstack(right);
    r.centerAlignContent();
    text(r, m, 12, C.ink);
    r.addSpacer();
    text(r, fmtN(a), 12, a != null && a < 10 ? C.red : C.ink, 'medium');
    right.addSpacer(2);
    bar(right, 175, (a || 0) / 20, a != null && a < 10 ? C.red : C.ink, 4);
    right.addSpacer(5);
  }
  if (fam !== 'medium') {
    w.addSpacer(12);
    label(w, 'Dernières notes');
    for (const g of lastG.slice(0, 5)) {
      const r = hstack(w);
      text(r, g.mat, 13, C.ink);
      r.addSpacer(6);
      text(r, g.type || '', 11, C.mute);
      r.addSpacer();
      text(r, `${fmtN(+g.v).replace(',0', '')}/${g.max}`, 13, C.ink, 'medium');
      w.addSpacer(3);
    }
    w.addSpacer();
  }
};

W.objectifs = (w, x, fam) => {
  w.url = siteUrl('objectifs');
  const n = fam === 'small' ? 3 : fam === 'medium' ? 3 : 7;
  label(w, 'Objectifs', x.goals.length ? String(x.goals.length) : null);
  if (!x.goals.length) { empty(w, 'Aucun objectif. Ajoute-en sur le site.'); return; }
  const width = fam === 'small' ? 125 : 290;
  for (const g of x.goals.slice(0, n)) {
    const r = hstack(w);
    text(r, g.t, fam === 'small' ? 12 : 13, C.ink);
    r.addSpacer();
    text(r, `${Math.round(g.pct * 100)} %`, 11, C.mute);
    w.addSpacer(3);
    bar(w, width, g.pct, g.pct >= 1 ? C.green : C.ink, 4);
    w.addSpacer(fam === 'small' ? 6 : 8);
  }
  w.addSpacer();
};

function yearBounds() {
  const d = new Date(), y = d.getMonth() >= 7 ? d.getFullYear() : d.getFullYear() - 1;
  return [new Date(y, 8, 1), new Date(y + 1, 5, 30, 23, 59)];
}
W.annee = (w, x, fam) => {
  w.url = siteUrl('aujourdhui');
  w.refreshAfterDate = new Date(Date.now() + 30 * 60000);
  const now = new Date();
  const d0 = new Date(now); d0.setHours(8, 0, 0, 0);
  const d1 = new Date(now); d1.setHours(22, 0, 0, 0);
  const wk0 = addDays(-((now.getDay() + 6) % 7)); wk0.setHours(0, 0, 0, 0);
  const [y0, y1] = yearBounds();
  const p = (a, b) => Math.max(0, Math.min(1, (now - a) / (b - a)));
  const rows = [['Journée', p(d0, d1)], ['Semaine', p(wk0, new Date(wk0.getTime() + 7 * 864e5))], ['Année de prépa', p(y0, y1)]];
  const width = fam === 'small' ? 127 : 290;
  label(w, 'Où on en est');
  for (const [l, v] of rows) {
    const r = hstack(w);
    text(r, l, fam === 'small' ? 11 : 13, C.ink);
    r.addSpacer();
    text(r, `${Math.round(v * 100)} %`, 11, C.mute);
    w.addSpacer(3);
    bar(w, width, v, C.ink, fam === 'small' ? 4 : 6);
    w.addSpacer(fam === 'small' ? 6 : 10);
  }
  w.addSpacer();
  const left = Math.max(0, Math.ceil((y1 - now) / 864e5));
  text(w, x.dl > 0 ? `J-${x.dl} avant ${x.cname} · ${left} j d’année` : `${left} jours avant les vacances d’été`, 11, C.mute, null, 2);
};

const PHRASES = [
  'Une khôlle ratée, c’est une erreur de moins au concours.',
  'Refais l’exercice sans regarder la correction.',
  'Dix minutes, c’est déjà une question de cours.',
  'Pas besoin d’être motivé, juste de commencer.',
  'Une démonstration comprise vaut trois apprises par cœur.',
  'Dors : la mémoire travaille la nuit.',
  'Relis ta dernière khôlle avant la prochaine.',
  'Un chapitre à la fois.',
  'Le DS se prépare toute la semaine, pas la veille.',
  'Fais une fiche de ce que tu oublies, pas de ce que tu sais.',
  'Une pause de 5 minutes, pas de 50.',
  'Tu progresses plus que tu ne le crois.',
  'Écris les formules de tête, puis vérifie.',
  'Commence par le plus dur tant que tu es frais.',
  'Range ton bureau, coupe ton téléphone, lance un focus.',
  'Ce que tu ne comprends pas aujourd’hui, demande-le demain.',
  'Un exo cherché seul vaut mieux que trois corrigés lus.',
  'Note ton erreur maintenant, pas ce soir.',
  'La régularité bat l’intensité.',
  'Le cours d’abord, les exercices ensuite.',
];
W.motivation = (w, x, fam) => {
  w.url = siteUrl('focus-' + x.work);
  const p = PHRASES[slot % PHRASES.length];
  label(w, x.dl > 0 ? `J-${x.dl}` : 'QG Prépa', x.minToday ? `${hm(x.minToday)} de focus` : null);
  w.addSpacer();
  text(w, p, fam === 'small' ? 16 : fam === 'medium' ? 20 : 26, C.ink, 'light', 6).minimumScaleFactor = 0.7;
  w.addSpacer();
  if (fam !== 'small') { const r = hstack(w); pill(r, `▶ Lancer ${x.work} min`, siteUrl('focus-' + x.work), true); r.addSpacer(); }
};

function flame(stack, size) {
  try {
    const sym = SFSymbol.named('flame.fill');
    sym.applyFont(Font.systemFont(size));
    const img = stack.addImage(sym.image);
    img.tintColor = AK;
    img.imageSize = new Size(size, size);
  } catch (e) { text(stack, '🔥', size * 0.8); }
}
function ankiWeek(stack, a, dot) {
  const row = hstack(stack);
  const idx = (new Date().getDay() + 6) % 7;
  'LMMJVSD'.split('').forEach((l, j) => {
    const k = dk(addDays(j - idx)), on = a.d[k] > 0, now = k === today, fut = k > today;
    const col = vstack(row);
    col.centerAlignContent();
    const t = text(col, l, 9, now ? C.ink : C.mute, now ? 'bold' : null); t.centerAlignText();
    col.addSpacer(3);
    const c = hstack(col);
    c.size = new Size(dot, dot);
    c.cornerRadius = dot / 2;
    c.centerAlignContent();
    if (on) { c.backgroundColor = AK; const v = text(c, '✓', dot * 0.6, Color.white(), 'bold'); v.centerAlignText(); }
    else { c.borderWidth = now ? 1.5 : 1; c.borderColor = now ? C.mute : C.line; if (fut) c.backgroundColor = Color.clear(); }
    if (j < 6) row.addSpacer(dot > 15 ? 6 : 4);
  });
}
function ankiHeat(stack, a, weeks, cell, gap) {
  const grid = hstack(stack);
  const start = addDays(-((new Date().getDay() + 6) % 7) - 7 * (weeks - 1));
  for (let w = 0; w < weeks; w++) {
    const col = vstack(grid);
    for (let d = 0; d < 7; d++) {
      const day = new Date(start); day.setDate(start.getDate() + w * 7 + d);
      const k = dk(day), n = a.d[k] || 0;
      const c = col.addStack();
      c.size = new Size(cell, cell);
      c.cornerRadius = Math.max(2, cell / 4);
      c.backgroundColor = k > today ? Color.clear() : AKH[n <= 0 ? 0 : n < 20 ? 1 : n < 50 ? 2 : n < 100 ? 3 : 4];
      if (d < 6) col.addSpacer(gap);
    }
    if (w < weeks - 1) grid.addSpacer(gap);
  }
}
W.anki = (w, x, fam) => {
  const a = x.anki;
  w.url = siteUrl('anki-open');
  const head = (s, size) => {
    const r = hstack(s);
    r.centerAlignContent();
    flame(r, size * 0.8);
    r.addSpacer(6);
    text(r, String(a.st), size, AK, 'light').minimumScaleFactor = 0.6;
    r.addSpacer(4);
    const u = vstack(r); u.addSpacer(size * 0.35); text(u, a.st > 1 ? 'jours' : 'jour', size * 0.45, AK, 'medium');
    s.addSpacer(1);
    text(s, 'jours consécutifs', 11, C.mute);
    s.addSpacer(2);
    text(s, a.today ? `${plural(a.today, 'carte')} aujourd’hui` : (a.st ? 'Révise pour garder ta série' : 'Pas encore révisé'), 11, AK, 'medium');
  };
  if (!a.has) { label(w, 'Anki'); empty(w, 'Ouvre la page Anki du site sur ton Mac pour lancer le comptage.'); return; }
  if (fam === 'small') {
    text(w, 'ANKI · SÉRIE', 10, C.mute, 'bold');
    w.addSpacer(4);
    head(w, 32);
    w.addSpacer();
    ankiWeek(w, a, 14);
    w.addSpacer(4);
    text(w, `Record : ${a.rec} j`, 10, C.mute);
    return;
  }
  if (fam === 'medium') {
    const row = hstack(w);
    const left = vstack(row);
    left.size = new Size(120, 0);
    text(left, 'ANKI · SÉRIE', 10, C.mute, 'bold');
    left.addSpacer(4);
    head(left, 34);
    left.addSpacer();
    text(left, `Record : ${a.rec} j`, 10, C.mute);
    row.addSpacer(10);
    const right = vstack(row);
    ankiWeek(right, a, 16);
    right.addSpacer(8);
    ankiHeat(right, a, 12, 9, 3);
    return;
  }
  text(w, 'ANKI · SÉRIE', 11, C.mute, 'bold');
  w.addSpacer(8);
  head(w, 44);
  w.addSpacer(14);
  ankiWeek(w, a, 22);
  w.addSpacer(14);
  label(w, '16 semaines', `${a.n30} cartes sur 30 j`);
  ankiHeat(w, a, 16, 14, 4);
  w.addSpacer();
  const f = hstack(w);
  text(f, `Record : ${a.rec} j`, 11, C.mute);
  f.addSpacer();
  text(f, 'Touche pour ouvrir Anki', 11, C.mute);
};

const ROTATION = ['resume', 'focus', 'semaine', 'ds', 'erreur', 'serie', 'notes', 'objectifs', 'anki', 'annee', 'motivation', 'taches'];
function surprise(x) {
  const ok = m => !(m === 'notes' && !x.grades.length) && !(m === 'objectifs' && !x.goals.length) && !(m === 'erreur' && !x.errs.length) && !(m === 'ds' && !x.ds.length) && !(m === 'anki' && !x.anki.has);
  const list = ROTATION.filter(ok);
  return list[slot % list.length];
}

// ---------- écran verrouillé ----------
function accessory(w, x, mode, fam, opt) {
  const next = x.events[0], nds = x.ds[0], e = pickErr(x);
  const A = {
    resume: [`J-${x.dl}${next ? ' · ' + evTitle(next) + ' ' + when(next) : ''}`, [`J-${x.dl}`, ''], [`J-${x.dl} · ${plural(x.todos.length, 'tâche')}`, next ? evTitle(next) : '', next ? when(next) : '']],
    taches: [`${plural(x.todos.length, 'tâche')} · ${x.todos[0] ? x.todos[0].t : 'tout est fait'}`, [String(x.todos.length), 'tâches'], [`${plural(x.todos.length, 'tâche')}`, ...x.todos.slice(0, 2).map(t => '○ ' + t.t)]],
    planning: [next ? `${evTitle(next)} ${when(next)}` : 'Rien de prévu', [next ? (next.type === 'Colle' ? 'Kh' : next.type).slice(0, 3) : '—', next ? when(next).split(' ')[0] : ''], x.events.slice(0, 3).map(e => `${evShort(e)} · ${when(e)}`)],
    focus: [`Focus ${hm(x.minToday)} · série ${x.streak} j`, [String(x.minToday), 'min'], [`Focus : ${hm(x.minToday)}`, `7 jours : ${hm(x.min7)}`, `Série : ${x.streak} j`]],
    ds: [nds ? `DS ${nds.mat || ''} dans ${daysTo(nds.date)} j` : 'Aucun DS', [nds ? String(daysTo(nds.date)) : '—', 'j'], nds ? [`DS ${nds.mat || ''}`, fdate(nds.date), `dans ${plural(daysTo(nds.date), 'jour')}`] : ['Aucun DS prévu']],
    semaine: [`${plural(x.colles.filter(e => daysTo(e.date) < 7).length, 'khôlle')} · ${plural(x.ds.filter(e => daysTo(e.date) < 7).length, 'DS')} cette semaine`, [String(x.events.filter(e => daysTo(e.date) < 7).length), '7 j'], x.events.slice(0, 3).map(e => `${evShort(e)} · ${when(e)}`)],
    erreur: [e ? `À revoir : ${e.err}` : 'Carnet vide', [String(x.errsDue.length), 'err.'], e ? [`${e.mat || 'Erreur'}`, e.err] : ['Carnet vide']],
    serie: [`Série ${x.streak} j · ${hm(x.min7)} sur 7 j`, [String(x.streak), 'j'], [`Série : ${plural(x.streak, 'jour')}`, `7 jours : ${hm(x.min7)}`, `Aujourd’hui : ${hm(x.minToday)}`]],
    notes: [`Moyenne ${fmtN(x.avg)}/20`, [fmtN(x.avg), '/20'], [`Moyenne : ${fmtN(x.avg)}/20`, ...x.subj.slice(0, 2).map(([m, a]) => `${m} ${fmtN(a)}`)]],
    objectifs: [x.goals[0] ? `${x.goals[0].t} · ${Math.round(x.goals[0].pct * 100)} %` : 'Aucun objectif', [x.goals[0] ? `${Math.round(x.goals[0].pct * 100)}` : '—', '%'], x.goals.slice(0, 3).map(g => `${Math.round(g.pct * 100)} % ${g.t}`)],
    annee: (() => { const [a, b] = yearBounds(), v = Math.round(100 * (Date.now() - a) / (b - a)); return [`Année de prépa : ${v} %`, [String(v), '%'], [`Année : ${v} %`, `J-${x.dl} ${x.cname}`]]; })(),
    motivation: [PHRASES[slot % PHRASES.length], [`J-${x.dl}`, ''], [PHRASES[slot % PHRASES.length]]],
    anki: [`Anki : série ${x.anki.st} j · ${plural(x.anki.today, 'carte')}`, [String(x.anki.st), 'j'], [`Anki : série ${x.anki.st} j`, x.anki.today ? `${plural(x.anki.today, 'carte')} aujourd’hui` : 'Pas encore révisé', `Record : ${x.anki.rec} j`]],
  };
  const [inline, circ, rect] = A[mode] || A.resume;
  if (fam === 'accessoryInline') { text(w, inline, 12); return; }
  if (fam === 'accessoryCircular') {
    w.addSpacer();
    const a = text(w, circ[0], 16, null, 'bold'); a.centerAlignText(); a.minimumScaleFactor = 0.5;
    if (circ[1]) { const b = text(w, circ[1], 9); b.centerAlignText(); }
    w.addSpacer();
    return;
  }
  rect.filter(Boolean).slice(0, 3).forEach((l, i) => { const t = text(w, l, i ? 12 : 13, null, i ? null : 'bold', rect.length === 1 ? 3 : 1); t.minimumScaleFactor = 0.8; });
}

// ---------- paramètre du widget ----------
const ALIAS = {
  '': 'resume', resume: 'resume', accueil: 'resume', taches: 'taches', tache: 'taches', todo: 'taches', planning: 'planning', agenda: 'planning',
  focus: 'focus', minuteur: 'focus', timer: 'focus', ds: 'ds', semaine: 'semaine', week: 'semaine', erreur: 'erreur', erreurs: 'erreur', carnet: 'erreur',
  serie: 'serie', stats: 'serie', heatmap: 'serie', notes: 'notes', note: 'notes', moyenne: 'notes', objectifs: 'objectifs', objectif: 'objectifs',
  anki: 'anki', flashcards: 'anki', cartes: 'anki', annee: 'annee', progression: 'annee', motivation: 'motivation', motiv: 'motivation', citation: 'motivation', surprise: 'surprise', mix: 'surprise', aleatoire: 'surprise',
};
function parseParam(p) {
  const s = String(p || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().trim();
  const m = s.match(/^([a-z]+)\s*[- ]?\s*(\d+)?/);
  const mode = ALIAS[m ? m[1] : s] || 'resume';
  const dur = m && m[2] ? Math.min(240, Math.max(1, +m[2])) : null;
  return { mode, dur };
}

function build(data, param, famIn) {
  const w = new ListWidget();
  w.backgroundColor = C.bg;
  w.url = SITE;
  w.refreshAfterDate = new Date(Date.now() + REFRESH_MIN * 60000);
  let fam = famIn || config.widgetFamily || 'medium';
  if (fam === 'extraLarge') fam = 'large';
  const acc = fam.startsWith('accessory');
  if (acc) w.backgroundColor = Color.clear();
  if (!data) {
    if (acc) { text(w, 'QG Prépa', 12); return w; }
    w.setPadding(14, 14, 14, 14);
    text(w, 'QG Prépa', 15, C.ink, 'bold');
    w.addSpacer(6);
    text(w, 'Ouvre Scriptable et lance le script pour te connecter.', 12, C.mute, null, 3);
    return w;
  }
  const x = derive(data.S), opt = parseParam(param);
  let mode = opt.mode === 'surprise' ? surprise(x) : opt.mode;
  if (acc) { accessory(w, x, mode, fam, opt); return w; }
  w.setPadding(14, 14, 14, 14);
  try { W[mode](w, x, fam, opt); } catch (e) { text(w, 'Erreur du widget', 13, C.red, 'bold'); text(w, String(e.message || e), 11, C.mute, null, 3); }
  if (!data.fresh && fam === 'large') { w.addSpacer(4); text(w, 'hors ligne', 10, C.mute); }
  return w;
}

// ---------- mini-app (quand on touche un widget ou qu'on lance le script) ----------
async function review(S, id) {
  const x = derive(S);
  const e = pickErr(x, id);
  if (!e) { await say('Carnet vide', 'Aucune erreur à revoir.'); return S; }
  const a = new Alert();
  a.title = [e.mat, e.chap].filter(Boolean).join(' · ') || 'Erreur';
  a.message = `${e.err || ''}\n\nRetrouve la bonne méthode de tête, puis regarde la correction.`;
  a.addAction('Voir la correction');
  a.addCancelAction('Plus tard');
  if (await a.present() === -1) return S;
  const b = new Alert();
  b.title = 'Correction';
  b.message = e.fix || '(pas de correction notée)';
  b.addAction('Je savais');
  b.addAction('À revoir');
  b.addCancelAction('Fermer');
  const r = await b.present();
  if (r === -1) return S;
  const REV = [1, 3, 7, 21, 60];
  return mutate(T => {
    const f = (T.errs || []).find(z => z.id === e.id);
    if (!f) return false;
    if (r === 0) { f.lvl = (f.lvl || 0) + 1; if (f.lvl >= REV.length) f.ok = true; else f.next = dk(addDays(REV[f.lvl])); }
    else { f.lvl = 0; f.next = dk(addDays(1)); }
    f.u = Date.now();
  });
}
async function addTodo(S) {
  const a = new Alert();
  a.title = 'Nouvelle tâche';
  a.addTextField('Ex. : refaire l’exo 4 de méca');
  a.addAction('Pour aujourd’hui');
  a.addAction('Sans date');
  a.addCancelAction('Annuler');
  const r = await a.present();
  const t = a.textFieldValue(0).trim();
  if (r === -1 || !t) return S;
  return mutate(T => { (T.todos = T.todos || []).push({ id: nid(), t, mat: '', due: r === 0 ? today : '', prio: 'normale', done: false, u: Date.now() }); });
}
const toggle = (id, done) => mutate(T => {
  const t = (T.todos || []).find(z => z.id === id);
  if (!t) return false;
  t.done = done == null ? !t.done : done;
  t.doneAt = t.done ? today : null;
  t.u = Date.now();
});

async function preview(S) {
  const modes = Object.keys(W);
  const a = new Alert();
  a.title = 'Aperçu des widgets';
  a.message = 'Écris ce mot dans « Parameter » du widget pour l’avoir sur ton écran.';
  for (const m of modes) a.addAction(m);
  a.addAction('surprise');
  a.addCancelAction('Retour');
  const i = await a.present();
  if (i === -1) return;
  const mode = i < modes.length ? modes[i] : 'surprise';
  const s = new Alert();
  s.title = mode;
  ['Petit', 'Moyen', 'Grand'].forEach(n => s.addAction(n));
  s.addCancelAction('Retour');
  const k = await s.present();
  if (k === -1) return;
  const fam = ['small', 'medium', 'large'][k];
  const w = build({ S, fresh: true }, mode, fam);
  await (k === 0 ? w.presentSmall() : k === 1 ? w.presentMedium() : w.presentLarge());
}

async function app(q) {
  let data = await load();
  if (!data) { await say('QG Prépa', 'Connexion impossible pour le moment. Réessaie avec du réseau.'); return; }
  let S = data.S;
  const act = async f => { try { S = await f(); } catch (e) { await say('Pas enregistré', String(e.message || e)); } };
  if (q.do === 'done' && q.id) {
    const t = (S.todos || []).find(z => z.id === q.id);
    if (t) {
      const a = new Alert();
      a.title = t.done ? 'Décocher ?' : 'C’est fait ?';
      a.message = t.t;
      a.addAction(t.done ? 'Décocher' : 'Cocher');
      a.addCancelAction('Annuler');
      if (await a.present() === 0) await act(() => toggle(t.id, !t.done));
    }
  } else if (q.do === 'add') await act(() => addTodo(S));
  else if (q.do === 'review') await act(() => review(S, q.id));
  else if (q.open === 'erreur') await act(() => review(S));

  const table = new UITable();
  table.showSeparators = true;
  const header = (s, sub) => { const r = new UITableRow(); r.isHeader = true; r.height = 40; const c = r.addText(s, sub); c.titleFont = Font.semiboldSystemFont(15); table.addRow(r); };
  const line = (title, sub, onSelect, dismiss) => {
    const r = new UITableRow();
    r.height = sub ? 54 : 44;
    const c = r.addText(title, sub || null);
    c.titleFont = Font.systemFont(15);
    if (sub) { c.subtitleFont = Font.systemFont(12); c.subtitleColor = Color.gray(); }
    if (onSelect) { r.onSelect = onSelect; r.dismissOnSelect = !!dismiss; }
    table.addRow(r);
  };
  const draw = () => {
    table.removeAllRows();
    const x = derive(S);
    header(`QG Prépa · J-${x.dl}`, `${hm(x.minToday)} de focus aujourd’hui · série ${x.streak} j`);
    header('Aujourd’hui', 'Touche une tâche pour la cocher');
    const todayList = (S.todos || []).filter(t => (!t.done && x.todos.includes(t)) || (t.done && t.doneAt === today));
    for (const t of todayList) line(`${t.done ? '✓' : '○'}  ${t.t}`, [t.mat, t.due && t.due < today ? 'en retard' : ''].filter(Boolean).join(' · '), async () => { await act(() => toggle(t.id)); draw(); });
    if (!todayList.length) line('Rien pour aujourd’hui');
    line('+  Ajouter une tâche', null, async () => { await act(() => addTodo(S)); draw(); });
    header('Réviser', x.errsDue.length ? `${plural(x.errsDue.length, 'erreur')} à revoir` : 'Rien d’urgent');
    line('Revoir une erreur du carnet', null, async () => { await act(() => review(S)); draw(); });
    header('Focus', 'Ouvre le minuteur en plein écran');
    for (const m of [25, 45, 60, 90]) line(`▶  ${m} min`, null, () => Safari.open(siteUrl('focus-' + m)), true);
    header('À venir');
    for (const e of x.events.slice(0, 5)) line(evTitle(e), `${dayWord(e.date)}${e.h ? ' · ' + e.h : ''}`);
    if (!x.events.length) line('Rien de prévu');
    if (x.anki.has) { header('Anki', `Série de ${plural(x.anki.st, 'jour')} · record ${x.anki.rec} j`); line(x.anki.today ? `${plural(x.anki.today, 'carte')} aujourd’hui` : 'Pas encore révisé aujourd’hui', null, () => Safari.open(siteUrl('anki')), true); }
    header('Plus');
    line('Aperçu des widgets', 'Voir chaque widget avant de l’ajouter', async () => { await preview(S); });
    line('Ouvrir le site', null, () => Safari.open(SITE), true);
    line('Se déconnecter', 'Efface le jeton de ce téléphone', async () => { if (Keychain.contains(KC)) Keychain.remove(KC); if (fm.fileExists(cachePath)) fm.remove(cachePath); await say('Déconnecté'); }, true);
    table.reload();
  };
  draw();
  await table.present(false);
}

// ---------- lancement ----------
if (config.runsInWidget || config.runsInAccessoryWidget) {
  const data = await load();
  Script.setWidget(build(data, args.widgetParameter));
} else {
  await app(args.queryParameters || {});
}
Script.complete();
