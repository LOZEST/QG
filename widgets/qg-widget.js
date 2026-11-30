// QG Prépa — widget pour l'app Scriptable (iPhone, iPad, et bureau du Mac via macOS Sonoma)
// Première fois : lance ce script dans Scriptable et connecte-toi avec ton compte QG Prépa.
// Le mot de passe n'est pas enregistré : seul un jeton de connexion est gardé dans le trousseau.
// Paramètre du widget (facultatif) : "taches" ou "planning" pour choisir le contenu du widget moyen.

const SB = 'https://wspfnbihagzlwpzefpfi.supabase.co';
const KEY = 'sb_publishable_w1HqdI560J5vXiCb3M7gOw_hG8AEqDG';
const SITE = 'https://lozest.github.io/QG/';
const KC = 'qgprepa-session';

const C = {
  bg: Color.dynamic(new Color('#ffffff'), new Color('#141414')),
  ink: Color.dynamic(new Color('#151515'), new Color('#ececec')),
  mute: Color.dynamic(new Color('#8b8b8b'), new Color('#8f8f8f')),
  line: Color.dynamic(new Color('#ececec'), new Color('#2a2a2a')),
  red: Color.dynamic(new Color('#b42318'), new Color('#f97066')),
};
const pad = n => String(n).padStart(2, '0');
const dk = d => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const JOURS = ['dim.', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.'];
const today = dk(new Date());
const tomorrow = dk(new Date(Date.now() + 864e5));

// ---------- connexion ----------
function session() { return Keychain.contains(KC) ? JSON.parse(Keychain.get(KC)) : null; }
function keep(r, email) {
  const old = session() || {};
  Keychain.set(KC, JSON.stringify({ access: r.access_token, refresh: r.refresh_token, exp: Date.now() + (r.expires_in || 3600) * 1000, email: email || old.email }));
}
async function post(path, body) {
  const q = new Request(SB + path);
  q.method = 'POST';
  q.headers = { apikey: KEY, 'Content-Type': 'application/json' };
  q.body = JSON.stringify(body);
  try { return await q.loadJSON(); } catch (e) { return {}; }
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
  a.addTextField('E-mail', s && s.email || '');
  a.addSecureTextField('Mot de passe');
  a.addAction('Se connecter');
  a.addCancelAction('Annuler');
  if (await a.present() === -1) return null;
  const email = a.textFieldValue(0).trim();
  const r = await post('/auth/v1/token?grant_type=password', { email, password: a.textFieldValue(1) });
  if (!r.access_token) {
    const e = new Alert();
    e.title = 'Connexion impossible';
    e.message = 'Vérifie ton e-mail et ton mot de passe.';
    e.addAction('OK');
    await e.present();
    return null;
  }
  keep(r, email);
  return r.access_token;
}

// ---------- données (avec copie hors ligne) ----------
const fm = FileManager.local();
const cachePath = fm.joinPath(fm.documentsDirectory(), 'qgprepa-cache.json');
async function load() {
  const t = await token();
  if (t) {
    const q = new Request(SB + '/rest/v1/qg_state?select=data');
    q.headers = { apikey: KEY, Authorization: 'Bearer ' + t };
    try {
      const j = await q.loadJSON();
      if (Array.isArray(j) && j[0] && j[0].data) { fm.writeString(cachePath, JSON.stringify(j[0].data)); return { S: j[0].data, fresh: true }; }
    } catch (e) {}
  }
  if (fm.fileExists(cachePath)) return { S: JSON.parse(fm.readString(cachePath)), fresh: false };
  return null;
}

function summary(S) {
  const set = S.set || {};
  const dl = Math.round((new Date((set.concours || '2027-03-01') + 'T00:00') - new Date(today + 'T00:00')) / 864e5);
  const todos = (S.todos || []).filter(t => !t.done && ((t.due && t.due <= today) || (!t.due && t.prio === 'haute')));
  const events = (S.events || []).filter(e => e.date >= today && e.type !== 'SI')
    .sort((a, b) => (a.date + (a.h || '')).localeCompare(b.date + (b.h || '')));
  const errs = (S.errs || []).filter(e => !e.ok && e.next <= today).length;
  return { dl, cname: set.cname || '', todos, events, errs };
}
const evTitle = e => `${e.type === 'Colle' ? 'Khôlle' : e.type} ${e.mat || ''}`.trim();
function when(e) {
  const d = new Date(e.date + 'T12:00');
  const day = e.date === today ? 'Auj.' : e.date === tomorrow ? 'Demain' : `${JOURS[d.getDay()]} ${d.getDate()}`;
  return e.h ? `${day} ${e.h}` : day;
}
const late = t => t.due && t.due < today;

// ---------- dessin ----------
function text(stack, s, size, color, weight) {
  const t = stack.addText(s);
  t.font = weight === 'bold' ? Font.semiboldSystemFont(size) : weight === 'light' ? Font.lightSystemFont(size) : Font.systemFont(size);
  t.textColor = color || C.ink;
  t.lineLimit = 1;
  return t;
}
function countdown(stack, x, big) {
  const row = stack.addStack();
  row.layoutHorizontally();
  row.bottomAlignContent();
  text(row, x.dl > 0 ? `J-${x.dl}` : 'Jour J', big ? 34 : 22, C.ink, 'light');
  stack.addSpacer(1);
  text(stack, x.cname, 11, C.mute);
}
function eventsList(stack, x, n) {
  if (!x.events.length) { text(stack, 'Rien de prévu', 13, C.mute); return; }
  for (const e of x.events.slice(0, n)) {
    const row = stack.addStack();
    row.layoutHorizontally();
    text(row, evTitle(e), 13, e.type === 'DS' || e.type === 'Concours blanc' ? C.red : C.ink, 'bold');
    row.addSpacer();
    text(row, when(e), 12, C.mute);
    stack.addSpacer(3);
  }
}
function todosList(stack, x, n) {
  if (!x.todos.length) { text(stack, 'Rien pour aujourd’hui', 13, C.mute); return; }
  for (const t of x.todos.slice(0, n)) {
    const row = stack.addStack();
    row.layoutHorizontally();
    row.centerAlignContent();
    text(row, '○ ', 12, C.mute);
    text(row, t.t, 13, late(t) ? C.red : C.ink);
    stack.addSpacer(3);
  }
  if (x.todos.length > n) text(stack, `+ ${x.todos.length - n} autre${x.todos.length - n > 1 ? 's' : ''}`, 11, C.mute);
}
function label(stack, s) { text(stack, s.toUpperCase(), 10, C.mute, 'bold'); stack.addSpacer(4); }

function build(data) {
  const w = new ListWidget();
  w.backgroundColor = C.bg;
  w.url = SITE;
  w.refreshAfterDate = new Date(Date.now() + 15 * 60000);
  const fam = config.widgetFamily || 'medium';
  if (!data) {
    if (fam.startsWith('accessory')) { text(w, 'QG Prépa', 12); return w; }
    text(w, 'QG Prépa', 15, C.ink, 'bold');
    w.addSpacer(6);
    text(w, 'Ouvre Scriptable et lance le script pour te connecter.', 12, C.mute).lineLimit = 3;
    return w;
  }
  const x = summary(data.S), next = x.events[0];
  if (fam === 'accessoryInline') { text(w, `J-${x.dl}${next ? ' · ' + evTitle(next) + ' ' + when(next) : ''}`, 12); return w; }
  if (fam === 'accessoryCircular') { text(w, `J-${x.dl}`, 14, null, 'bold').centerAlignText(); return w; }
  if (fam === 'accessoryRectangular') {
    text(w, `J-${x.dl} · ${x.todos.length} tâche${x.todos.length > 1 ? 's' : ''}`, 13, null, 'bold');
    if (next) { text(w, evTitle(next), 12); text(w, when(next), 12); }
    return w;
  }
  w.setPadding(14, 14, 14, 14);
  if (fam === 'small') {
    countdown(w, x, true);
    w.addSpacer();
    if (next) { text(w, evTitle(next), 13, next.type === 'DS' ? C.red : C.ink, 'bold'); text(w, when(next), 12, C.mute); }
    w.addSpacer(4);
    text(w, `${x.todos.length} tâche${x.todos.length > 1 ? 's' : ''} aujourd’hui`, 11, C.mute);
    return w;
  }
  if (fam === 'medium') {
    const p = (args.widgetParameter || '').toLowerCase();
    const row = w.addStack();
    row.layoutHorizontally();
    const left = row.addStack();
    left.layoutVertically();
    left.size = new Size(105, 0);
    countdown(left, x, true);
    left.addSpacer();
    if (x.errs) text(left, `${x.errs} erreur${x.errs > 1 ? 's' : ''} à revoir`, 11, C.mute);
    row.addSpacer(12);
    const right = row.addStack();
    right.layoutVertically();
    if (p === 'planning') { label(right, 'À venir'); eventsList(right, x, 4); }
    else if (p === 'taches') { label(right, 'Aujourd’hui'); todosList(right, x, 5); }
    else { label(right, 'Aujourd’hui'); todosList(right, x, 2); right.addSpacer(6); label(right, 'À venir'); eventsList(right, x, 2); }
    return w;
  }
  // grand widget
  countdown(w, x, true);
  w.addSpacer(12);
  label(w, 'Aujourd’hui');
  todosList(w, x, 5);
  w.addSpacer(10);
  label(w, 'À venir');
  eventsList(w, x, 5);
  w.addSpacer();
  const foot = w.addStack();
  if (x.errs) text(foot, `${x.errs} erreur${x.errs > 1 ? 's' : ''} à revoir · `, 11, C.mute);
  text(foot, data.fresh ? 'à jour' : 'hors ligne', 11, C.mute);
  return w;
}

const data = await load();
const widget = build(data);
if (config.runsInWidget) Script.setWidget(widget);
else await widget.presentMedium();
Script.complete();
