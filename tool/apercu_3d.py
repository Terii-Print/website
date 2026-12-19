"""
Makes the « Aperçu 3D » picture of each model from its Creality Print file.

  python tool/apercu_3d.py              every model that has no apercu.webp yet
  python tool/apercu_3d.py shark orca   only these models (redone)
  python tool/apercu_3d.py --all        every model, redone
  python tool/apercu_3d.py <id> --3mf "file.3mf"   one model, from a 3MF not yet in model_storage

It reads ..\\model_storage\\index.csv and the .3mf files next to it, draws each
model as printed (no GPU needed), and saves web/catalogue/photos/<folder>/apercu.webp
(1200 x 900). Single-colour models are drawn in their first suggested colour from
models.csv; multicolour models in the colours of the 3MF (painted parts,
colour change by height, parts per extruder). The site shows the picture last,
with « Aperçu 3D ».

Needs Python 3.8+, numpy and Pillow (pip install numpy pillow).
"""
import csv, json, math, re, sys, time, unicodedata, zipfile
import xml.etree.ElementTree as ET
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT.parent / 'model_storage'
SITE = ROOT / 'web' / 'catalogue'
W, H, SS = 1200, 900, 2
NS = {'m': 'http://schemas.microsoft.com/3dmanufacturing/core/2015/02',
      'p': 'http://schemas.microsoft.com/3dmanufacturing/production/2015/06'}

def norm(s):
    s = unicodedata.normalize('NFD', s.strip().lower())
    return ''.join(c for c in s if not unicodedata.combining(c))

def hex2lin(h):
    h = h.strip().lstrip('#')
    c = np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)

def lin2srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)

def mat(t):
    v = [float(x) for x in t.split()] if t else [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]
    m = np.eye(4)
    m[:3, :3] = np.array(v[:9]).reshape(3, 3)  # rows: x', y', z' basis (row-vector convention)
    m[3, :3] = v[9:12]
    return m

def apply(m, v):
    return v @ m[:3, :3] + m[3, :3]

# ---------------------------------------------------------------- paint
def paint_state(code):
    """Majority state of an MMU paint string (TriangleSelector serialization)."""
    nib = [int(ch, 16) for ch in reversed(code)]
    pos = 0
    acc = {}
    def rec(weight):
        nonlocal pos
        c = nib[pos]; pos += 1
        n = c & 3
        if n:
            k = n + 1
            for _ in range(k):
                rec(weight / k)
        else:
            s = c >> 2
            if s == 3:
                s = nib[pos] + 3; pos += 1
            acc[s] = acc.get(s, 0) + weight
    try:
        rec(1.0)
    except IndexError:
        return 0
    return max(acc, key=acc.get) if acc else 0

# ---------------------------------------------------------------- 3MF
VERT = re.compile(rb'<vertex x="([^"]+)" y="([^"]+)" z="([^"]+)"')
TRI = re.compile(rb'<triangle v1="(\d+)" v2="(\d+)" v3="(\d+)"(?: paint_color="([0-9A-Fa-f]*)")?')
OBJ = re.compile(rb'<object id="(\d+)"(.*?)</object>', re.S)

def load(path):
    z = zipfile.ZipFile(path)
    names = set(z.namelist())
    meshes = {}   # (file, objid) -> (verts, tris, paint states)
    comps = {}    # objid in main file -> list of (file, objid, matrix)
    main = z.read('3D/3dmodel.model')
    def read_meshes(fname, data):
        for oid, body in OBJ.findall(data):
            if b'<mesh>' not in body:
                continue
            v = np.array(VERT.findall(body), dtype='S32').astype(np.float64)
            t4 = TRI.findall(body)
            t = np.array([x[:3] for x in t4], dtype='S12').astype(np.int64)
            paint = np.zeros(len(t), np.int16)
            if any(x[3] for x in t4):
                paint = np.array([paint_state(x[3].decode()) if x[3] else 0 for x in t4], np.int16)
            meshes[(fname, oid.decode())] = (v, t, paint)
    read_meshes('3D/3dmodel.model', main)
    root = ET.fromstring(main)
    for o in root.find('m:resources', NS).findall('m:object', NS):
        cs = o.find('m:components', NS)
        if cs is None:
            continue
        lst = []
        for c in cs.findall('m:component', NS):
            f = (c.get('{%s}path' % NS['p']) or '/3D/3dmodel.model').lstrip('/')
            lst.append((f, c.get('objectid'), mat(c.get('transform'))))
            if f not in [k[0] for k in meshes] and f in names:
                read_meshes(f, z.read(f))
        comps[o.get('id')] = lst
    items = [(i.get('objectid'), mat(i.get('transform'))) for i in root.find('m:build', NS).findall('m:item', NS)]
    # extruders
    ms = ET.fromstring(z.read('Metadata/model_settings.config'))
    obj_ext, part_ext = {}, {}
    for o in ms.findall('object'):
        e = {m.get('key'): m.get('value') for m in o.findall('metadata')}.get('extruder')
        obj_ext[o.get('id')] = int(e) if e else 1
        for p in o.findall('part'):
            pe = {m.get('key'): m.get('value') for m in p.findall('metadata')}.get('extruder')
            if pe:
                part_ext[(o.get('id'), p.get('id'))] = int(pe)
    settings = json.loads(z.read('Metadata/project_settings.config'))
    fil = settings.get('filament_colour') or ['#888888']
    layers = []
    if 'Metadata/custom_gcode_per_layer.xml' in names:
        g = ET.fromstring(z.read('Metadata/custom_gcode_per_layer.xml'))
        for l in g.iter('layer'):
            layers.append((float(l.get('top_z')), int(l.get('extruder') or 1), l.get('color') or ''))
        layers.sort()
    V, T, E = [], [], []
    off = 0
    for oid, m_item in items:
        parts = comps.get(oid) or [('3D/3dmodel.model', oid, mat(None))]
        for f, sub, m_c in parts:
            if (f, sub) not in meshes:
                continue
            v, t, paint = meshes[(f, sub)]
            vv = apply(m_item, apply(m_c, v))
            base = part_ext.get((oid, sub), obj_ext.get(oid, 1))
            ext = np.where(paint > 0, paint, base).astype(np.int16)
            V.append(vv); T.append(t + off); E.append(ext); off += len(vv)
    V = np.concatenate(V); T = np.concatenate(T); E = np.concatenate(E)
    return V, T, E, fil, layers

def tidy_flat_paint(V, T, e):
    """Flat painted models (keychains): each side wall takes the colour of the
    nearest face on top, instead of a jagged mix read from the paint."""
    ext = V.max(0) - V.min(0)
    if ext[2] > 0.15 * max(ext[0], ext[1]) or len(np.unique(e)) < 2:
        return e
    nn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    nz = nn[:, 2] / (np.linalg.norm(nn, axis=1) + 1e-12)
    top = np.nonzero(nz > 0.5)[0]
    side = np.nonzero(np.abs(nz) <= 0.5)[0]
    if len(top) == 0 or len(side) == 0:
        return e
    c = V[T].mean(axis=1)[:, :2]
    ct = c[top]
    ct2 = (ct ** 2).sum(1)
    out = e.copy()
    for s in range(0, len(side), 256):
        idx = side[s:s + 256]
        d = ct2[None, :] - 2 * c[idx] @ ct.T
        out[idx] = e[top[d.argmin(1)]]
    return out


# ---------------------------------------------------------------- raster
def raster(sx, sy, sz, tris, w, h, limit=4_000_000):
    zb = np.full(w * h, np.inf, np.float32)
    tid = np.full(w * h, -1, np.int64)
    x0, x1, x2 = sx[tris[:, 0]], sx[tris[:, 1]], sx[tris[:, 2]]
    y0, y1, y2 = sy[tris[:, 0]], sy[tris[:, 1]], sy[tris[:, 2]]
    area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
    xmin = np.clip(np.floor(np.minimum(np.minimum(x0, x1), x2)), 0, w).astype(np.int64)
    xmax = np.clip(np.ceil(np.maximum(np.maximum(x0, x1), x2)), 0, w).astype(np.int64)
    ymin = np.clip(np.floor(np.minimum(np.minimum(y0, y1), y2)), 0, h).astype(np.int64)
    ymax = np.clip(np.ceil(np.maximum(np.maximum(y0, y1), y2)), 0, h).astype(np.int64)
    bw, bh = xmax - xmin, ymax - ymin
    ok = (np.abs(area) > 1e-12) & (bw > 0) & (bh > 0)
    idx = np.nonzero(ok)[0]
    cnt = (bw * bh)[idx]
    cum = np.cumsum(cnt)
    start = 0
    while start < len(idx):
        base = cum[start - 1] if start else 0
        end = np.searchsorted(cum, base + limit, side='right')
        end = max(end, start + 1)
        ch = idx[start:end]; c = cnt[start:end]
        rep = np.repeat(np.arange(len(ch)), c)
        k = np.arange(c.sum()) - np.repeat(np.cumsum(c) - c, c)
        t = ch[rep]
        bwt = bw[t]
        px = xmin[t] + k % bwt; py = ymin[t] + k // bwt
        fx = px + .5; fy = py + .5
        a = area[t]
        w0 = ((x1[t] - fx) * (y2[t] - fy) - (x2[t] - fx) * (y1[t] - fy)) / a
        w1 = ((x2[t] - fx) * (y0[t] - fy) - (x0[t] - fx) * (y2[t] - fy)) / a
        w2 = 1 - w0 - w1
        ins = (w0 >= -1e-7) & (w1 >= -1e-7) & (w2 >= -1e-7)
        t = t[ins]
        d = (w0[ins] * sz[tris[t, 0]] + w1[ins] * sz[tris[t, 1]] + w2[ins] * sz[tris[t, 2]]).astype(np.float32)
        pix = (py[ins] * w + px[ins])
        np.minimum.at(zb, pix, d)
        win = d <= zb[pix]
        tid[pix[win]] = t[win]
        start = end
    return zb.reshape(h, w), tid.reshape(h, w)

def box_blur(a, r):
    for axis in (0, 1):
        c = np.cumsum(np.pad(a, [(r + 1, r) if i == axis else (0, 0) for i in range(2)], mode='edge'), axis=axis)
        if axis == 0:
            a = (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)
        else:
            a = (c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / (2 * r + 1)
    return a

def render(path, colour_hex, multicolour):
    V, T, E, fil, layers = load(path)
    V = V - [0, 0, V[:, 2].min()]
    # face colours
    cols = np.array([hex2lin(c) for c in fil] or [hex2lin('#888888')])
    if multicolour:
        e = E.copy()
        if layers:
            cz = V[T].mean(axis=1)[:, 2]
            for top, ex, colr in layers:
                e = np.where(cz > top, ex, e)
        e = np.clip(e - 1, 0, len(cols) - 1)
        e = tidy_flat_paint(V, T, e)
        face_col = cols[e]
    ext = V.max(0) - V.min(0)
    L = max(ext[0], ext[1]); Hh = ext[2]
    if not multicolour:
        hexes = colour_hex.split('|')
        if len(hexes) == 2:
            # two-tone silk: one colour fading into the other across the model
            cen = V[T].mean(axis=1)
            axis = np.array([0, .35, 1.]) if Hh > .3 * L else np.array([.6, 1., 0])
            k = cen @ axis
            t = (k - k.min()) / (np.ptp(k) + 1e-9)
            t = t * t * (3 - 2 * t)
            face_col = (1 - t)[:, None] * hex2lin(hexes[0]) + t[:, None] * hex2lin(hexes[1])
        else:
            face_col = np.tile(hex2lin(hexes[0]), (len(T), 1))
    el = math.radians(55 if Hh < .3 * L else 38 if Hh < .9 * L else 22)
    az = math.radians(28)
    D = np.array([math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)])
    f = -D
    r = np.cross(f, [0, 0, 1.]); r /= np.linalg.norm(r)
    u = np.cross(r, f)
    w, h = W * SS, H * SS
    def project(P):
        return P @ r, P @ u, P @ f
    X, Y, Z = project(V)
    # ground shadow (silhouette of the model squashed on the bed)
    G = V.copy(); G[:, 2] = 0
    gx, gy, gz = project(G)
    allx = np.concatenate([X, gx]); ally = np.concatenate([Y, gy])
    cx, cy = (allx.max() + allx.min()) / 2, (ally.max() + ally.min()) / 2
    s = min(.82 * w / (allx.max() - allx.min()), .80 * h / (ally.max() - ally.min()))
    sx = (X - cx) * s + w / 2; sy = h / 2 - (Y - cy) * s
    zb, tid = raster(sx, sy, Z.astype(np.float64), T, w, h)
    q = 4  # shadow at quarter size
    shx = (gx - cx) * s / q + w / 2 / q; shy = h / 2 / q - (gy - cy) * s / q
    _, sh = raster(shx, shy, gz, T, w // q, h // q)
    mask = tid >= 0
    # background: soft gradient + blurred shadow
    t = np.linspace(0, 1, h)[:, None, None]
    bg = (1 - t) * hex2lin('#F8FBFB') + t * hex2lin('#DDEEEF')
    bg = np.broadcast_to(bg, (h, w, 3)).copy()
    shm = Image.fromarray(((sh >= 0) * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    shm = np.asarray(shm.filter(ImageFilter.GaussianBlur(14 * SS)), float) / 255
    bg *= (1 - .28 * shm)[..., None]
    # shading
    tri = T[tid[mask]]
    a, b, c = V[tri[:, 0]], V[tri[:, 1]], V[tri[:, 2]]
    n = np.cross(b - a, c - a)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    n *= np.sign(n @ D + 1e-9)[:, None]
    L1 = -.55 * r + .75 * u + .9 * D; L1 /= np.linalg.norm(L1)
    L2 = .8 * r + .05 * u + .45 * D; L2 /= np.linalg.norm(L2)
    Hv = L1 + D; Hv /= np.linalg.norm(Hv)
    diff = .30 + .62 * np.clip(n @ L1, 0, 1) + .20 * np.clip(n @ L2, 0, 1)
    spec = .10 * np.clip(n @ Hv, 0, 1) ** 28
    base = face_col[tid[mask]]
    col = base * diff[:, None] + spec[:, None]
    # crevices and outlines from the depth buffer
    zf = np.where(mask, zb, np.nan)
    zmax = np.nanmax(zf)
    zfill = np.where(mask, zb, zmax).astype(np.float64)
    occ = np.clip((zfill - box_blur(zfill, 10 * SS)) / (.05 * L), 0, 1)
    ao = 1 - .45 * occ
    pad = np.pad(zfill, 1, mode='edge')
    jump = np.maximum.reduce([np.abs(zfill - pad[:-2, 1:-1]), np.abs(zfill - pad[2:, 1:-1]),
                              np.abs(zfill - pad[1:-1, :-2]), np.abs(zfill - pad[1:-1, 2:])])
    edge = (jump > max(.4, .012 * L)).astype(float)
    pm = np.pad(mask, 1)
    sil = mask & ~(pm[:-2, 1:-1] & pm[2:, 1:-1] & pm[1:-1, :-2] & pm[1:-1, 2:])
    edge = np.maximum(edge, sil)
    shade = (ao * (1 - .32 * edge))[mask]
    img = bg
    img[mask] = col * shade[:, None]
    out = (lin2srgb(img) * 255 + .5).astype(np.uint8)
    return Image.fromarray(out).resize((W, H), Image.LANCZOS)

def site_colours():
    cols = {}
    for r in csv.DictReader(open(SITE / 'colours.csv', encoding='utf-8-sig')):
        v = r['hex'] + ('|' + r['hex2'] if r.get('hex2') else '')
        cols[norm(r['id'])] = v; cols[norm(r['name'])] = v
    models = {r['id']: r for r in csv.DictReader(open(SITE / 'models.csv', encoding='utf-8-sig'))}
    return cols, models

def main():
    args = sys.argv[1:]
    src3mf = None
    if '--3mf' in args:
        k = args.index('--3mf')
        if k + 1 >= len(args):
            sys.exit('--3mf needs the path of a .3mf file')
        src3mf = Path(args[k + 1]).resolve()
        args = args[:k] + args[k + 2:]
        if not src3mf.exists():
            sys.exit('Not found: %s' % src3mf)
    redo_all = '--all' in args
    only = {a for a in args if not a.startswith('--')}
    if src3mf and len(only) != 1:
        sys.exit('With --3mf, give exactly one model id')
    if not src3mf and not (STORE / 'index.csv').exists():
        sys.exit('Not found: %s' % (STORE / 'index.csv'))
    cols, models = site_colours()
    if src3mf:
        # One model from a 3MF that isn't in model_storage yet: its colour count from models.csv.
        sid = next(iter(only))
        req = (models.get(sid) or {}).get('colours_required', '')
        n = len([c for c in re.split(r'[;,]', req) if c.strip()]) or 1
        index = [{'id_site': sid, 'fichier': str(src3mf), 'couleurs': str(n)}]
    else:
        index = list(csv.DictReader(open(STORE / 'index.csv', encoding='utf-8-sig'), delimiter=';'))
    done = 0
    for row in index:
        sid = row['id_site']
        if only and sid not in only:
            continue
        m = models.get(sid)
        if not m or not row['fichier']:
            continue
        out = SITE / 'photos' / (m['photo_folder'] or sid) / 'apercu.webp'
        if out.exists() and not (redo_all or only):
            continue
        first = [c for c in re.split(r'[;,]', m['colours_choice'] or m['colours_required']) if c.strip()]
        first = re.sub(r'\(.*?\)', '', first[0]) if first else ''
        hexc = cols.get(norm(first), '#8c939b')
        multi = int(row['couleurs'] or 1) > 1
        t1 = time.time()
        try:
            im = render(STORE / row['fichier'], hexc, multi)
            out.parent.mkdir(parents=True, exist_ok=True)
            im.save(out, 'WEBP', quality=82, method=4)
            done += 1
            print('%-28s %.1f s' % (sid, time.time() - t1), flush=True)
        except Exception as e:
            print('%-28s FAILED: %r' % (sid, e), flush=True)
    print('%d preview(s) written. Run dart run tool/index_photos.dart to test locally.' % done)

if __name__ == '__main__':
    main()
