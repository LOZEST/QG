if (typeof ObjC !== 'undefined') { ObjC.import('Foundation'); ObjC.import('AppKit'); }
// QG Sync — pont entre QG Prépa (site) et Calendrier / Rappels d'Apple.
// Appelé par le site via qgsync://sync?d=<données>, renvoie le résultat au site via #sync=<données>.
const CAL = 'Prépa', LIST = 'Prépa';

function pad(n) { return (n < 10 ? '0' : '') + n; }
function P(s) { const a = s.split('T'), d = a[0].split('-').map(Number), t = (a[1] || '00:00').split(':').map(Number); return new Date(d[0], d[1] - 1, d[2], t[0], t[1]); }
function F(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()); }
function keyOf(s) { const m = /qg:([A-Za-z0-9_-]+)/.exec(s || ''); return m ? m[1] : null; }
function strip(s) { return String(s || '').replace(/\n?qg:[A-Za-z0-9_-]+/g, '').trim(); }
function newKey() { return 'a' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6); }
function T(d) { return d ? d.getTime() : 0; }
// base64 (UTF-8) — ObjC sous macOS, Buffer pour les tests
function b64dec(b) { b = String(b).replace(/-/g, '+').replace(/_/g, '/'); while (b.length % 4) b += '=';
  if (typeof $ !== 'undefined' && $.NSData) { const d = $.NSData.alloc.initWithBase64EncodedStringOptions(b, 0); return $.NSString.alloc.initWithDataEncoding(d, 4).js; }
  return Buffer.from(b, 'base64').toString('utf8'); }
function b64enc(t) { if (typeof $ !== 'undefined' && $.NSString) return $.NSString.alloc.initWithUTF8String(t).dataUsingEncoding(4).base64EncodedStringWithOptions(0).js.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  return Buffer.from(t, 'utf8').toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); }

function getCal(C) {
  let cs = C.calendars.whose({ name: CAL })(); if (cs.length) return cs[0];
  try { C.calendars.push(C.Calendar({ name: CAL })); cs = C.calendars.whose({ name: CAL })(); if (cs.length) return cs[0]; } catch (e) {}
  throw new Error('crée un calendrier « Prépa » dans Calendrier puis relance');
}
function getList(R) {
  let ls = R.lists.whose({ name: LIST })(); if (ls.length) return ls[0];
  try { R.lists.push(R.List({ name: LIST })); ls = R.lists.whose({ name: LIST })(); if (ls.length) return ls[0]; } catch (e) {}
  throw new Error('crée une liste « Prépa » dans Rappels puis relance');
}

function syncRems(D, out) {
  const R = Application('Reminders'), list = getList(R);
  const refs = list.reminders(), n = refs.length;
  const names = n ? list.reminders.name() : [], bodies = n ? list.reminders.body() : [], comp = n ? list.reminders.completed() : [],
        dues = n ? list.reminders.dueDate() : [], mods = n ? list.reminders.modificationDate() : [];
  const byKey = {};
  for (let i = 0; i < n; i++) {
    let k = keyOf(bodies[i]);
    if (!k) { if (comp[i]) continue; k = newKey(); try { refs[i].body = (bodies[i] ? bodies[i] + '\n' : '') + 'qg:' + k; } catch (e) {} mods[i] = new Date(); }
    byKey[k] = i;
  }
  for (const k of (D.delRems || [])) if (k in byKey) { try { R.delete(refs[byKey[k]]); } catch (e) {} delete byKey[k]; }
  const created = [];
  for (const s of (D.rems || [])) {
    const i = byKey[s.key];
    if (i == null) {
      if (s.synced || s.done) continue;
      const p = { name: s.title, body: 'qg:' + s.key };
      if (s.due) { p.dueDate = P(s.due); p.remindMeDate = P(s.due); }
      try { list.reminders.push(R.Reminder(p)); created.push({ key: s.key, title: s.title, due: s.due || '', done: false, mod: Date.now() }); } catch (e) { out.err.push('Rappel « ' + s.title + ' » : ' + e.message); }
      continue;
    }
    if ((s.u || 0) > T(mods[i])) {
      const r = refs[i];
      try {
        if (names[i] !== s.title) { r.name = s.title; names[i] = s.title; }
        if (s.due) { const d = P(s.due); if (T(dues[i]) !== d.getTime()) { r.dueDate = d; r.remindMeDate = d; dues[i] = d; } }
        if (!!comp[i] !== !!s.done) { r.completed = !!s.done; comp[i] = !!s.done; }
        mods[i] = new Date();
      } catch (e) {}
    }
  }
  out.rems = created;
  for (const k in byKey) { const i = byKey[k]; out.rems.push({ key: k, title: names[i], due: dues[i] ? F(dues[i]) : '', done: !!comp[i], mod: T(mods[i]) }); }
}

function syncCal(D, out) {
  const C = Application('Calendar'), cal = getCal(C);
  const from = new Date(); from.setHours(0, 0, 0, 0); from.setDate(from.getDate() - 7); from.setMinutes(-1); // inclut les événements du jour limite à 00:00
  const W = cal.events.whose({ startDate: { '>': from } });
  const refs = W(), n = refs.length;
  const sums = n ? W.summary() : [], starts = n ? W.startDate() : [], ends = n ? W.endDate() : [], alld = n ? W.alldayEvent() : [],
        descs = n ? W.description() : [], locs = n ? W.location() : [], mods = n ? W.stampDate() : [];
  const byKey = {};
  for (let i = 0; i < n; i++) {
    let k = keyOf(descs[i]);
    if (!k) { k = newKey(); try { refs[i].description = (descs[i] ? descs[i] + '\n' : '') + 'qg:' + k; } catch (e) {} mods[i] = new Date(); }
    byKey[k] = i;
  }
  for (const k of (D.delEvents || [])) if (k in byKey) { try { C.delete(refs[byKey[k]]); } catch (e) {} delete byKey[k]; }
  const created = [];
  for (const s of (D.events || [])) {
    const i = byKey[s.key];
    if (i == null) {
      if (s.synced) continue;
      try {
        const ev = C.Event({ summary: s.title, startDate: P(s.start), endDate: P(s.end), alldayEvent: !!s.allDay, location: s.loc || '', description: (s.desc ? s.desc + '\n' : '') + 'qg:' + s.key });
        cal.events.push(ev);
        if (s.alarm != null) { try { ev.displayAlarms.push(C.DisplayAlarm({ triggerInterval: s.alarm })); } catch (e) {} }
        created.push({ key: s.key, title: s.title, start: s.start, end: s.end, allDay: !!s.allDay, loc: s.loc || '', desc: s.desc || '', mod: Date.now() });
      } catch (e) { out.err.push('Événement « ' + s.title + ' » : ' + e.message); }
      continue;
    }
    if ((s.u || 0) > T(mods[i])) {
      const r = refs[i];
      try {
        if (sums[i] !== s.title) { r.summary = s.title; sums[i] = s.title; }
        const ns = P(s.start), ne = P(s.end);
        if (!!alld[i] !== !!s.allDay) { r.alldayEvent = !!s.allDay; alld[i] = !!s.allDay; }
        if (T(starts[i]) !== ns.getTime() || T(ends[i]) !== ne.getTime()) {
          r.endDate = new Date(Math.max(T(ends[i]), ne.getTime())); r.startDate = ns; r.endDate = ne; starts[i] = ns; ends[i] = ne;
        }
        if ((locs[i] || '') !== (s.loc || '')) { r.location = s.loc || ''; locs[i] = s.loc || ''; }
        if (strip(descs[i]) !== (s.desc || '')) { r.description = (s.desc ? s.desc + '\n' : '') + 'qg:' + s.key; descs[i] = s.desc || ''; }
        mods[i] = new Date();
      } catch (e) {}
    }
  }
  out.events = created;
  for (const k in byKey) { const i = byKey[k]; out.events.push({ key: k, title: sums[i], start: F(starts[i]), end: F(ends[i]), allDay: !!alld[i], loc: locs[i] || '', desc: strip(descs[i]), mod: T(mods[i]) }); }
}

function clipGet() {
  if (typeof $ === 'undefined' || !$.NSPasteboard) return '';
  const t = $.NSPasteboard.generalPasteboard.stringForType($.NSPasteboardTypeString); return t && !t.isNil() ? t.js : '';
}
function clipClear() { try { const pb = $.NSPasteboard.generalPasteboard; pb.clearContents; pb.setStringForType($(''), $.NSPasteboardTypeString); } catch (e) {} }
function openURL(u) {
  try { if ($.NSWorkspace.sharedWorkspace.openURL($.NSURL.URLWithString($(u)))) return ''; } catch (e) {}
  try { const a = Application.currentApplication(); a.includeStandardAdditions = true; a.doShellScript("/usr/bin/open '" + u.replace(/'/g, '') + "'"); return ''; } catch (e) {}
  return 'ERREUR: impossible de rouvrir le site';
}
function handle(url) {
  let D = {}, back = 'https://lozest.github.io/QG/';
  const out = { v: 1, rems: null, events: null, err: [] };
  try {
    let raw = String(url).split('?d=')[1];
    if (!raw) { const c = clipGet(); if (c.indexOf('QGSYNC1:') === 0) { raw = c.slice(8); clipClear(); } }
    D = raw ? JSON.parse(b64dec(raw)) : {}; if (D.back && /^https:\/\//.test(D.back)) back = D.back; } catch (e) { out.err.push('Données illisibles'); }
  if (!D.rems && !D.events && !out.err.length) out.err.push('QG Sync fonctionne, mais aucune donnée reçue');
  if (D.rems) { try { syncRems(D, out); } catch (e) { out.err.push('Rappels : ' + e.message); } }
  if (D.events) { try { syncCal(D, out); } catch (e) { out.err.push('Calendrier : ' + e.message); } }
  return back.split('#')[0] + '#sync=' + b64enc(JSON.stringify(out));
}
// Ouvre directement le site avec le résultat (pas de long texte côté AppleScript).
function handleAndOpen(url) { const u = handle(url); return (typeof $ !== 'undefined' && typeof ObjC !== 'undefined') ? openURL(u) : u; }

function setup() {
  let msg = 'QG Sync est prêt.';
  try { getList(Application('Reminders')); } catch (e) { msg += '\nRappels : ' + e.message; }
  try { getCal(Application('Calendar')); } catch (e) { msg += '\nCalendrier : ' + e.message; }
  return msg + '\n\nLance la synchro depuis le site QG Prépa.';
}

// Appelé par l'app QG Sync : osascript -l JavaScript qgsync.js [url]
// Renvoie l'adresse à rouvrir dans le navigateur, ou le message d'installation.
function run(argv) { return (argv && argv.length && argv[0]) ? handleAndOpen(argv[0]) : setup(); }
