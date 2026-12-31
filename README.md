# Terii Print — site vitrine (Flutter)

The shop's display website: customers browse the 3D-printed models, filter them,
fill a basket and send the order as one prepared message. No online payment,
no 3D files.

It is a Flutter web app, published on GitHub Pages. **The catalogue is a set of
CSV files**, so adding or changing a model never needs code: edit a CSV, add
photos, push, and the site updates itself in a few minutes.

```
web/catalogue/
  models.csv        one line per model (the database)
  colours.csv       the shared list of filament colours
  categories.csv    the category chips (Animaux marins, Porte-clés…)
  settings.csv      contact channel, N° TAHITI, where to find the prints
  photos/<folder>/  the photos of each model
  photos.json       list of the photos (made automatically, see below)
lib/                the app (Dart)
tool/index_photos.dart   lists the photos into photos.json
tool/add_model.py        adds a model from its link (see below)
tool/apercu_3d.py        draws the « Aperçu 3D » pictures from the 3MF files
tool/modele_3d.py        makes the 3D models customers can turn (modele.glb)
web/vendor/              the 3D viewer (<model-viewer>, Draco decoder, tp3d.js)
server/order-mailer/     e-mails confirmed orders (prepared, off; see its README)
test/               checks the CSV files before each deployment
.github/workflows/deploy.yml   builds and publishes on GitHub Pages
```

---

## Editing the catalogue

Open the CSV files in Excel, LibreOffice, or directly on GitHub (pencil icon).
In Excel, save as **« CSV UTF-8 »** to keep accents. Comma or semicolon
separators both work (French Excel writes semicolons).

### Add a model from its link

```
python tool/add_model.py https://www.printables.com/model/538160-articulated-bone-dragon
```

or double-click `tool\ajouter-modele.bat` and paste the link. The tool:

- stops if the model is already in models.csv (same site and model number);
- prefills title, author, licence, makes, colours, grams and price from your
  screening list `..\website\liste-modeles.csv`, and refuses models marked
  `rejected` there (unless `--force`);
- asks for the rest: French name and description, category, price, colours
  (a new colour can be added to colours.csv on the way), size, toy warning;
- copies the designer's photo from `..\website\licences\NN-<id>\photo-createur.*`
  and your own photos (`--photo file.jpg`), resized if Pillow is installed
  (`pip install pillow`);
- adds the line **hidden** (`visible = no`), updates photos.json, and says
  whether the site's rules will let it show, or why not. Use `--show` to add
  it visible.

It doesn't download the model page (Printables and MakerWorld block scripts,
and models are checked by hand). `--dry-run` shows the line without saving;
`--yes` with options (`--name`, `--description`, `--price`, `--colours`…) runs
without questions. `python tool/add_model.py --help` lists them all.

### models.csv

| Column | What it holds | Example |
|---|---|---|
| `id` | Unique name, lowercase, no spaces. Used in the link `#/modele/<id>` | `flexi-rex` |
| `visible` | `yes` to show the model, `no` to hide it. Hiding never deletes anything | `yes` |
| `name` | French name shown to customers | `T-rex articulé` |
| `description` | One short French sentence | `Le grand classique qui se tortille…` |
| `category` | An `id` from categories.csv | `animaux` |
| `price` | Price in frs, digits only | `1000` |
| `availability` | `sur-commande` (default) or `disponible` | `sur-commande` |
| `colours_required` | Multicolour prints: every colour needed, separated by `;`. What each colour is for can go in brackets | `jaune (fruit); vert (couronne)` |
| `colours_choice` | Single-colour prints: the colours the customer picks from, separated by `;` | `vert; orange` |
| `material` | Not shown on the site (kept for your own use) | `PLA` |
| `grams_per_item` | Filament per item, for the filament list. Empty = « à mesurer » | `19` |
| `size` | Not shown on the site (kept for your own use) | `≈ 8 × 7 cm` |
| `toy` | `yes` adds « Ne convient pas aux enfants de moins de 3 ans » | `yes` |
| `photo_folder` | Folder under `photos/`. Empty = same as `id` | `flexi-rex` |
| `photo_fit` | `contain` shows the whole photo instead of cropping it square | |
| `icon` | Drawing shown while there is no photo: turtle, shark, fish, manta, octopus, star, dino, lizard, dragon, flower, cube, wheel, cone, egg, slider, pineapple, keyring. Empty = the category's drawing | `dino` |
| `original_title` | Title on the model page (credit) | `Flexi Rex with stronger links` |
| `author` | Designer (credit, and « Photo : author ») | `DrLex` |
| `site` | Where the model is published | `Printables` |
| `url` | Link to the model page (https://…) | |
| `licence` | `cc0`, `cc-by`, `cc-by-sa`, `cc-by-nd`, `paid`… The label from the model page also works (`CC BY-SA 4.0`) | `cc-by-sa` |
| `licence_name`, `licence_url` | Shown in the credit. Empty = filled in from the licence | |
| `licence_end` | End date of a paid licence, `2027-06-30` or `30/06/2027`. After that date the model hides itself | |
| `changes` | Changes made to the model, in French (shown in the credit) | `Imprimé à 75 % de la taille d’origine` |
| `attribution` | Extra credit asked by the author: a link, or a sentence such as « Remix de … » | |
| `makes` | Number of real makes by other people | `2828` |
| `to_check` | Anything written here keeps the model off the site, with this reason on the check page | |
| `checked_on` | Date the licence was last checked | `2026-12-09` |

The number of colours is worked out by the site: every required colour, plus
one if the customer picks a colour. A model needs between 1 and 8.

### colours.csv

`id,name,hex,hex2,material` — each colour once. Models point to the `id` (or
the name). `hex2` gives a second tint for silk multicolour filament.

### categories.csv

`id,label,icon` — the chips above the grid, in this order. A category with no
model online doesn't show.

### settings.csv

| key | value |
|---|---|
| `contact_type` | `whatsapp`, `messenger`, `instagram`, `phone` (SMS) or `email` |
| `contact_value` | Number, page or account: `+689 87 12 34 56`, `@teriiprint` |
| `tahiti_number` | N° TAHITI shown in the footer |
| `shop_place` | Where the prints are sold, shown in the footer |
| `order_endpoint` | Address of the order e-mail service (in use). Empty = orders go by message |

While `contact_type` is empty, « Envoyer la commande » shows the order message
to copy, and the footer says « [coordonnées à compléter] ».

### The basket

Customers pick a colour and a quantity on a model's page, then « Ajouter au
panier ». The « Panier » button in the header (link `…/#/panier`) lists the
items with the total in frs. Before sending, the customer must give their
**full name, phone number and e-mail** (« Vos coordonnées »): the order can't
be sent until all three are valid (first and last name; 8 digits, or an
international number starting with + or 00; a real-looking e-mail address).
« Valider la commande » then shows the order to check, and « Envoyer la
commande » sends it by e-mail (next section). If that fails, or if
`order_endpoint` is empty, the order goes by message instead: the contact
channel opens with the whole order written, for example:

```
Ia ora na Terii Print ! Je voudrais commander :
- 2 × T-rex articulé (couleur : Orange) : 2 000 frs
- 1 × Porte-clés ananas (couleur : Jaune + Vert) : 800 frs
Total : 2 800 frs.

Nom : Teva Tetuanui
Téléphone : 87 12 34 56
E-mail : teva@mail.pf

Merci !
```

The contact details only go into the order: the site doesn't store them
(they are kept on screen during the visit only).

### Order e-mails (on)

`order_endpoint` is set, so checkout is « Valider la commande » then
« Envoyer la commande »: the order is e-mailed to teriiprint@outlook.com, then
the customer automatically receives an acknowledgement of receipt with an
order number. You confirm the order yourself afterwards, by replying to the
order e-mail (it holds a confirmation text to copy).
Setup (free Brevo and Cloudflare accounts) is in
[server/order-mailer/README.md](server/order-mailer/README.md).

The basket stays in the customer's browser (it survives closing the page) and
the site keeps no orders: the order exists once they send it, in your inbox.
Prices come from models.csv each time, and a model that is hidden or taken off
the site leaves the baskets by itself.

---

## Photos

Each model has a folder: `web/catalogue/photos/<photo_folder>/`. Put JPEG,
PNG or WebP files in it, about 1200 px on the long side.

- **Your own photos come first**, sorted by file name (`1.jpg`, `2.jpg`…,
  `10.jpg` after `9.jpg`). The first photo is the one on the model's card.
- Files whose name starts with **`createur`** are the designer's photos
  (`createur.webp`, then `createur-2.webp`, `createur-3.webp`…). They
  show « Photo : <author> » and come after yours. Only use them when the
  model's licence covers the designer's images, and never use photos from
  other people's makes.
- Files whose name starts with **`apercu`** are 3D previews drawn from the
  model's Creality Print file. They show « Aperçu 3D » and come last.
  `python tool/apercu_3d.py` draws them for every model that has none yet
  (`python tool/apercu_3d.py <id>` redoes one), from `..\model_storage`.
- **`modele.glb`** is the 3D model: it takes the place of `apercu.webp` in
  the model's window (the picture shows while it loads, and as its
  thumbnail, marked « 3D »). Customers turn it with a finger or the mouse;
  single-colour models take the colour they tap. `python tool/modele_3d.py`
  makes it from the 3MF in `..\model_storage` (every triangle kept, Draco
  compression through Node.js), `python tool/modele_3d.py <id>` redoes one.
  The file is shared with the site (anyone can save it), so it carries its
  credit inside, and the window says it is shared under the model's
  licence. CC BY-ND models are exported only as published (refused if
  models.csv lists a change) and uncompressed; licences other than CC0,
  CC BY, CC BY-SA and CC BY-ND are refused.
- With several pictures, the model's window shows a counter, thumbnails to
  jump to any picture, and ‹ › buttons.
- No photo: the card shows a drawing and « Photo bientôt ».

A web page can't list a folder, so the site reads `photos.json`. The GitHub
workflow rebuilds it at every deployment. To see new photos when testing on
your computer, run `dart run tool/index_photos.dart` first.

---

## Rules: when a model shows

A model with `visible = yes` shows only if all of these pass (same rules as
the prototype):

- licence allows selling prints: CC0, CC BY, CC BY-SA, CC BY-ND (no changes),
  or a paid licence with an end date that hasn't passed. NC, personal-use and
  unknown licences are refused;
- at least 1 make; between 1 and 8 colours, all present in colours.csv;
- full credit for CC BY licences (title, author, https link, licence);
- a name and a price; `to_check` empty.

**Check page:** open `…/#/verif` on the site (it isn't linked anywhere). It
lists the models blocked by a rule and why, the hidden ones, problems in the
files, and the filament needed by the models online.

---

## Run it on your computer

Install Flutter (stable), then in this folder:

```
flutter pub get
dart run tool/index_photos.dart
flutter run -d chrome
```

`flutter test` checks the CSV files; `flutter build web` makes the site in
`build/web`.

### What shows while the site starts

Flutter takes a few seconds to start on a slow phone connection. Meanwhile
`web/index.html` shows a plain-HTML copy of the top of the page: header,
banner, « Comment commander », the models section with grey cards (the only
loading animation) and the footer. Flutter replaces it at the same scroll
position once it has drawn the real page, then fetches the models.

If you change a text or the look of those parts in `lib/ui/home_page.dart`,
change `web/index.html` the same way, or visitors will see the copy change
when Flutter takes over.

## Publish on GitHub Pages

1. Create a repository on GitHub (for example `teriiprint-site`). GitHub Pages
   is free for public repositories: everything in this folder, hidden models
   included, will be readable by anyone. Keep licence proofs, costs and private
   notes elsewhere (they stay in `TeriiPrint\website\licences`).
2. Push this folder:
   ```
   git remote add origin https://github.com/<user>/teriiprint-site.git
   git push -u origin main
   ```
3. On GitHub: **Settings > Pages > Build and deployment > Source: GitHub Actions**.
4. The **Actions** tab shows « Publier le site ». When it is green, the site is
   at `https://<user>.github.io/teriiprint-site/`.

Every push to `main` publishes again.

### Your own domain: teriiprint.store

1. **DNS records**, where the domain's DNS is managed (Cloudflare, or the
   registrar where you bought it):

   | Type | Name | Value |
   | --- | --- | --- |
   | A | @ | 185.199.108.153 |
   | A | @ | 185.199.109.153 |
   | A | @ | 185.199.110.153 |
   | A | @ | 185.199.111.153 |
   | AAAA | @ | 2606:50c0:8000::153 |
   | AAAA | @ | 2606:50c0:8001::153 |
   | AAAA | @ | 2606:50c0:8002::153 |
   | AAAA | @ | 2606:50c0:8003::153 |
   | CNAME | www | terii-print.github.io |

   On Cloudflare, set them to « DNS only » (grey cloud), so GitHub can make
   the site's HTTPS certificate. Remove any parking records the registrar
   added for @ or www.
2. **First**, on GitHub: Settings > Secrets and variables > Actions >
   Variables > New repository variable: `BASE_HREF` = `/`. The site is then
   built for the root of the domain instead of `/website/`.
3. Settings > Pages > Custom domain: `teriiprint.store` > Save. When the DNS
   check is green, tick **Enforce HTTPS** (the certificate can take a while).
4. Actions > « Publier le site » > **Run workflow**, so the site is rebuilt.
   The old address, terii-print.github.io/website/, should then redirect
   to teriiprint.store.
5. Recommended: verify the domain for the organisation (Terii-Print >
   Settings > Pages > Add a domain, then the TXT record it shows), so no one
   else can use it for a GitHub Pages site.

---

Fonts: Fredoka and Nunito (SIL Open Font License, see `assets/fonts/`).
