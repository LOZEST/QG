"""QG Sync — récupération des notes (École Directe et +PLUS), lu par l'agent à chaque demande.

Les identifiants restent dans le trousseau du Mac (rangés par « Identifiants notes.command »).
Ce fichier ne les écrit nulle part et ne les renvoie jamais au site : seules les notes repartent.

run(body, store) → dict
  body = {"src": "ed" | "plus", "answer": <réponse à une question de sécurité>, "reset": bool}
  store = dict gardé en mémoire par l'agent entre deux appels (session en cours)
Réponses : {"ok": True, "grades": [...]} ou {"ok": True, "pages": [...]}
           {"need": "qcm", "question": str, "choices": [str]}   (École Directe, question de sécurité)
           {"need": "code", "question": str}                    (+PLUS, code de vérification)
           {"need": "creds", "err": str}                        (identifiants absents)
           {"err": str}
"""
import base64, hashlib, html, http.cookiejar, json, os, re, ssl, subprocess, time, urllib.error, urllib.parse, urllib.request
from html.parser import HTMLParser

SVC_ED = 'QG Prépa · École Directe'
SVC_ED_FA = 'QG Prépa · École Directe (appareil)'
SVC_PLUS = 'QG Prépa · +PLUS'
ED_API = os.environ.get('QG_ED_API', 'https://api.ecoledirecte.com/v3')
ED_VER = os.environ.get('QG_ED_VERSION', '4.75.0')
PLUS = os.environ.get('QG_PLUS_URL', 'https://lazaristes.prepas-plus.fr')
UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15'
SECURITY = os.environ.get('QG_SECURITY', '/usr/bin/security')
TIMEOUT = 25


class Stop(Exception):
    """Fin normale avec un message pour le site."""
    def __init__(self, res):
        super().__init__(res.get('err', ''))
        self.res = res


# ---------- trousseau ----------
def keychain(svc):
    """(identifiant, mot de passe) rangés dans le trousseau, ou (None, None)."""
    try:
        meta = subprocess.run([SECURITY, 'find-generic-password', '-s', svc], capture_output=True, text=True, timeout=15)
        if meta.returncode != 0:
            return None, None
        m = re.search(r'"acct"<blob>=(?:"(.*)"|0x([0-9A-Fa-f]+))', meta.stdout)
        acct = (m.group(1) if m.group(1) is not None else bytes.fromhex(m.group(2)).decode('utf-8', 'replace')) if m else ''
        pw = subprocess.run([SECURITY, 'find-generic-password', '-s', svc, '-w'], capture_output=True, text=True, timeout=15)
        if pw.returncode != 0:
            return None, None
        return acct, pw.stdout.rstrip('\n')
    except (OSError, subprocess.TimeoutExpired):
        return None, None


def keychain_save(svc, acct, secret):
    subprocess.run([SECURITY, 'add-generic-password', '-U', '-a', acct, '-s', svc, '-l', svc, '-T', SECURITY, '-w', secret],
                   capture_output=True, timeout=15)


def keychain_delete(svc):
    for _ in range(5):
        if subprocess.run([SECURITY, 'delete-generic-password', '-s', svc], capture_output=True, timeout=15).returncode != 0:
            break


# ---------- HTTP ----------
def ssl_context():
    for ca in ('/etc/ssl/cert.pem', '/private/etc/ssl/cert.pem'):
        if os.path.exists(ca):
            try:
                return ssl.create_default_context(cafile=ca)
            except (ssl.SSLError, OSError):
                pass
    return ssl.create_default_context()


class Web:
    def __init__(self):
        self.jar = http.cookiejar.CookieJar()
        self.last_headers = []
        self.hist = []
        self.last_fa = None
        self.op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar), urllib.request.HTTPSHandler(context=ssl_context()))

    def req(self, url, data=None, headers=None, method=None):
        h = {'User-Agent': UA, 'Accept-Language': 'fr-FR,fr;q=0.9'}
        h.update(headers or {})
        if isinstance(data, str):
            data = data.encode('utf-8')
        r = urllib.request.Request(url, data=data, headers=h, method=method)
        try:
            with self.op.open(r, timeout=TIMEOUT) as resp:
                self.last_headers = list(resp.headers.keys())
                return resp.status, dict(resp.headers), resp.read().decode('utf-8', 'replace'), resp.geturl()
        except urllib.error.HTTPError as e:
            return e.code, dict(e.headers or {}), e.read().decode('utf-8', 'replace'), url
        except urllib.error.URLError as e:
            raise Stop({'err': f'Pas de connexion au site ({e.reason}).'})
        except (TimeoutError, OSError) as e:
            raise Stop({'err': f'Le site ne répond pas ({e}).'})

    def cookie(self, name):
        for c in self.jar:
            if c.name == name:
                return c.value
        return None


def num(s):
    try:
        return float(str(s).replace(',', '.').strip())
    except (TypeError, ValueError):
        return None


# ---------- École Directe ----------
def ed_headers(token=None, gtk=None):
    h = {'Content-Type': 'application/x-www-form-urlencoded', 'Accept': 'application/json, text/plain, */*',
         'Origin': 'https://www.ecoledirecte.com', 'Referer': 'https://www.ecoledirecte.com/'}
    if token:
        h['X-Token'] = token
    if gtk:
        h['X-Gtk'] = gtk
    return h


def ed_call(web, path, payload, token=None, gtk=None, fa_token=None):
    sep = '&' if '?' in path else '?'
    h = ed_headers(token, gtk)
    if fa_token:
        h['2FA-Token'] = fa_token
    code, headers, body, _ = web.req(f'{ED_API}{path}{sep}v={ED_VER}', 'data=' + json.dumps(payload, ensure_ascii=False), h, 'POST')
    web.last_fa = {k.lower(): v for k, v in headers.items()}.get('2fa-token') or getattr(web, 'last_fa', None)
    getattr(web, 'hist', []).append([path.split('?')[0], code, sorted(k for k in headers if k.lower().startswith('x-') or '2fa' in k.lower())])
    try:
        j = json.loads(body)
    except ValueError:
        raise Stop({'err': f'Réponse inattendue d’École Directe (HTTP {code}).'})
    tok = j.get('token') or {k.lower(): v for k, v in headers.items()}.get('x-token') or token
    return j, tok


def ed_login(web, ident, pw, fa):
    web.req(f'{ED_API}/login.awp?gtk=1&v={ED_VER}', headers={'Accept': 'application/json'})
    gtk = web.cookie('GTK')
    payload = {'identifiant': urllib.parse.quote(ident, safe=''), 'motdepasse': urllib.parse.quote(pw, safe=''), 'isRelogin': False, 'uuid': '', 'fa': fa or []}
    return ed_call(web, '/login.awp', payload, gtk=gtk)


def ed_student(j):
    acc = ((j.get('data') or {}).get('accounts') or [{}])[0]
    if acc.get('typeCompte') == 'E':
        return acc.get('id'), acc.get('prenom', '')
    eleves = ((acc.get('profile') or {}).get('eleves') or [])
    if eleves:
        return eleves[0].get('id'), eleves[0].get('prenom', '')
    return acc.get('id'), acc.get('prenom', '')


def b64d(s):
    try:
        return base64.b64decode(s).decode('utf-8', 'replace')
    except (ValueError, TypeError):
        return str(s)


def ed_disciplines(j):
    """codeMatiere → vraie matière (« MATHEMATIQUES »), sans les sous-matières « Ecrit » / « Oral »."""
    m = {}
    for p in (j.get('data') or {}).get('periodes') or []:
        for d in (p.get('ensembleMatieres') or {}).get('disciplines') or []:
            if d.get('codeMatiere') and not d.get('sousMatiere') and not d.get('codeSousMatiere') and d.get('discipline'):
                m.setdefault(d['codeMatiere'], d['discipline'])
    return m


def ed_struct(j):
    """Coefficients d'École Directe : matières (coef), sous-matières écrit / oral (coef), et périodes."""
    periods, subjects, seen = [], [], {}
    for p in (j.get('data') or {}).get('periodes') or []:
        periods.append({'code': p.get('codePeriode') or p.get('idPeriode') or '', 'name': p.get('periode') or '',
                        'start': (p.get('dateDebut') or '')[:10], 'end': (p.get('dateFin') or '')[:10],
                        'annual': bool(p.get('annuel')) or str(p.get('codePeriode') or '').endswith('999')})
        for d in (p.get('ensembleMatieres') or {}).get('disciplines') or []:
            code = d.get('codeMatiere')
            if not code or d.get('groupeMatiere'):
                continue
            if d.get('sousMatiere') or d.get('codeSousMatiere'):
                parent = seen.get(code)
                if parent is not None:
                    nm = (d.get('discipline') or d.get('codeSousMatiere') or '').strip()
                    if not any(x['name'] == nm for x in parent['parts']):
                        parent['parts'].append({'code': d.get('codeSousMatiere') or '', 'name': nm, 'coef': num(d.get('coef')) or 0})
            elif code not in seen:
                seen[code] = {'code': code, 'name': (d.get('discipline') or code).strip(), 'coef': num(d.get('coef')) or 0, 'parts': []}
                subjects.append(seen[code])
    return {'periods': periods, 'subjects': subjects}


def ed_grades(j):
    out, disc = [], ed_disciplines(j)
    for n in (j.get('data') or {}).get('notes') or []:
        v, mx = num(n.get('valeur')), num(n.get('noteSur')) or 20
        if v is None or v > mx:
            continue  # Abs, Disp, NE…
        key = n.get('id') or hashlib.sha1(json.dumps([n.get('codeMatiere'), n.get('date'), n.get('devoir'), n.get('valeur')]).encode()).hexdigest()[:12]
        code, lib, sub = n.get('codeMatiere') or '', n.get('libelleMatiere') or '', n.get('codeSousMatiere') or ''
        mat = disc.get(code) or (code if sub or re.fullmatch(r'(?i)[ée]crit|oral', lib) else lib) or lib
        part = {'ecrit': 'écrit'}.get(lib.lower(), lib.lower()) if sub and lib else ''  # « écrit » / « oral » : une précision, pas une matière
        label = ' · '.join(x for x in (n.get('devoir') or '', part) if x)
        out.append({'k': f'ed:{key}', 'src': 'École Directe', 'mat': mat, 'code': code, 'part': part, 'label': label,
                    'type': n.get('typeDevoir') or '', 'v': v, 'max': mx, 'coef': num(n.get('coef')) or 1, 'date': (n.get('date') or '')[:10],
                    'ns': bool(n.get('nonSignificatif')), 'period': n.get('codePeriode') or ''})
    return out


ED_ERR = {505: 'Identifiant ou mot de passe refusé par École Directe. Relance « Identifiants notes.command ».',
          516: 'École Directe est fermé pour le moment.', 517: 'École Directe demande une mise à jour : version de l’API à changer (QG_ED_VERSION).',
          520: 'Session refusée par École Directe, réessaie.', 525: 'Session expirée, réessaie.', 535: 'École Directe est fermé pour le moment.'}


def run_ed(body, store):
    ident, pw = keychain(SVC_ED)
    if not ident or not pw:
        return {'need': 'creds', 'err': 'Identifiants École Directe absents. Lance « Identifiants notes.command » dans le dossier mac du dépôt.'}
    st = store.setdefault('ed', {})
    web = st.get('web') or Web()
    st['web'] = web
    if body.get('reset'):
        st.clear()
        web = st['web'] = Web()

    if 'answer' in body and st.get('pending'):
        p = st.pop('pending')
        if time.time() - p['t'] > 600:
            raise Stop({'err': 'La question de sécurité a expiré, recommence.'})
        try:
            i = int(body['answer'])
            choice = p['raw'][i]
        except (ValueError, IndexError, TypeError):
            raise Stop({'err': 'Réponse invalide.'})
        j, tok = ed_call(web, '/connexion/doubleauth.awp?verbe=post', {'choix': choice}, token=p['token'], fa_token=p.get('fa'))
        if j.get('code') != 200:
            raise Stop({'err': 'Mauvaise réponse à la question de sécurité. Recommence.'})
        fa = {'cn': j['data'].get('cn'), 'cv': j['data'].get('cv')}
        keychain_save(SVC_ED_FA, ident, json.dumps(fa))
        st['token'] = None

    tok, sid = st.get('token'), st.get('id')
    if not tok or time.time() - st.get('t', 0) > 1500:
        fa_acct, fa_raw = keychain(SVC_ED_FA)
        fa = []
        if fa_raw and fa_acct == ident:
            try:
                fa = [json.loads(fa_raw)]
            except ValueError:
                fa = []
        j, tok = ed_login(web, ident, pw, fa)
        code = j.get('code')
        if code == 250:
            fa_tok = getattr(web, 'last_fa', None)
            q, _ = ed_call(web, '/connexion/doubleauth.awp?verbe=get', {}, token=tok, fa_token=fa_tok)
            d = q.get('data') or {}
            raw = d.get('propositions') or []
            if not raw:  # diagnostic sans données personnelles
                return {'err': 'École Directe n’a pas envoyé la question de sécurité.', 'debug': {'login_keys': sorted(j.keys()), 'login_token': bool(j.get('token')),
                         'hist': web.hist[-4:], 'q_code': q.get('code'), 'q_msg': q.get('message'), 'q_keys': sorted(q.keys()),
                        'q_data_keys': sorted(d.keys()) if isinstance(d, dict) else str(type(d))}}
            st['pending'] = {'token': q.get('token') or tok, 'fa': web.last_fa or fa_tok, 'raw': raw, 't': time.time()}
            return {'need': 'qcm', 'question': b64d(d.get('question', '')), 'choices': [b64d(x) for x in raw]}
        if code != 200:
            raise Stop({'err': ED_ERR.get(code, f'École Directe a refusé la connexion (code {code} : {j.get("message", "")}).')})
        sid, _ = ed_student(j)
        st.update(token=tok, id=sid, t=time.time())

    j, tok = ed_call(web, f'/eleves/{sid}/notes.awp?verbe=get', {'anneeScolaire': ''}, token=tok)
    if j.get('code') in (520, 525):
        st.clear()
        return run_ed({'src': 'ed', '_retry': True}, store) if not body.get('_retry') else {'err': ED_ERR[525]}
    if j.get('code') != 200:
        raise Stop({'err': ED_ERR.get(j.get('code'), f'Notes indisponibles (code {j.get("code")}).')})
    st['token'] = tok
    res = {'ok': True, 'src': 'ed', 'grades': ed_grades(j), 'struct': ed_struct(j), 'at': int(time.time() * 1000)}
    if body.get('debug'):
        notes = (j.get('data') or {}).get('notes') or []
        res['debug'] = {'note_keys': sorted({k for n in notes for k in n}),
                        'mats': sorted({(n.get('codeMatiere'), n.get('libelleMatiere'), n.get('codeSousMatiere'), n.get('libelleSousMatiere')) for n in notes}, key=str),
                        'disc': [[(d.get('codeMatiere'), d.get('discipline'), d.get('codeSousMatiere'), d.get('sousMatiere')) for d in ((p.get('ensembleMatieres') or {}).get('disciplines') or [])] for p in ((j.get('data') or {}).get('periodes') or [])[:1]]}
    return res


# ---------- +PLUS (prepas-plus.fr) ----------
class Page(HTMLParser):
    """Texte lisible + liens + formulaires d'une page HTML."""
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.lines, self.cur, self.links, self.forms, self.skip, self.link, self.title, self.in_title = [], [], [], [], 0, None, '', False
        self.tables, self.cell = [], None  # tableaux : liste de lignes, chaque ligne = liste de cellules (texte)

    def handle_starttag(self, tag, a):
        a = dict(a)
        if tag in ('script', 'style', 'noscript'):
            self.skip += 1
        elif tag == 'title':
            self.in_title = True
        elif tag == 'a' and a.get('href'):
            self.link = {'href': a['href'], 'text': ''}
        elif tag == 'form':
            self.forms.append({'action': a.get('action', ''), 'inputs': {}})
        elif tag == 'input' and self.forms and a.get('name'):
            self.forms[-1]['inputs'][a['name']] = a.get('value', '')
        if tag == 'table':
            self.tables.append([])
        elif tag == 'tr' and self.tables:
            self.tables[-1].append([])
        if tag in ('td', 'th'):
            self.cur.append('\t')
            if self.tables and self.tables[-1]:
                self.cell = []
                self.tables[-1][-1].append('')
        if tag in ('tr', 'br', 'p', 'div', 'li', 'h1', 'h2', 'h3', 'h4', 'table', 'section'):
            self.flush()

    def handle_endtag(self, tag):
        if tag in ('script', 'style', 'noscript'):
            self.skip = max(0, self.skip - 1)
        elif tag == 'title':
            self.in_title = False
        elif tag == 'a' and self.link:
            self.link['text'] = ' '.join(self.link['text'].split())
            self.links.append(self.link)
            self.link = None
            self.cur.append(' ')
        if tag in ('td', 'th') and self.cell is not None:
            self.tables[-1][-1][-1] = ' '.join(''.join(self.cell).split())
            self.cell = None
        if tag in ('tr', 'p', 'div', 'li', 'h1', 'h2', 'h3', 'h4', 'table'):
            self.flush()

    def handle_data(self, d):
        if self.skip:
            return
        if self.in_title:
            self.title += d
        if self.link is not None:
            self.link['text'] += d
        self.cur.append(d)
        if self.cell is not None:
            self.cell.append(d)

    def flush(self):
        s = re.sub(r'[  ]+', ' ', ''.join(self.cur)).strip(' \t')
        s = re.sub(r'\s*\t\s*', '\t', s).strip('\t')
        if s:
            self.lines.append(s)
        self.cur = []

    def text(self):
        self.flush()
        return '\n'.join(self.lines)


def parse(body):
    p = Page()
    p.feed(body)
    p.close()
    return p


def login_form(p):
    for f in p.forms:
        if any(k.startswith('auth-') or k.startswith('token-') for k in f['inputs']) or 'login_view-current_step' in f['inputs']:
            return f
    return None


def school_year():
    t = time.localtime()
    return t.tm_year if t.tm_mon >= 8 else t.tm_year - 1


def plus_grades(p):
    """Tableau « Mes notes de colle » de +PLUS : une ligne par semaine (« S1: 21/09-25/09 »), une colonne par matière."""
    out, y0 = [], school_year()
    for t in p.tables:
        rows = [r for r in t if any(c.strip() for c in r)]
        if not rows or not re.match(r'\s*semaine', rows[0][0], re.I):
            continue
        head = rows[0]
        for r in rows[1:]:
            w = re.match(r'\s*S?\s*(\d+)\s*:\s*(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?', r[0])
            if w:
                d, m = int(w.group(2)), int(w.group(3))
                y = int(w.group(4)) if w.group(4) else (y0 if m >= 8 else y0 + 1)
                y = y + 2000 if y < 100 else y
                date, wk = f'{y:04d}-{m:02d}-{d:02d}', 'S' + w.group(1)
            else:
                date, wk = '', r[0].strip()[:20]
            for i, cell in enumerate(r[1:], 1):
                if i >= len(head):
                    break
                g = re.match(r'^[^\d]{0,3}?(\d{1,2}(?:[.,]\d{1,2})?)(?!\d)(?:\s*/\s*(\d{1,3}))?', cell.strip()) \
                    or re.search(r'[▶►▸]\s*(\d{1,2}(?:[.,]\d{1,2})?)(?!\d)(?:\s*/\s*(\d{1,3}))?', cell)
                if not g:
                    continue  # vide, « a » (absent)…
                v, mx = num(g.group(1)), num(g.group(2)) or 20
                if v is None or v > mx:
                    continue
                out.append({'k': f'plus:{wk}:{head[i].strip()}', 'src': '+PLUS', 'mat': head[i].strip(), 'label': f'Khôlle {wk}',
                            'type': 'Colle', 'v': v, 'max': mx, 'coef': 1, 'date': date, 'ns': False})
    return out


WANT = re.compile(r'note|colle|kh[oô]lle|r[ée]sultat|bulletin|[ée]valuation|devoir|interro|ds\b', re.I)


def run_plus(body, store):
    ident, pw = keychain(SVC_PLUS)
    if not ident or not pw:
        return {'need': 'creds', 'err': 'Identifiants +PLUS absents. Lance « Identifiants notes.command » dans le dossier mac du dépôt.'}
    st = store.setdefault('plus', {})
    if body.get('reset'):
        st.clear()
    web = st.get('web') or Web()
    st['web'] = web
    login = f'{PLUS}/account/login/?next=/'

    def post_form(p, fields):
        f = login_form(p) or {'inputs': {}}
        data = dict(f['inputs'])
        data.update(fields)
        data['csrfmiddlewaretoken'] = data.get('csrfmiddlewaretoken') or web.cookie('csrftoken') or ''
        return web.req(login, urllib.parse.urlencode(data), {'Referer': login, 'Origin': PLUS, 'Content-Type': 'application/x-www-form-urlencoded'}, 'POST')

    if 'answer' in body and st.get('pending'):
        st.pop('pending')
        code, _, page, url = web.req(login)
        p = parse(page)
        step = (login_form(p) or {'inputs': {}})['inputs'].get('login_view-current_step', 'token')
        code, _, page, url = post_form(p, {'login_view-current_step': step, 'token-otp_token': str(body['answer']).strip()})
        if login_form(parse(page)):
            raise Stop({'err': 'Code refusé par +PLUS. Recommence.'})
        st['ok'] = True

    code, _, page, url = web.req(PLUS + '/')
    p = parse(page)
    if login_form(p) or '/account/login' in url:
        code, _, page, url = web.req(login)
        p = parse(page)
        code, _, page, url = post_form(p, {'login_view-current_step': 'auth', 'auth-username': ident, 'auth-password': pw})
        p = parse(page)
        f = login_form(p)
        if f:
            if any(k.startswith('token-') for k in f['inputs']) or f['inputs'].get('login_view-current_step') not in (None, 'auth'):
                st['pending'] = {'t': time.time()}
                return {'need': 'code', 'question': 'Entre le code de vérification envoyé par +PLUS.'}
            raise Stop({'err': 'Identifiant ou mot de passe refusé par +PLUS. Relance « Identifiants notes.command ».'})
        code, _, page, url = web.req(PLUS + '/')
        p = parse(page)

    # Exploration : la page d'accueil et les pages dont le lien parle de notes, khôlles, résultats…
    host = urllib.parse.urlparse(PLUS).netloc
    seen, pages, menu = set(), [], []
    for l in p.links:
        u = urllib.parse.urljoin(url, l['href'])
        pu = urllib.parse.urlparse(u)
        if pu.netloc != host or pu.scheme not in ('http', 'https') or 'logout' in u or 'deconnexion' in u.lower():
            continue
        u = pu._replace(fragment='').geturl()
        menu.append({'text': l['text'][:80], 'url': u})
        if u not in seen and WANT.search(l['text'] + ' ' + pu.path):
            seen.add(u)
    pages.append({'url': url, 'title': p.title.strip(), 'text': p.text()[:20000]})
    grades = plus_grades(p)
    for u in list(seen)[:8]:
        c, _, b, real = web.req(u)
        if c == 200:
            q = parse(b)
            pages.append({'url': real, 'title': q.title.strip(), 'text': q.text()[:20000]})
            grades += plus_grades(q)
    uniq = {m['url']: m for m in menu}
    dedup = {g['k']: g for g in grades}
    return {'ok': True, 'src': 'plus', 'grades': list(dedup.values()), 'pages': pages, 'menu': list(uniq.values())[:80], 'at': int(time.time() * 1000)}


# ---------- Anki (Anki ordi + extension AnkiConnect, code 2055492159) ----------
ANKI = os.environ.get('QG_ANKI_URL', 'http://127.0.0.1:8765')


def run_anki(body):
    if body.get('open'):
        r = subprocess.run(['open', '-a', 'Anki'], capture_output=True, timeout=15)
        return {'ok': r.returncode == 0, 'err': None if r.returncode == 0 else 'Anki n’est pas installé sur ce Mac.'}
    req = urllib.request.Request(ANKI, json.dumps({'action': 'getNumCardsReviewedByDay', 'version': 6}).encode(), {'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            j = json.loads(resp.read().decode('utf-8'))
    except (urllib.error.URLError, OSError, ValueError):
        return {'off': True, 'err': 'Anki est fermé, ou l’extension AnkiConnect n’est pas installée.'}
    if j.get('error'):
        return {'err': f'AnkiConnect : {j["error"]}'}
    days = {d: int(n) for d, n in (j.get('result') or []) if re.fullmatch(r'\d{4}-\d{2}-\d{2}', str(d)) and int(n) > 0}
    res = {'ok': True, 'days': days, 'at': int(time.time() * 1000)}
    # cartes encore à réviser aujourd'hui (pour la flamme qui grossit)
    try:
        q = urllib.request.Request(ANKI, json.dumps({'action': 'findCards', 'version': 6, 'params': {'query': 'is:due'}}).encode(), {'Content-Type': 'application/json'})
        with urllib.request.urlopen(q, timeout=8) as resp:
            r = json.loads(resp.read().decode('utf-8'))
        if not r.get('error'):
            res['due'] = len(r.get('result') or [])
    except (urllib.error.URLError, OSError, ValueError):
        pass
    return res


def run(body, store):
    src = (body or {}).get('src')
    try:
        if src == 'ed':
            return run_ed(body, store)
        if src == 'plus':
            return run_plus(body, store)
        if src == 'anki':
            return run_anki(body)
        if src == 'status':
            return {'ok': True, 'ed': bool(keychain(SVC_ED)[0]), 'plus': bool(keychain(SVC_PLUS)[0])}
        return {'err': 'source inconnue'}
    except Stop as s:
        return s.res
    except Exception as e:  # jamais les identifiants dans le message : seulement le type d'erreur
        return {'err': f'Erreur inattendue ({type(e).__name__}).'}
