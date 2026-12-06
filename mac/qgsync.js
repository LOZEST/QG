if (typeof ObjC !== 'undefined') { ObjC.import('Foundation'); ObjC.import('AppKit'); }
// QG Sync — pont entre QG Prépa (site) et Calendrier / Rappels d'Apple.
// Modes :
//   osascript -l JavaScript qgsync.js --file données.json   → synchro, renvoie le résultat en JSON (utilisé par l'agent)
//   osascript -l JavaScript qgsync.js qgsync://sync          → synchro via le presse-papiers puis rouvre le site (secours)
//   osascript -l JavaScript qgsync.js                        → prépare les calendriers et listes (installation)
const LEGACY = 'Prépa';
const CALS = ['Prépa · École', 'Prépa · DS', 'Prépa · Autres'];
const LISTS = ['Prépa · Tâches', 'Prépa · Rappels'];

function pad(n) { return (n < 10 ? '0' : '') + n; }
function P(s) { const a = s.split('T'), d = a[0].split('-').map(Number), t = (a[1] || '00:00').split(':').map(Number); return new Date(d[0], d[1] - 1, d[2], t[0], t[1]); }
function F(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()); }
function keyOf(s) { const m = /qg:([A-Za-z0-9_-]+)/.exec(s || ''); return m ? m[1] : null; }
function strip(s) { return String(s || '').replace(/\n?qg:[A-Za-z0-9_-]+/g, '').trim(); }
function newKey() { return 'a' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6); }
function T(d) { return d ? d.getTime() : 0; }
const T0 = Date.now(), BUDGET = 90000; // au-delà, on s'arrête proprement et la suite se fera à la synchro suivante
function late() { return Date.now() - T0 > BUDGET; }
function b64dec(b) { b = String(b).replace(/-/g, '+').replace(/_/g, '/'); while (b.length % 4) b += '=';
  if (typeof ObjC !== 'undefined') { const d = $.NSData.alloc.initWithBase64EncodedStringOptions(b, 0); return $.NSString.alloc.initWithDataEncoding(d, 4).js; }
  return Buffer.from(b, 'base64').toString('utf8'); }
function b64enc(t) { const s = (typeof ObjC !== 'undefined') ? $.NSString.alloc.initWithUTF8String(t).dataUsingEncoding(4).base64EncodedStringWithOptions(0).js : Buffer.from(t, 'utf8').toString('base64');
  return s.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); }

function getCal(C, name, create) {
  let cs = C.calendars.whose({ name: name })(); if (cs.length) return cs[0]; if (!create) return null;
  try { C.calendars.push(C.Calendar({ name: name })); cs = C.calendars.whose({ name: name })(); if (cs.length) return cs[0]; } catch (e) {}
  throw new Error('crée le calendrier « ' + name + ' » dans Calendrier puis relance');
}
function getList(R, name, create) {
  let ls = R.lists.whose({ name: name })(); if (ls.length) return ls[0]; if (!create) return null;
  try { R.lists.push(R.List({ name: name })); ls = R.lists.whose({ name: name })(); if (ls.length) return ls[0]; } catch (e) {}
  throw new Error('crée la liste « ' + name + ' » dans Rappels puis relance');
}

function syncRems(D, out) {
  const R = Application('Reminders'), lists = {};
  const names = Array.from(new Set((D.remLists || LISTS).concat((D.rems || []).map(s => s.list))));
  for (const n of names) lists[n] = getList(R, n, true);
  // anciennes listes à vider dans la liste actuelle
  const legs = (D.legacyLists || []).concat([LEGACY]).filter(n => names.indexOf(n) < 0);
  for (const n of legs) { const l = getList(R, n, false); if (l) lists[n] = l; }
  const isLeg = ln => legs.indexOf(ln) >= 0;
  const items = {};
  for (const ln in lists) {
    const L = lists[ln], refs = L.reminders(), n = refs.length; if (!n) continue;
    const nm = L.reminders.name(), bd = L.reminders.body(), cp = L.reminders.completed(), du = L.reminders.dueDate(), md = L.reminders.modificationDate();
    for (let i = 0; i < n; i++) {
      let k = keyOf(bd[i]), mod = md[i];
      if (!k) { if (cp[i]) continue; k = newKey(); try { refs[i].body = (bd[i] ? bd[i] + '\n' : '') + 'qg:' + k; } catch (e) {} mod = new Date(); }
      const cur = { ln: ln, ref: refs[i], name: nm[i], comp: !!cp[i], due: du[i] || null, mod: T(mod) }, prev = items[k];
      if (prev) { // même élément en double (synchro interrompue) : on garde celui de la nouvelle liste
        const keepCur = isLeg(prev.ln) && !isLeg(ln), drop = keepCur ? prev : cur;
        if (cur.comp || prev.comp) (keepCur ? cur : prev).comp = true;
        try { R.delete(drop.ref); } catch (e) {} if (keepCur) items[k] = cur; continue;
      }
      items[k] = cur;
    }
  }
  for (const k of (D.delRems || [])) if (items[k]) { try { R.delete(items[k].ref); } catch (e) {} delete items[k]; }
  const make = (ln, key, title, due, done) => {
    const p = { name: title, body: 'qg:' + key, completed: !!done }; if (due) { p.dueDate = P(due); p.remindMeDate = P(due); }
    lists[ln].reminders.push(R.Reminder(p));
    return { ln: ln, ref: null, name: title, comp: !!done, due: due ? P(due) : null, mod: Date.now() };
  };
  for (const s of (D.rems || [])) {
    if (late()) { out.partial = true; break; }
    const it = items[s.key], target = lists[s.list] ? s.list : names[0];
    try {
      if (!it) { if (!s.synced && !s.done) items[s.key] = make(target, s.key, s.title, s.due, false); continue; }
      if (isLeg(it.ln) && it.ln !== target) {               // ancienne liste → liste actuelle
        const apple = it.mod > (s.u || 0), title = apple ? it.name : s.title, due = apple ? (it.due ? F(it.due) : s.due) : s.due;
        const nu = make(target, s.key, title, due, it.comp || s.done); try { R.delete(it.ref); } catch (e) {} items[s.key] = nu; continue;
      }
      if ((s.u || 0) > it.mod) {
        const r = it.ref;
        if (it.name !== s.title) { r.name = s.title; it.name = s.title; }
        if (s.due) { const d = P(s.due); if (T(it.due) !== d.getTime()) { r.dueDate = d; r.remindMeDate = d; it.due = d; } }
        if (it.comp !== !!s.done) { r.completed = !!s.done; it.comp = !!s.done; }
        it.mod = Date.now();
      }
    } catch (e) { out.err.push('Rappel « ' + s.title + ' » : ' + e.message); }
  }
  out.rems = [];
  for (const k in items) { const it = items[k]; out.rems.push({ key: k, title: it.name, due: it.due ? F(it.due) : '', done: it.comp, mod: it.mod, list: it.ln }); }
}

function syncCal(D, out) {
  const C = Application('Calendar'), cals = {};
  const names = Array.from(new Set((D.calNames || CALS).concat((D.events || []).map(s => s.cal))));
  if (D.reset) { // grand ménage : on vide les calendriers Prépa (une commande par calendrier, sans les supprimer)
    for (const n of names.concat([LEGACY])) { const c = getCal(C, n, false); if (c) { try { C.delete(c.events); } catch (e) { out.err.push('Ménage « ' + n + ' » : ' + e.message); } } }
    out.reset = true;
  }
  for (const n of names) cals[n] = getCal(C, n, true);
  const leg = names.indexOf(LEGACY) < 0 ? getCal(C, LEGACY, false) : null; if (leg) cals[LEGACY] = leg;
  const from = D.from ? P(D.from + 'T00:00') : (() => { const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() - 7); return d; })(); from.setMinutes(-1);
  const to = D.to ? P(D.to + 'T00:00') : new Date(from.getTime() + 60 * 864e5);
  const items = {};
  for (const cn in cals) {
    const W = cals[cn].events.whose({ _and: [{ startDate: { '>': from } }, { startDate: { '<': to } }] }), refs = W(), n = refs.length; if (!n) continue;
    const su = W.summary(), st = W.startDate(), en = W.endDate(), ad = W.alldayEvent(), de = W.description(), lo = W.location(), md = W.stampDate();
    for (let i = 0; i < n; i++) {
      let k = keyOf(de[i]), mod = md[i];
      if (!k) { k = newKey(); try { refs[i].description = (de[i] ? de[i] + '\n' : '') + 'qg:' + k; } catch (e) {} mod = new Date(); }
      const cur = { cn: cn, ref: refs[i], title: su[i], start: st[i], end: en[i], allDay: !!ad[i], desc: strip(de[i]), loc: lo[i] || '', mod: T(mod) }, prev = items[k];
      if (prev) { // même événement en double (synchro interrompue) : on garde celui du nouveau calendrier
        const keepCur = prev.cn === LEGACY && cn !== LEGACY;
        try { C.delete((keepCur ? prev : cur).ref); } catch (e) {} if (keepCur) items[k] = cur; continue;
      }
      items[k] = cur;
    }
  }
  for (const k of (D.delEvents || [])) if (items[k]) { try { C.delete(items[k].ref); } catch (e) {} delete items[k]; }
  const make = (cn, key, v, alarm) => {
    const ev = C.Event({ summary: v.title, startDate: P(v.start), endDate: P(v.end), alldayEvent: !!v.allDay, location: v.loc || '', description: (v.desc ? v.desc + '\n' : '') + 'qg:' + key });
    cals[cn].events.push(ev);
    if (alarm != null) { try { ev.displayAlarms.push(C.DisplayAlarm({ triggerInterval: alarm })); } catch (e) {} }
    return { cn: cn, ref: ev, title: v.title, start: P(v.start), end: P(v.end), allDay: !!v.allDay, desc: v.desc || '', loc: v.loc || '', mod: Date.now() };
  };
  for (const s of (D.events || [])) {
    if (late()) { out.partial = true; break; }
    const it = items[s.key], target = cals[s.cal] ? s.cal : names[0];
    try {
      if (!it) { if (!s.synced) items[s.key] = make(target, s.key, s, s.alarm); continue; }
      const apple = it.mod > (s.u || 0);
      if (it.cn !== target && (it.cn === LEGACY || !apple)) {   // changement de calendrier décidé par le site, ou migration
        const v = apple ? { title: it.title, start: F(it.start), end: F(it.end), allDay: it.allDay, loc: it.loc, desc: it.desc } : s;
        const nu = make(target, s.key, v, s.alarm); try { C.delete(it.ref); } catch (e) {} items[s.key] = nu; continue;
      }
      if (!apple) {
        const r = it.ref, ns = P(s.start), ne = P(s.end);
        if (it.title !== s.title) { r.summary = s.title; it.title = s.title; }
        if (it.allDay !== !!s.allDay) { r.alldayEvent = !!s.allDay; it.allDay = !!s.allDay; }
        if (T(it.start) !== ns.getTime() || (!s.allDay && T(it.end) !== ne.getTime())) {
          r.endDate = new Date(Math.max(T(it.end), ne.getTime())); r.startDate = ns; r.endDate = ne; it.start = ns; it.end = ne;
        }
        if (it.loc !== (s.loc || '')) { r.location = s.loc || ''; it.loc = s.loc || ''; }
        if (it.desc !== (s.desc || '')) { r.description = (s.desc ? s.desc + '\n' : '') + 'qg:' + s.key; it.desc = s.desc || ''; }
        it.mod = Date.now();
      }
    } catch (e) { out.err.push('Événement « ' + s.title + ' » : ' + e.message); }
  }
  out.events = [];
  for (const k in items) { const it = items[k]; out.events.push({ key: k, title: it.title, start: F(it.start), end: F(it.end), allDay: it.allDay, loc: it.loc, desc: it.desc, mod: it.mod, cal: it.cn }); }
}

// Calendrier et Rappels : si la synchro a dû les ouvrir, on les referme à la fin.
function running(name) { try { return Application(name).running(); } catch (e) { return true; } }
function quitIfOpened(name, was) { if (was) return; try { Application(name).quit(); } catch (e) {} }

function syncAll(D) {
  const wasR = running('Reminders'), wasC = running('Calendar');
  try { return syncAll0(D); } finally { quitIfOpened('Reminders', wasR); quitIfOpened('Calendar', wasC); }
}

function syncAll0(D) {
  const out = { v: 3, rems: null, events: null, err: [] };
  // une page ouverte avant la mise à jour ne doit rien modifier : on lui demande de se recharger
  if ((D.rems || D.events) && !D.from && !(D.rems && D.rems.length === 0 && D.events && D.events.length === 0)) { out.err.push('Page obsolète : recharge la page (Cmd + R)'); return out; }
  out.from = D.from || null; out.to = D.to || null;
  out.ms = {}; let t = Date.now();
  if (D.rems) { try { syncRems(D, out); } catch (e) { out.rems = null; out.err.push('Rappels : ' + e.message); } out.ms.rems = Date.now() - t; t = Date.now(); }
  if (D.events) { try { syncCal(D, out); } catch (e) { out.events = null; out.err.push('Calendrier : ' + e.message); } out.ms.cal = Date.now() - t; }
  return out;
}

// --- mode secours : lien qgsync:// + presse-papiers ---
function clipGet() { if (typeof ObjC === 'undefined') return ''; const t = $.NSPasteboard.generalPasteboard.stringForType($.NSPasteboardTypeString); return t && !t.isNil() ? t.js : ''; }
function clipClear() { try { const pb = $.NSPasteboard.generalPasteboard; pb.clearContents; pb.setStringForType($(''), $.NSPasteboardTypeString); } catch (e) {} }
function openURL(u) {
  try { if ($.NSWorkspace.sharedWorkspace.openURL($.NSURL.URLWithString($(u)))) return ''; } catch (e) {}
  try { const a = Application.currentApplication(); a.includeStandardAdditions = true; a.doShellScript("/usr/bin/open '" + u.replace(/'/g, '') + "'"); return ''; } catch (e) {}
  return 'ERREUR: impossible de rouvrir le site';
}
function handle(url) {
  let D = {}, back = 'https://lozest.github.io/QG/', out;
  try {
    let raw = String(url).split('?d=')[1];
    if (!raw) { const c = clipGet(); if (c.indexOf('QGSYNC1:') === 0) { raw = c.slice(8); clipClear(); } }
    D = raw ? JSON.parse(b64dec(raw)) : {}; if (D.back && /^https?:\/\//.test(D.back)) back = D.back;
  } catch (e) {}
  out = (D.rems || D.events) ? syncAll(D) : { v: 2, rems: null, events: null, err: ['QG Sync fonctionne, mais aucune donnée reçue'] };
  return back.split('#')[0] + '#sync=' + b64enc(JSON.stringify(out));
}
function readFile(p) { return (typeof ObjC !== 'undefined') ? $.NSString.stringWithContentsOfFileEncodingError($(p), 4, null).js : require('fs').readFileSync(p, 'utf8'); }

function setup() {
  return JSON.stringify(syncAll({ rems: [], events: [], remLists: LISTS, calNames: CALS }));
}

function run(argv) {
  argv = argv || [];
  if (argv[0] === '--file') return JSON.stringify(syncAll(JSON.parse(readFile(argv[1]))));
  if (argv[0]) { const u = handle(argv[0]); return (typeof ObjC !== 'undefined') ? openURL(u) : u; }
  return setup();
}
