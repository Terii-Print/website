"""
Makes the 3D model that customers can turn in the model window (« Modèle 3D »).

  python tool/modele_3d.py              every model that has no modele.glb yet
  python tool/modele_3d.py shark orca   only these models (redone)
  python tool/modele_3d.py --all        every model, redone
  python tool/modele_3d.py <id> --3mf "file.3mf"   one model, from a 3MF not yet in model_storage

It reads ..\\model_storage\\index.csv and the Creality Print .3mf files next to
it and writes web/catalogue/photos/<folder>/modele.glb: the whole mesh as you
print it (every triangle kept), in its colours (single-colour models in their
first suggested colour; the site recolours them when the customer picks
another one).

Licences: the file is shared with the site, so its credit is written inside
it (designer, original title and link, licence and link, changes), and:
  - CC BY-ND models are shared only as published: the file is refused if
    models.csv lists a change, and it is left uncompressed (no rounding);
  - other models are compressed with Draco (positions kept to 1/65 536 of the
    model's size), which needs Node.js (npx downloads gltf-transform once);
  - any licence other than CC0, CC BY, CC BY-SA or CC BY-ND is refused.

Needs Python 3.8+, numpy and Pillow (pip install numpy pillow), and Node.js.
"""
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from apercu_3d import STORE, SITE, hex2lin, load, norm, site_colours, tidy_flat_paint  # noqa: E402

import csv  # noqa: E402

SHAREABLE = {'cc0', 'cc-by', 'cc-by-sa', 'cc-by-nd'}
GLTF_TRANSFORM = '@gltf-transform/cli@4.5.1'
SITE_NAME = 'https://teriiprint.store/'


def credit(m):
    lic = m['licence_name'] or m['licence']
    who = '« %s » par %s (%s)' % (m['original_title'], m['author'], m['url'])
    if m['licence'] == 'cc0':
        text = '%s, %s (domaine public).' % (who, lic)
    else:
        text = '%s, licence %s (%s).' % (who, lic, m['licence_url'])
    if m['licence'] == 'cc-by-sa':
        text += ' Ce fichier est partagé sous la même licence.'
    elif m['licence'] == 'cc-by-nd':
        text += ' Fichier tel que publié par son auteur.'
    text += ' Modifications : %s.' % (m['changes'].strip().rstrip('.') or 'aucune')
    text += ' Format converti en glTF par Terii Print (%s).' % SITE_NAME
    return text


def glb_bytes(V, T, face_colour, colours, materials_props, meta):
    """V: vertices (mm, Z up), T: triangles, face_colour: colour index per triangle."""
    lo, hi = V.min(0), V.max(0)
    P = (V - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]).astype(np.float32)
    binbuf = bytearray()
    views, accessors, prims, materials = [], [], [], []

    def add_view(data, target):
        while len(binbuf) % 4:
            binbuf.append(0)
        views.append({'buffer': 0, 'byteOffset': len(binbuf), 'byteLength': len(data), 'target': target})
        binbuf.extend(data)
        return len(views) - 1

    for k in np.unique(face_colour):
        faces = T[face_colour == k]
        used, inv = np.unique(faces, return_inverse=True)
        pos = P[used]
        idx = inv.reshape(-1)
        idx = idx.astype(np.uint16 if len(used) < 65536 else np.uint32)
        pv = add_view(pos.tobytes(), 34962)
        accessors.append({'bufferView': pv, 'componentType': 5126, 'count': len(pos), 'type': 'VEC3',
                          'min': pos.min(0).tolist(), 'max': pos.max(0).tolist()})
        iv = add_view(idx.tobytes(), 34963)
        accessors.append({'bufferView': iv, 'componentType': 5123 if idx.dtype == np.uint16 else 5125,
                          'count': len(idx), 'type': 'SCALAR'})
        rgb = colours[k]
        metal, rough = materials_props[k]
        materials.append({'name': 'couleur-%d' % len(materials),
                          'pbrMetallicRoughness': {'baseColorFactor': [float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0],
                                                   'metallicFactor': metal, 'roughnessFactor': rough},
                          'doubleSided': True})
        prims.append({'attributes': {'POSITION': len(accessors) - 2}, 'indices': len(accessors) - 1,
                      'material': len(materials) - 1})
    while len(binbuf) % 4:
        binbuf.append(0)
    gltf = {
        'asset': {'version': '2.0', 'generator': 'Terii Print tool/modele_3d.py',
                  'copyright': meta['credit'], 'extras': meta},
        'scene': 0,
        'scenes': [{'nodes': [0]}],
        # Millimetres and Z up (as printed) -> metres and Y up (glTF).
        'nodes': [{'mesh': 0, 'name': meta['title'], 'rotation': [-0.7071067811865476, 0, 0, 0.7071067811865476],
                   'scale': [0.001, 0.001, 0.001]}],
        'meshes': [{'name': meta['title'], 'primitives': prims}],
        'materials': materials,
        'accessors': accessors,
        'bufferViews': views,
        'buffers': [{'byteLength': len(binbuf)}],
    }
    js = json.dumps(gltf, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    js += b' ' * (-len(js) % 4)
    total = 12 + 8 + len(js) + 8 + len(binbuf)
    return (struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js
            + struct.pack('<II', len(binbuf), 0x004E4942) + bytes(binbuf))


def draco(src, dst):
    npx = shutil.which('npx') or shutil.which('npx.cmd')
    if not npx:
        raise RuntimeError('Node.js (npx) not found: install it from nodejs.org')
    cmd = [npx, '--yes', GLTF_TRANSFORM, 'draco', str(src), str(dst), '--method', 'edgebreaker',
           '--quantize-position', '16']
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or not Path(dst).exists():
        raise RuntimeError('gltf-transform: ' + (r.stderr or r.stdout)[-400:])


def colours_for(m, row, fil, cols):
    if int(row['couleurs'] or 1) > 1:
        return None
    first = [c for c in re.split(r'[;,]', m['colours_choice'] or m['colours_required']) if c.strip()]
    first = re.sub(r'\(.*?\)', '', first[0]) if first else ''
    return cols.get(norm(first), '#8c939b')


def convert(row, m, cols):
    V, T, E, fil, layers = load(STORE / row['fichier'])
    V = V - [0, 0, V[:, 2].min()]
    single = colours_for(m, row, fil, cols)
    if single is None:
        e = E.copy()
        if layers:
            cz = V[T].mean(axis=1)[:, 2]
            for top, ex, _ in layers:
                e = np.where(cz > top, ex, e)
        e = np.clip(e - 1, 0, max(len(fil), 1) - 1).astype(np.int64)
        e = tidy_flat_paint(V, T, e)
        colours = [hex2lin(c or '#888888') for c in (fil or ['#888888'])]
        props = [(0.0, 0.55)] * len(colours)
    else:
        e = np.zeros(len(T), np.int64)
        hexes = single.split('|')
        colours = [hex2lin(hexes[0])]
        props = [(0.25, 0.32)] if len(hexes) > 1 else [(0.0, 0.55)]  # silk: shinier
    meta = {'title': m['original_title'], 'author': m['author'], 'source': m['url'],
            'licence': m['licence_name'] or m['licence'], 'licence_url': m['licence_url'],
            'changes': m['changes'].strip() or 'aucune', 'shared_by': SITE_NAME}
    meta['credit'] = credit(m)
    return glb_bytes(V, T, e, colours, props, meta), len(T)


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
    cols, _ = site_colours()
    models = {r['id']: r for r in csv.DictReader(open(SITE / 'models.csv', encoding='utf-8-sig'))}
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
        out = SITE / 'photos' / (m['photo_folder'] or sid) / 'modele.glb'
        if out.exists() and not (redo_all or only):
            continue
        lic = m['licence'].strip().lower()
        if lic not in SHAREABLE:
            print('%-28s skipped: licence %s does not allow sharing the file' % (sid, m['licence']))
            continue
        if lic == 'cc-by-nd' and m['changes'].strip():
            print('%-28s skipped: CC BY-ND and models.csv lists a change' % sid)
            continue
        t1 = time.time()
        try:
            data, ntri = convert(row, m, cols)
            out.parent.mkdir(parents=True, exist_ok=True)
            if lic == 'cc-by-nd':
                out.write_bytes(data)
            else:
                with tempfile.TemporaryDirectory() as tmp:
                    raw = Path(tmp) / 'raw.glb'
                    raw.write_bytes(data)
                    draco(raw, Path(tmp) / 'out.glb')
                    shutil.copyfile(Path(tmp) / 'out.glb', out)
            done += 1
            print('%-28s %8d triangles  %6.2f MB  %.1f s' % (sid, ntri, out.stat().st_size / 1e6, time.time() - t1),
                  flush=True)
        except Exception as ex:
            print('%-28s FAILED: %s' % (sid, ex), flush=True)
    print('%d 3D model(s) written. Run dart run tool/index_photos.dart to test locally.' % done)


if __name__ == '__main__':
    main()
