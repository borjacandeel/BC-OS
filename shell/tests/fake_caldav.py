#!/usr/bin/env python3
# Servidor CalDAV y CardDAV de mentira para las pruebas: un usuario (ana / clave), calendarios en memoria, ETag, ctag y condiciones.
# Escribe en la salida el puerto en el que escucha. GET /_estado devuelve lo que tiene; POST /_pon cambia algo «desde fuera».
import base64, hashlib, http.server, json, re, sys, urllib.parse, xml.etree.ElementTree as X
from xml.sax.saxutils import escape
D, C, CS, A = '{DAV:}', '{urn:ietf:params:xml:ns:caldav}', '{http://calendarserver.org/ns/}', '{http://apple.com/ns/ical/}'
HOME, BOOKS, R = '/dav/calendars/ana/', '/dav/books/ana/', '{urn:ietf:params:xml:ns:carddav}'
cols = {HOME + 'personal/': {'name': 'Personal', 'color': '#FF2D55FF', 'comps': ['VEVENT'], 'ro': False, 'items': {}, 'n': 1},
        HOME + 'tareas/': {'name': 'Tareas', 'color': '#34C759', 'comps': ['VTODO'], 'ro': False, 'items': {}, 'n': 1},
        HOME + 'equipo/': {'name': 'Equipo', 'color': '#5856D6', 'comps': ['VEVENT'], 'ro': True, 'items': {}, 'n': 1},
        BOOKS + 'contactos/': {'name': 'Contactos', 'book': True, 'ro': False, 'items': {}, 'n': 1}}
opt = {'sin_etag': False, 'log': []}
tag = lambda b: '"' + hashlib.md5(b).hexdigest()[:16] + '"'
def props(path, want, data=None):
    out = []
    c = cols.get(path)
    for w in want:
        v = None
        if w == D + 'current-user-principal': v = '<d:href>/dav/principals/ana/</d:href>'
        elif w == C + 'calendar-home-set' and 'principals' in path: v = '<d:href>' + HOME + '</d:href>'
        elif w == R + 'addressbook-home-set' and 'principals' in path: v = '<d:href>' + BOOKS + '</d:href>'
        elif w == D + 'resourcetype': v = '' if data is not None else '<d:collection/>' + ('<r:addressbook/>' if c and c.get('book') else '<c:calendar/>' if c else '')
        elif w == D + 'displayname': v = escape(c['name']) if c else ('Ana' if 'principals' in path else '')
        elif data is not None and w == R + 'address-data': v = escape(data.decode())
        elif c and c.get('book') and w in (A + 'calendar-color', C + 'supported-calendar-component-set'): continue
        elif c and w == A + 'calendar-color': v = c['color']
        elif c and w == CS + 'getctag': v = 't%d' % c['n']
        elif c and w == C + 'supported-calendar-component-set': v = ''.join('<c:comp name="%s"/>' % k for k in c['comps'])
        elif c and w == D + 'current-user-privilege-set': v = '<d:privilege><d:read/></d:privilege>' + ('' if c['ro'] else '<d:privilege><d:write/></d:privilege>')
        elif data is not None and w == D + 'getetag': v = escape(tag(data))
        elif data is not None and w == C + 'calendar-data': v = escape(data.decode())
        if v is not None:
            for ns, p in ((D, 'd'), (C, 'c'), (CS, 'cs'), (A, 'a'), (R, 'r')):
                if w.startswith(ns): out.append('<%s:%s>%s</%s:%s>' % (p, w[len(ns):], v, p, w[len(ns):]))
    return '<d:response><d:href>%s</d:href><d:propstat><d:prop>%s</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>' % (urllib.parse.quote(path, '/@'), ''.join(out))
def multi(parts): return ('<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:cs="http://calendarserver.org/ns/" xmlns:a="http://apple.com/ns/ical/" xmlns:r="urn:ietf:params:xml:ns:carddav">' + ''.join(parts) + '</d:multistatus>').encode()
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def reply(self, code, body=b'', **h):
        self.send_response(code)
        for k, v in h.items(): self.send_header(k.replace('_', '-'), v)
        self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)
    def go(self):
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0)); path = urllib.parse.unquote(self.path); m = self.command
        if path == '/_estado': return self.reply(200, json.dumps({'cols': {k: dict(v, items={i: d.decode() for i, d in v['items'].items()}) for k, v in cols.items()}, 'log': opt['log']}).encode())
        if path == '/_pon':
            o = json.loads(body)
            if 'opt' in o: opt.update(o['opt'])
            if 'path' in o:
                c = cols[o['path'].rsplit('/', 1)[0] + '/']; k = o['path']; c['n'] += 1
                if o.get('data') is None: c['items'].pop(k, None)
                else: c['items'][k] = o['data'].encode()
            if 'quita' in o: cols.pop(o['quita'], None)
            opt['log'] = []; return self.reply(200)
        if path == '/feed.ics': return self.reply(304) if self.headers.get('If-None-Match') == '"f1"' else self.reply(200, open(sys.argv[1], 'rb').read(), ETag='"f1"')
        opt['log'].append(m + ' ' + path)
        if path in ('/.well-known/caldav', '/.well-known/carddav'): return self.reply(301, Location='/dav/')
        if self.headers.get('Authorization') != 'Basic ' + base64.b64encode(b'ana:clave').decode(): return self.reply(401, WWW_Authenticate='Basic realm="x"')
        if not path.startswith('/dav/'): return self.reply(404)
        col = path if path in cols else path.rsplit('/', 1)[0] + '/'; c = cols.get(col); it = c['items'] if c else {}
        if m == 'PROPFIND':
            want = [e.tag for e in X.fromstring(body).find(D + 'prop')]; deep = self.headers.get('Depth') == '1'
            return self.reply(207, multi([props(path, want)] + ([props(k, want) for k in cols if k.startswith(path)] if deep and path in (HOME, BOOKS) else [props(k, want, v) for k, v in it.items()] if deep and c and path in cols else [])))
        if m == 'REPORT' and c:
            r = X.fromstring(body); want = [e.tag for e in r.find(D + 'prop')]
            if r.tag in (C + 'calendar-multiget', R + 'addressbook-multiget'):
                return self.reply(207, multi([props(k, want, it[k]) if k in it else '<d:response><d:href>%s</d:href><d:status>HTTP/1.1 404 Not Found</d:status></d:response>' % k for k in (urllib.parse.unquote(e.text) for e in r.findall(D + 'href'))]))
            comp = r.find('.//' + C + 'comp-filter/' + C + 'comp-filter').get('name')
            return self.reply(207, multi([props(k, want, d) for k, d in it.items() if ('BEGIN:' + comp).encode() in d]))
        if m == 'MKCALENDAR':
            x = X.fromstring(body); cols[path] = {'name': x.find('.//' + D + 'displayname').text, 'color': x.find('.//' + A + 'calendar-color').text, 'comps': [e.get('name') for e in x.iter(C + 'comp')], 'ro': False, 'items': {}, 'n': 1}; return self.reply(201)
        if m == 'PROPPATCH' and c:
            x = X.fromstring(body); c['name'] = x.find('.//' + D + 'displayname').text; c['color'] = x.find('.//' + A + 'calendar-color').text; return self.reply(207, multi([]))
        if c is None: return self.reply(404)
        have = it.get(path); im, inm = self.headers.get('If-Match'), self.headers.get('If-None-Match')
        if m == 'GET': return self.reply(200, have, ETag=tag(have)) if have else self.reply(404)
        if c['ro']: return self.reply(403)
        if (im and (have is None or im != tag(have))) or (inm == '*' and have is not None): return self.reply(412)
        if m == 'PUT':
            if not re.search(rb'BEGIN:VCARD.*UID:.*END:VCARD' if c.get('book') else rb'BEGIN:VCALENDAR.*UID:.*END:VCALENDAR', body, re.S): return self.reply(400)
            it[path] = body; c['n'] += 1; return self.reply(204 if have else 201, **({} if opt['sin_etag'] else {'ETag': tag(body)}))
        if m == 'DELETE':
            if path in cols: del cols[path]; return self.reply(204)
            if have is None: return self.reply(404)
            del it[path]; c['n'] += 1; return self.reply(204)
        self.reply(405)
    do_GET = do_POST = do_PUT = do_DELETE = do_PROPFIND = do_REPORT = do_MKCALENDAR = do_PROPPATCH = go
s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); print(s.server_address[1], flush=True); s.serve_forever()
