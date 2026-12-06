#!/usr/bin/env python3
"""QG Sync — agent local (tourne en fond sur le Mac).

Le site QG Prépa lui parle sur http://127.0.0.1:47800 :
  GET  /ping   → l'agent est là
  GET  /state  → dernière copie des données du site (pour la retrouver dans un autre navigateur)
  POST /sync   → {"state": …, "apple": …} : garde l'état, synchronise avec Calendrier et Rappels, renvoie le résultat
  POST /notes  → {"src": "ed" | "plus", …} : récupère les notes (identifiants lus dans le trousseau, voir qg_notes.py)
  GET  /       → sert le site lui-même (http://localhost:47800)
Seuls le site GitHub (lozest.github.io) et localhost peuvent l'utiliser.
"""
import importlib.util, json, os, subprocess, tempfile, threading, time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = 47800
STATE = os.path.join(HERE, 'state.json')
REPO = os.environ.get('QG_REPO', '')  # dossier du dépôt : les mises à jour s'appliquent sans réinstaller


def pick(rel, local):
    p = os.path.join(REPO, rel) if REPO else ''
    if p and os.access(p, os.R_OK):
        return p
    return os.path.join(HERE, local)


def osa_script():
    """osascript n'a pas le droit de lire Documents (erreur -5000) : on recopie le script
    du dépôt à côté de l'agent (Application Support), là où osascript peut le lire."""
    src, dst = pick('mac/qgsync.js', 'qgsync.js'), os.path.join(HERE, 'qgsync.js')
    if src != dst:
        try:
            with open(src, 'rb') as f:
                data = f.read()
            old = None
            if os.path.exists(dst):
                with open(dst, 'rb') as f:
                    old = f.read()
            if data != old:
                with open(dst, 'wb') as f:
                    f.write(data)
        except OSError:
            pass
    return dst
LOCK = threading.Lock()
NOTES_LOCK = threading.Lock()
NOTES_STORE = {}  # sessions École Directe / +PLUS en cours (mémoire seulement)
_notes = {'mod': None, 'key': None}


def notes_module():
    """Charge qg_notes.py (celui du dépôt s'il existe) et le recharge quand il change."""
    p = pick('mac/qg_notes.py', 'qg_notes.py')
    key = (p, os.path.getmtime(p))
    if _notes['key'] != key:
        spec = importlib.util.spec_from_file_location('qg_notes', p)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _notes['mod'], _notes['key'] = mod, key
    return _notes['mod']
ORIGINS = {'https://lozest.github.io', 'http://localhost:47800', 'http://127.0.0.1:47800'}


def run_sync(data):
    fd, path = tempfile.mkstemp(suffix='.json', prefix='qgsync-')
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            json.dump(data, f, ensure_ascii=False)
        r = subprocess.run([os.environ.get('QG_OSA', '/usr/bin/osascript'), '-l', 'JavaScript', osa_script(), '--file', path],
                           capture_output=True, text=True, timeout=170)
        lines = [l for l in r.stdout.strip().splitlines() if l.strip()]
        if lines:
            try:
                return json.loads(lines[-1])
            except ValueError:
                pass
        return {'v': 2, 'rems': None, 'events': None, 'err': [(r.stderr or 'réponse vide').strip()[:300]]}
    except subprocess.TimeoutExpired:
        return {'v': 2, 'rems': None, 'events': None, 'err': ['délai dépassé']}
    finally:
        try:
            os.remove(path)
        except OSError:
            pass


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def origin_ok(self):
        o = self.headers.get('Origin')
        return o is None or o in ORIGINS

    def cors(self):
        o = self.headers.get('Origin')
        if o in ORIGINS:
            self.send_header('Access-Control-Allow-Origin', o)
            self.send_header('Vary', 'Origin')
            self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
            self.send_header('Access-Control-Allow-Headers', 'Content-Type')
            self.send_header('Access-Control-Allow-Private-Network', 'true')
            self.send_header('Access-Control-Max-Age', '600')

    def send(self, code, body, ctype='application/json; charset=utf-8'):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        if isinstance(body, str):
            body = body.encode('utf-8')
        self.send_response(code)
        self.cors()
        self.send_header('Content-Type', ctype)
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass  # la page a été fermée ou rechargée pendant la synchro : sans gravité

    def do_OPTIONS(self):
        if not self.origin_ok():
            return self.send(403, {'err': 'origine refusée'})
        self.send_response(204)
        self.cors()
        self.end_headers()

    def do_GET(self):
        if not self.origin_ok():
            return self.send(403, {'err': 'origine refusée'})
        p = self.path.split('?')[0]
        if p == '/ping':
            return self.send(200, {'ok': True, 'v': 4, 'notes': True, 'repo': bool(REPO) and os.access(os.path.join(REPO, 'index.html'), os.R_OK)})
        if p == '/state':
            try:
                with open(STATE, encoding='utf-8') as f:
                    return self.send(200, f.read())
            except OSError:
                return self.send(200, {})
        if p in ('/', '/index.html'):
            try:
                with open(pick('index.html', 'index.html'), 'rb') as f:
                    return self.send(200, f.read(), 'text/html; charset=utf-8')
            except OSError:
                return self.send(404, 'introuvable', 'text/plain; charset=utf-8')
        self.send(404, {'err': 'inconnu'})

    def do_POST(self):
        if not self.origin_ok():
            return self.send(403, {'err': 'origine refusée'})
        if self.path.split('?')[0] not in ('/sync', '/notes'):
            return self.send(404, {'err': 'inconnu'})
        if 'application/json' not in (self.headers.get('Content-Type') or ''):
            return self.send(415, {'err': 'JSON attendu'})
        try:
            n = int(self.headers.get('Content-Length') or 0)
            body = json.loads(self.rfile.read(n).decode('utf-8') or '{}')
        except (ValueError, UnicodeDecodeError):
            return self.send(400, {'err': 'données illisibles'})
        if self.path.split('?')[0] == '/notes':
            if not isinstance(body, dict):
                return self.send(400, {'err': 'données illisibles'})
            with NOTES_LOCK:
                try:
                    res = notes_module().run(body, NOTES_STORE)
                except Exception as e:
                    res = {'err': f'Module des notes indisponible ({type(e).__name__}).'}
            return self.send(200, res)
        res = {}
        st = body.get('state')
        if isinstance(st, dict):
            tmp = STATE + '.tmp'
            with open(tmp, 'w', encoding='utf-8') as f:
                json.dump(st, f, ensure_ascii=False)
            os.replace(tmp, STATE)
        ap = body.get('apple')
        if isinstance(ap, dict):
            with LOCK:
                res['apple'] = run_sync(ap)
        res['t'] = int(time.time() * 1000)
        self.send(200, res)


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', PORT), Handler).serve_forever()
