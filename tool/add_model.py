#!/usr/bin/env python3
"""Add a model to the catalogue (web/catalogue/models.csv) from its URL.

    python tool/add_model.py https://www.printables.com/model/538160-articulated-bone-dragon

What it does:
  1. Stops if the model is already in models.csv (same site and model number).
  2. Prefills what it can from the screening list, ..\\website\\liste-modeles.csv:
     title, author, licence, makes, colours, grams, price. Rows marked
     "rejected" are refused unless you add --force.
  3. Asks for the rest: French name and description, category, colours, size…
  4. Sets up the photo folder: the designer's photo from
     ..\\website\\licences\\NN-<id>\\photo-createur.* (if found), and your own
     photos (--photo). Photos are resized for the web when Pillow is installed.
  5. Adds the line to models.csv, HIDDEN by default (visible = no), as the
     shop's rules ask: put it online yourself once you've checked it, or use --show.
  6. Updates photos.json and tells you whether the site's rules will let the
     model show, and why not.

It never downloads the model page: Printables and MakerWorld block scripts, and
the shop checks models by hand in the browser. Anything the screening list
doesn't have, you type in.

Options let it run without questions, e.g.:
    python tool/add_model.py URL --name "Dragon squelette" --description "…" \\
        --category animaux --price 1500 --colours "blanc; noir" --yes

Needs Python 3.8+. Optional: pip install pillow (to resize photos).
"""
import argparse
import csv
import io
import json
import re
import shutil
import sys
import unicodedata
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOGUE = ROOT / 'web' / 'catalogue'
DEFAULT_SCREENING = ROOT.parent / 'website' / 'liste-modeles.csv'
DEFAULT_LICENCES = ROOT.parent / 'website' / 'licences'
PHOTO_EXT = ('.webp', '.jpg', '.jpeg', '.png', '.gif')
MAX_PHOTO_SIDE = 1200

SITES = {'printables': 'Printables', 'makerworld': 'MakerWorld', 'thingiverse': 'Thingiverse'}
LICENCES = {
    'cc0': ('CC0 1.0', 'https://creativecommons.org/publicdomain/zero/1.0/'),
    'cc-by': ('CC BY 4.0', 'https://creativecommons.org/licenses/by/4.0/'),
    'cc-by-sa': ('CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0/'),
    'cc-by-nd': ('CC BY-ND 4.0', 'https://creativecommons.org/licenses/by-nd/4.0/'),
    'paid': ('Licence commerciale', ''),
}
CREDIT_LICENCES = ('cc-by', 'cc-by-sa', 'cc-by-nd')

# Words in the original title that suggest a category (first match wins).
CATEGORY_HINTS = [
    ('porte-cles', ['keychain', 'keyring', 'key chain', 'key ring', 'porte-cle']),
    ('fidgets', ['fidget', 'spinner', 'clicker', 'clicky', 'kinetic', 'infinity cube']),
    ('bureau', ['bookmark', 'pen holder', 'pencil', 'phone stand', 'phone holder', 'clip', 'desk']),
    ('marins', ['shark', 'fish', 'turtle', 'octopus', 'whale', 'dolphin', 'crab', 'manta', 'seahorse',
                'starfish', 'orca', 'jellyfish', 'shrimp', 'shell', 'coral', 'seal', 'manatee', 'squid']),
    ('jouets', ['toy', 'puzzle', 'boat', 'game', 'tractor', 'excavator', 'spinning top', 'maze']),
    ('deco', ['planter', 'pot', 'vase', 'ornament', 'bookend', 'statue', 'low poly', 'lowpoly', 'voronoi',
              'snowflake', 'flower', 'decor']),
    ('animaux', ['flexi', 'articulated', 'dragon', 'dino', 'cat', 'dog', 'bear', 'frog', 'bird', 'animal']),
]

ARGS = None


# ---------------------------------------------------------------- small helpers

def say(text=''):
    print(text, flush=True)


def die(text):
    print('\n' + text, file=sys.stderr)
    sys.exit(1)


def normalize(s):
    s = unicodedata.normalize('NFD', str(s or '').strip().lower())
    return ''.join(c for c in s if unicodedata.category(c) != 'Mn').replace('œ', 'oe').replace('æ', 'ae')


def slugify(s, limit=40):
    s = re.sub(r'[^a-z0-9]+', '-', normalize(s)).strip('-')
    if len(s) > limit:
        s = s[:limit].rsplit('-', 1)[0]
    return s


def first_number(s):
    m = re.search(r'\d+(?:[.,]\d+)?', str(s or ''))
    return m.group(0).replace(',', '.') if m else ''


def fmt_number(s):
    """'19.0' -> '19', '7.60' -> '7.6'."""
    if s == '':
        return ''
    v = float(s)
    return str(int(v)) if v == int(v) else str(round(v, 1))


def normalize_licence(raw):
    """Same rules as the site (lib/data/catalogue.dart)."""
    s = re.sub(r'[^a-z0-9]+', ' ', normalize(raw)).strip()
    if not s:
        return ''
    w = ' %s ' % s
    if ' nc ' in w or 'noncommercial' in s or 'non commercial' in s:
        return 'nc'
    if ' cc0 ' in w or ' cc 0 ' in w or 'public domain' in s or 'domaine public' in s:
        return 'cc0'
    if ' nd ' in w or 'noderiv' in s or 'no deriv' in s:
        return 'cc-by-nd'
    if ' sa ' in w or 'sharealike' in s or 'share alike' in s:
        return 'cc-by-sa'
    if ' by ' in w or 'attribution' in s:
        return 'cc-by'
    if s.startswith('paid') or any(k in s for k in ('payant', 'commercial', 'abonnement', 'membership')):
        return 'paid'
    if any(k in s for k in ('personal', 'personnel', 'all rights', 'standard digital')) or s in ('none', 'aucune'):
        return 'personal'
    return 'other'


def model_key(url):
    """(site, model number) so the same model is recognised whatever the slug."""
    u = url.strip()
    for site, pattern in (('printables', r'printables\.com/(?:[a-z]{2}/)?model/(\d+)'),
                          ('makerworld', r'makerworld\.com/(?:[a-z-]+/)?models/(\d+)'),
                          ('thingiverse', r'thingiverse\.com/thing:(\d+)')):
        m = re.search(pattern, u, re.I)
        if m:
            return site, m.group(1)
    return 'url', re.sub(r'[#?].*$', '', u.lower()).rstrip('/')


def clean_url(url):
    u = re.sub(r'[#?].*$', '', url.strip())
    m = re.match(r'(https?://[^/]*printables\.com/(?:[a-z]{2}/)?model/\d+[^/]*)', u, re.I)
    if m:
        return m.group(1)
    m = re.match(r'(https?://[^/]*makerworld\.com/(?:[a-z-]+/)?models/\d+[^/]*)', u, re.I)
    if m:
        return m.group(1)
    return u.rstrip('/')


def url_slug(url):
    m = re.search(r'/models?/\d+-([^/?#]+)', url)
    return m.group(1) if m else ''


def site_name(url):
    site = model_key(url)[0]
    if site in SITES:
        return SITES[site]
    m = re.match(r'https?://(?:www\.)?([^/]+)', url)
    return m.group(1) if m else ''


# ---------------------------------------------------------------- CSV files

def count_outside_quotes(line, ch):
    n, q = 0, False
    for c in line:
        if c == '"':
            q = not q
        elif c == ch and not q:
            n += 1
    return n


class CsvFile:
    """A CSV file read as Excel may have saved it (comma or semicolon,
    UTF-8 or Windows-1252). New lines are appended in the same format."""

    def __init__(self, path):
        self.path = Path(path)
        raw = self.path.read_bytes()
        try:
            text = raw.decode('utf-8-sig')
            self.encoding = 'utf-8'
        except UnicodeDecodeError:
            text = raw.decode('cp1252')
            self.encoding = 'cp1252'
        self.newline = '\r\n' if '\r\n' in text else '\n'
        first = text.split('\n', 1)[0]
        self.delim = ';' if count_outside_quotes(first, ';') > count_outside_quotes(first, ',') else ','
        rows = list(csv.reader(io.StringIO(text, newline=''), delimiter=self.delim))
        self.columns = [h.strip() for h in rows[0]] if rows else []
        keys = [c.lower() for c in self.columns]
        self.rows = [{k: v.strip() for k, v in zip(keys, r)} for r in rows[1:] if any(c.strip() for c in r)]
        self.ends_with_newline = text.endswith('\n') or not text

    def check_writable(self):
        try:
            with open(self.path, 'ab'):
                pass
        except PermissionError:
            die('%s is open in another program (Excel?). Close it and run again.' % self.path.name)

    def append(self, row):
        buf = io.StringIO()
        csv.writer(buf, delimiter=self.delim, lineterminator=self.newline).writerow(
            [row.get(c.lower(), '') for c in self.columns])
        line = buf.getvalue()
        if not self.ends_with_newline:
            line = self.newline + line
        with open(self.path, 'ab') as f:
            f.write(line.encode(self.encoding, errors='replace'))
        self.ends_with_newline = True


# ---------------------------------------------------------------- questions

def ask(label, default='', required=False, check=None, option=None):
    """Ask a question; Enter keeps the default. With --yes, takes the default."""
    if ARGS.yes:
        if required and not default:
            die('Missing: %s. Give it with %s, or run without --yes.' % (label.strip(), option or 'an option'))
        if check and default and check(default):
            die('%s: %s' % (label.strip(), check(default)))
        return default
    while True:
        shown = ' [%s]' % default if default else ''
        try:
            value = input('%s%s: ' % (label, shown)).strip()
        except EOFError:
            die('Stopped.')
        value = value or default
        if required and not value:
            say('  This one is needed.')
            continue
        if value and check:
            err = check(value)
            if err:
                say('  ' + err)
                continue
        return value


def ask_yes(label, default=True):
    if ARGS.yes:
        return default
    while True:
        try:
            value = input('%s [%s]: ' % (label, 'Y/n' if default else 'y/N')).strip().lower()
        except EOFError:
            die('Stopped.')
        if not value:
            return default
        if value[0] in 'yo':
            return True
        if value[0] == 'n':
            return False


def ask_choice(label, choices, default):
    """choices: list of (value, text)."""
    if ARGS.yes:
        return default
    for i, (_, text) in enumerate(choices, 1):
        say('  %d. %s' % (i, text))
    d = next((str(i) for i, (v, _) in enumerate(choices, 1) if v == default), '')
    while True:
        value = ask(label, d)
        if value.isdigit() and 1 <= int(value) <= len(choices):
            return choices[int(value) - 1][0]
        for v, text in choices:
            if normalize(value) in (normalize(v), normalize(text)):
                return v
        say('  Type a number from the list.')


# ---------------------------------------------------------------- colours

def colour_lookup(colours):
    m = {}
    for c in colours.rows:
        m[normalize(c['id'])] = c['id']
        m[normalize(c.get('name', ''))] = c['id']
    return m


def parse_colours(text, colours, allow_new=True):
    """'Jaune (fruit); vert' -> 'jaune (fruit); vert'. Unknown names can be
    added to colours.csv on the way."""
    out = []
    for part in re.split(r'[;|]', text or ''):
        p = part.strip()
        if not p:
            continue
        m = re.match(r'^(.*?)\s*\((.*)\)\s*$', p)
        name, use = (m.group(1).strip(), m.group(2).strip()) if m else (p, '')
        cid = colour_lookup(colours).get(normalize(name))
        if cid is None:
            if not allow_new or ARGS.yes:
                die('Colour "%s" is not in colours.csv. Add it there first, or run without --yes.' % name)
            say('  "%s" is a new colour.' % name)
            if not ask_yes('  Add "%s" to colours.csv?' % name):
                return None
            cid = new_colour(name, colours)
        out.append('%s (%s)' % (cid, use) if use else cid)
    return '; '.join(out)


def new_colour(name, colours):
    cid = slugify(name, 30)
    while cid in {c['id'] for c in colours.rows}:
        cid += '-2'
    hexv = ask('  Tint for %s (#rrggbb)' % name, required=True,
               check=lambda v: None if re.match(r'^#?[0-9a-fA-F]{6}$', v) else 'Write it like #2f9e57.')
    hexv = '#' + hexv.lstrip('#').lower()
    material = ask('  Material', 'PLA')
    PENDING_COLOURS.append({'id': cid, 'name': name.strip()[:1].upper() + name.strip()[1:], 'hex': hexv,
                            'hex2': '', 'material': material})
    colours.rows.append(PENDING_COLOURS[-1])
    return cid


PENDING_COLOURS = []


# ---------------------------------------------------------------- photos

def find_licence_folder(licences_dir, ids, url):
    """The model's folder of licence proofs: named NN-<id>, or holding the
    downloaded files, whose names carry the URL slug (Printables, MakerWorld)
    or the thing number (Thingiverse)."""
    if not licences_dir or not Path(licences_dir).is_dir():
        return None
    folders = sorted(d for d in Path(licences_dir).iterdir() if d.is_dir())
    for d in folders:
        if any(re.fullmatch(r'\d+-' + re.escape(i), d.name) for i in ids if i):
            return d
    site, number = model_key(url)
    slug = url_slug(url).lower()
    for d in folders:
        for f in d.iterdir():
            n = f.name.lower()
            if not n.endswith('.zip') and not f.is_dir():
                continue
            if len(slug) >= 5 and slug in n:
                return d
            if site == 'thingiverse' and re.search(r'(?<!\d)%s(?!\d)' % number, n):
                return d
    return None


def save_photo(src, folder, stem):
    """Copies a photo into the model's folder, resized to the web size when
    Pillow is installed. Returns the file name."""
    src = Path(src)
    try:
        from PIL import Image
    except ImportError:
        Image = None
    if Image is not None:
        im = Image.open(src)
        try:
            im.seek(0)
        except EOFError:
            pass
        im = im.convert('RGBA') if im.mode in ('RGBA', 'LA', 'P') else im.convert('RGB')
        if im.mode == 'RGBA' and im.getextrema()[3][0] == 255:
            im = im.convert('RGB')
        w, h = im.size
        k = min(1.0, MAX_PHOTO_SIDE / max(w, h))
        if k < 1:
            im = im.resize((round(w * k), round(h * k)), Image.LANCZOS)
        name = stem + '.webp'
        im.save(folder / name, 'WEBP', quality=80, method=4)
        return name
    name = stem + src.suffix.lower()
    shutil.copyfile(src, folder / name)
    return name


def write_photo_index():
    """Same output as tool/index_photos.dart."""
    root = CATALOGUE / 'photos'
    index = {}
    for d in sorted((p for p in root.iterdir() if p.is_dir()), key=lambda p: p.name):
        files = sorted(f.name for f in d.iterdir()
                       if f.is_file() and not f.name.startswith('.') and f.suffix.lower() in PHOTO_EXT + ('.glb',))
        if files:
            index[d.name] = files
    with open(CATALOGUE / 'photos.json', 'w', encoding='utf-8', newline='\n') as f:
        f.write(json.dumps(index, indent=1, ensure_ascii=False) + '\n')


# ---------------------------------------------------------------- the site's rules

def rule_issues(row, colours, today):
    """Same rules as the site: why a visible model would not show."""
    out = []
    lic = normalize_licence(row['licence'])
    if not lic:
        out.append('Aucune licence indiquée.')
    elif lic == 'nc':
        out.append('Licence non commerciale (NC) : la vente des impressions est interdite.')
    elif lic == 'personal':
        out.append('Licence « usage personnel » : la vente est interdite sans licence commerciale à part.')
    elif lic == 'other':
        out.append('Licence GPL, BSD, Apache, CERN ou autre : à vérifier avant de l’afficher.')
    elif lic == 'paid' and not row['licence_end']:
        out.append('Licence payante : indiquez sa date de fin (licence_end).')
    if row['licence_end'] and row['licence_end'] < today:
        out.append('Licence expirée.')
    if lic == 'cc-by-nd' and row['changes'] and not re.match(r'^aucune?\.?$', row['changes'], re.I):
        out.append('Licence CC BY-ND : aucune modification permise.')
    if not int(first_number(row['makes']).split('.')[0] or 0) > 0:
        out.append('0 make : il faut au moins une impression réelle postée par quelqu’un d’autre.')
    known = colour_lookup(colours)
    req = [p for p in re.split(r'[;|]', row['colours_required']) if p.strip()]
    choice = [p for p in re.split(r'[;|]', row['colours_choice']) if p.strip()]
    for p in req + choice:
        name = re.sub(r'\s*\(.*\)\s*$', '', p.strip())
        if normalize(name) not in known:
            out.append('Couleur inconnue : %s.' % name)
    n = len(req) + (1 if choice else 0)
    if n < 1:
        out.append('Aucune couleur choisie.')
    if n > 8:
        out.append('%d couleurs : le maximum est 8.' % n)
    if lic in CREDIT_LICENCES:
        miss = [label for label, ok in (
            ('le titre original', row['original_title']), ('l’auteur', row['author']),
            ('le lien du modèle', re.match(r'^https://\S+$', row['url'])),
            ('le nom de la licence', row['licence_name']),
            ('le lien de la licence', re.match(r'^https://\S+$', row['licence_url']))) if not ok]
        if miss:
            out.append('Crédit incomplet : il manque %s.' % ', '.join(miss))
    if not row['name']:
        out.append('Nom manquant.')
    if not int(row['price'] or 0) > 0:
        out.append('Prix manquant.')
    if row['to_check']:
        out.append('À vérifier : ' + row['to_check'])
    return out


# ---------------------------------------------------------------- main

def main():
    global ARGS
    p = argparse.ArgumentParser(description='Add a model to web/catalogue/models.csv from its URL.')
    p.add_argument('url', help='Link to the model page (Printables, MakerWorld, Thingiverse…)')
    p.add_argument('--id', help='Short name used in links and for the photo folder')
    p.add_argument('--name', help='French name shown to customers')
    p.add_argument('--description', help='One short French sentence')
    p.add_argument('--category', help='Category id from categories.csv')
    p.add_argument('--price', help='Price in frs')
    p.add_argument('--colours', help='Colours the customer chooses from, e.g. "vert; orange"')
    p.add_argument('--required', help='Colours a multicolour print needs, e.g. "jaune (fruit); vert (couronne)"')
    p.add_argument('--size', help='e.g. "≈ 8 × 7 cm"')
    p.add_argument('--toy', choices=['yes', 'no'], help='Adds the under-3 warning')
    p.add_argument('--material', help='Default PLA')
    p.add_argument('--grams', help='Grams of filament per item')
    p.add_argument('--title', help='Original title on the model page')
    p.add_argument('--author', help="Designer's name on the model page")
    p.add_argument('--licence', help='As written on the model page, e.g. "CC BY-SA 4.0"')
    p.add_argument('--makes', help='Number of makes by other people')
    p.add_argument('--changes', help='Changes made to the model, in French')
    p.add_argument('--attribution', help='Extra credit the author asks for (link or sentence)')
    p.add_argument('--photo', action='append', default=[], help='One of your own photos (repeat for more)')
    p.add_argument('--designer-photo', help="The designer's photo, if not in the licences folder")
    p.add_argument('--no-designer-photo', action='store_true', help="Don't use the designer's photo")
    p.add_argument('--show', action='store_true', help='Add it visible (default: hidden until you check it)')
    p.add_argument('--force', action='store_true', help='Add it even if the screening list rejected it')
    p.add_argument('--yes', '-y', action='store_true', help="Don't ask questions: use options and what is known")
    p.add_argument('--dry-run', action='store_true', help='Show the new line without changing anything')
    p.add_argument('--screening', default=str(DEFAULT_SCREENING), help='Screening list (liste-modeles.csv)')
    p.add_argument('--licences', default=str(DEFAULT_LICENCES), help='Folder of licence proofs')
    ARGS = p.parse_args()
    try:
        sys.stdout.reconfigure(errors='replace')
    except AttributeError:
        pass

    url = clean_url(ARGS.url)
    if not re.match(r'^https://', url):
        die('Give the full link to the model page, starting with https://')
    key = model_key(url)
    models = CsvFile(CATALOGUE / 'models.csv')
    colours = CsvFile(CATALOGUE / 'colours.csv')
    categories = CsvFile(CATALOGUE / 'categories.csv')
    say('Adding %s' % url)

    # 1. Already on the site?
    for r in models.rows:
        if r.get('url') and model_key(r['url']) == key:
            die('Already in models.csv: "%s" (id %s, visible = %s). Nothing changed.'
                % (r.get('name'), r.get('id'), r.get('visible')))

    # 2. Screening list
    s = {}
    screening = Path(ARGS.screening)
    if screening.is_file():
        for r in CsvFile(screening).rows:
            if r.get('url') and model_key(r['url']) == key:
                s = r
                break
        if s:
            say('Found in %s: status "%s"%s.' % (screening.name, s.get('status', ''),
                ', checked ' + s['checked_on'] if s.get('checked_on') else ''))
            if s.get('status', '').lower() == 'rejected' and not ARGS.force:
                die('This model was rejected during screening: %s\nAdd --force to add it anyway.'
                    % (s.get('notes') or 'see the notes in the screening list'))
        else:
            say('Not in %s: you will type the details from the model page.' % screening.name)
    else:
        say('Screening list not found (%s): you will type the details from the model page.' % screening)
    lic_folder = find_licence_folder(ARGS.licences, [ARGS.id or '', s.get('id', '')], url)
    if lic_folder:
        say('Licence folder: %s' % lic_folder)
    say()

    # 3. What the model page says (credit and rules)
    say('From the model page:')
    title = ARGS.title or ask('  Original title', s.get('title') or url_slug(url).replace('-', ' ').capitalize(),
                              required=True, option='--title')
    author = ARGS.author or ask('  Author', s.get('author', ''), required=True, option='--author')
    lic_raw = ARGS.licence or s.get('licence', '')
    lic_note = re.search(r'\((.*)\)', lic_raw)
    if lic_note:
        say('  Note on the licence: %s' % lic_note.group(1))
    lic_raw = ARGS.licence or ask('  Licence (e.g. CC BY-SA 4.0)', lic_raw, required=True, option='--licence')
    lic = normalize_licence(lic_raw)
    if lic in ('nc', 'personal'):
        die('Licence "%s" doesn\'t allow selling prints. Nothing changed.' % lic_raw)
    licence_end = ''
    if lic == 'paid':
        licence_end = ask('  End date of your paid licence (AAAA-MM-JJ)', required=True,
                          check=lambda v: None if re.match(r'^\d{4}-\d{2}-\d{2}$', v) else 'Format: 2027-06-30')
    makes = ARGS.makes or ask('  Makes by other people', first_number(s.get('makes', '')), required=True,
                              check=lambda v: None if v.isdigit() else 'A number, please.', option='--makes')
    say()

    # 4. What customers see
    say('For the site (in French):')
    name = ARGS.name or ask('  Name', required=True, option='--name')
    description = ARGS.description or ask('  Short description', required=True, option='--description')
    cats = [(c['id'], c.get('label') or c['id']) for c in categories.rows]
    guess = ARGS.category or next((cid for cid, words in CATEGORY_HINTS
                                   if any(cid == c for c, _ in cats) and any(w in normalize(title) for w in words)),
                                  cats[0][0])
    if ARGS.category and ARGS.category not in [c for c, _ in cats]:
        die('Category "%s" is not in categories.csv.' % ARGS.category)
    category = ARGS.category or ask_choice('  Category', cats, guess)
    price = ARGS.price or ask('  Price in frs', first_number(s.get('price_xpf', '')).split('.')[0], required=True,
                              check=lambda v: None if v.isdigit() else 'Digits only, e.g. 800.', option='--price')
    if not 500 <= int(price) <= 5000:
        say('  Note: %s frs is outside the usual 500–5 000 frs range.' % price)

    # Colours
    names = ', '.join(c.get('name') or c['id'] for c in colours.rows)
    say('  Colours in colours.csv: %s' % names)
    suggested = s.get('suggested_colours', '')
    multi = int(first_number(s.get('colours_needed', '')) or 1) > 1
    if ARGS.required is not None or ARGS.colours is not None:
        required = parse_colours(ARGS.required or '', colours)
        choice = parse_colours(ARGS.colours or '', colours)
    else:
        multi = ask_yes('  Does one item need several colours (multicolour print)?', multi)
        while True:
            if multi:
                text = ask('  Colours it needs, separated by ; (what each is for in brackets)',
                           suggested, required=True, option='--required')
                required, choice = parse_colours(text, colours), ''
                ok = required is not None
            else:
                text = ask('  Colours the customer can choose from, separated by ;', suggested,
                           required=True, option='--colours')
                required, choice = '', parse_colours(text, colours)
                ok = choice is not None
            if ok:
                break
    ids = [re.sub(r'\s*\(.*$', '', p).strip() for p in re.split(r'[;|]', required + ';' + choice) if p.strip()]
    if len(ids) > 8:
        die('%d colours: the maximum is 8.' % len(ids))
    material = ARGS.material or ask('  Material', 'PLA / PLA Silk' if 'soie-multi' in ids else 'PLA')
    grams = ARGS.grams or ask('  Grams per item (empty = à mesurer)', fmt_number(first_number(s.get('grams_per_item', ''))))
    size = ARGS.size if ARGS.size is not None else ask('  Size (e.g. ≈ 8 × 7 cm)')
    toy = (ARGS.toy == 'yes') if ARGS.toy else ask_yes(
        '  Toy? (adds « Ne convient pas aux enfants de moins de 3 ans »)', category not in ('deco', 'bureau'))
    changes = ARGS.changes if ARGS.changes is not None else ask('  Changes to the model (empty = aucune)')
    if lic == 'cc-by-nd' and changes:
        die('CC BY-ND: the model must be printed exactly as published, so no changes. Nothing changed.')
    attribution = ARGS.attribution if ARGS.attribution is not None else ask(
        '  Extra credit asked by the author, or « Remix de … » (empty = none)')

    # id
    existing = {r.get('id') for r in models.rows}
    folder_id = re.sub(r'^\d+-', '', lic_folder.name) if lic_folder else ''
    default_id = ARGS.id or s.get('id') or folder_id or slugify(url_slug(url) or title)
    while default_id in existing:
        default_id += '-2'
    model_id = ask('  Short id (for the link and the photo folder)', default_id, required=True,
                   check=lambda v: ('Lowercase letters, digits and - only.' if not re.fullmatch(r'[a-z0-9-]+', v)
                                    else 'Already used.' if v in existing else None))
    say()

    # 5. Photos
    photo_dir = CATALOGUE / 'photos' / model_id
    designer = None
    if ARGS.designer_photo:
        designer = Path(ARGS.designer_photo)
    elif lic_folder and not ARGS.no_designer_photo:
        found = sorted(f for f in lic_folder.iterdir() if f.name.lower().startswith('photo-createur'))
        if found and ask_yes("Use the designer's photo %s? (only if the licence covers it)" % found[0], True):
            designer = found[0]
    own = [Path(x) for x in ARGS.photo]
    if not ARGS.yes and not ARGS.photo:
        more = ask('Your own photos (file paths separated by ;, empty = none)')
        own = [Path(x.strip().strip('"')) for x in more.split(';') if x.strip()]
    for f in own + ([designer] if designer else []):
        if not f.is_file():
            die('Photo not found: %s' % f)

    # The new line
    lic_name, lic_url = LICENCES.get(lic, ('', ''))
    row = {
        'id': model_id,
        'visible': 'yes' if ARGS.show else 'no',
        'name': name,
        'description': description,
        'category': category,
        'price': price,
        'availability': 'sur-commande',
        'colours_required': required,
        'colours_choice': choice,
        'material': material,
        'grams_per_item': fmt_number(first_number(grams)),
        'size': size,
        'toy': 'yes' if toy else 'no',
        'photo_folder': model_id,
        'photo_fit': '',
        'icon': '',
        'original_title': title,
        'author': author,
        'site': site_name(url),
        'url': url,
        'licence': lic,
        'licence_name': lic_name if lic in LICENCES else lic_raw,
        'licence_url': lic_url,
        'licence_end': licence_end,
        'changes': changes,
        'attribution': attribution,
        'makes': makes,
        'to_check': ('Statut « to-check » dans la liste de sélection.'
                     if s.get('status', '').lower() == 'to-check' else ''),
        'checked_on': s.get('checked_on') or date.today().isoformat(),
    }
    issues = rule_issues(row, colours, date.today().isoformat())

    say('New line for models.csv:')
    for k in ('id', 'visible', 'name', 'category', 'price', 'colours_required', 'colours_choice', 'licence', 'makes'):
        if row[k]:
            say('  %-17s %s' % (k, row[k]))
    say('  %-17s %s' % ('photos', ', '.join(
        [str(f) for f in own] + (['%s (designer)' % designer] if designer else [])) or 'none (« Photo bientôt »)'))
    if PENDING_COLOURS:
        say('  %-17s %s' % ('new colours', ', '.join(c['name'] for c in PENDING_COLOURS)))
    if ARGS.dry_run:
        say('\nDry run: nothing changed.')
        return
    if not ask_yes('\nSave it?', True):
        die('Nothing changed.')

    # Write: check the files can be written first (Excel locks open files).
    models.check_writable()
    if PENDING_COLOURS:
        colours.check_writable()
    if own or designer:
        photo_dir.mkdir(parents=True, exist_ok=True)
        start = 1 + len([f for f in photo_dir.iterdir() if f.stem.isdigit()])
        for i, f in enumerate(own):
            save_photo(f, photo_dir, str(start + i))
        if designer:
            save_photo(designer, photo_dir, 'createur')
    for c in PENDING_COLOURS:
        colours.append(c)
    models.append(row)
    write_photo_index()

    # Report
    say('\nAdded "%s" to models.csv%s.' % (name, '' if ARGS.show else ', hidden (visible = no)'))
    try:
        from PIL import Image  # noqa: F401
    except ImportError:
        if own or designer:
            say('Photos copied as they are. Install Pillow (pip install pillow) to resize them for the web.')
    if issues:
        say('The site will NOT show it until this is fixed:')
        for i in issues:
            say('  - ' + i)
    elif ARGS.show:
        say('It passes the site\'s rules and will show once you publish.')
    else:
        say("It passes the site's rules. To put it online, set visible to yes in models.csv.")
    if not lic_folder or not any(f.name.lower().startswith('preuve-licence') for f in lic_folder.iterdir()):
        say('No licence proof found in %s: save the dated PDF of the model page before showing it.'
            % (Path(ARGS.licences) / ('NN-' + model_id)))
    say('\nTo publish: git add -A, git commit -m "Ajoute %s", git push.' % model_id)


if __name__ == '__main__':
    main()
