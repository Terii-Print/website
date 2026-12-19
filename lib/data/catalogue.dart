import 'dart:ui' show Color;

import 'csv.dart';

/// The whole catalogue, read from the CSV files in web/catalogue/.
class Catalogue {
  Catalogue({
    required this.models,
    required this.colours,
    required this.categories,
    required this.settings,
    required this.warnings,
  });

  final List<Model> models;
  final Map<String, TpColour> colours;
  final List<Category> categories;
  final Settings settings;

  /// Problems in the files themselves (unknown column, duplicate id...),
  /// shown on the #/verif page.
  final List<String> warnings;

  /// The models customers can see: switched on and passing every rule.
  List<Model> get live => models.where((m) => m.live).toList();

  TpColour colour(String id) =>
      colours[id] ?? TpColour(id: id, name: id, hex: const Color(0xFFCCCCCC), material: 'PLA');

  String categoryLabel(String id) {
    for (final c in categories) {
      if (c.id == id) return c.label;
    }
    return 'Autre';
  }

  Category? category(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Model? byId(String id) {
    for (final m in models) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Builds the catalogue from the text of each CSV file and the photo index
  /// (folder name -> file names, as written by tool/index_photos.dart).
  factory Catalogue.parse({
    required String modelsCsv,
    required String coloursCsv,
    required String categoriesCsv,
    String settingsCsv = '',
    Map<String, List<String>> photoIndex = const {},
    String photoBase = 'catalogue/photos/',
    DateTime? today,
  }) {
    final warnings = <String>[];
    final todayStr = isoDate(today ?? DateTime.now());

    // Colours
    final colours = <String, TpColour>{};
    final ct = readTable(coloursCsv);
    for (final r in ct.records) {
      final id = r['id'];
      if (id.isEmpty) continue;
      final hex = parseHex(r['hex']);
      if (hex == null) warnings.add('colours.csv, ligne ${r.line} : teinte « ${r['hex']} » illisible (format #rrggbb).');
      colours[id] = TpColour(
        id: id,
        name: r['name'].isEmpty ? id : r['name'],
        hex: hex ?? const Color(0xFFCCCCCC),
        hex2: parseHex(r['hex2']),
        material: r['material'].isEmpty ? 'PLA' : r['material'],
      );
    }

    // Categories
    final categories = <Category>[];
    for (final r in readTable(categoriesCsv).records) {
      if (r['id'].isEmpty) continue;
      categories.add(Category(id: r['id'], label: r['label'].isEmpty ? r['id'] : r['label'], icon: r['icon']));
    }

    // Settings
    final s = <String, String>{};
    for (final r in readTable(settingsCsv).records) {
      if (r['key'].isNotEmpty) s[r['key'].toLowerCase()] = r['value'];
    }
    final settings = Settings(
      contactType: (s['contact_type'] ?? '').toLowerCase(),
      contactValue: s['contact_value'] ?? '',
      tahitiNumber: s['tahiti_number'] ?? '',
      shopPlace: s['shop_place'] ?? '',
      orderEndpoint: (s['order_endpoint'] ?? '').trim(),
    );

    // Colour lookup by id or by name (accents and case ignored)
    final byName = <String, String>{};
    for (final c in colours.values) {
      byName[normalize(c.id)] = c.id;
      byName[normalize(c.name)] = c.id;
    }

    final mt = readTable(modelsCsv);
    for (final col in requiredColumns) {
      if (!mt.has(col)) warnings.add('models.csv : colonne « $col » absente.');
    }
    final models = <Model>[];
    final seen = <String>{};
    for (final r in mt.records) {
      final id = r['id'];
      if (id.isEmpty && r['name'].isEmpty) continue;
      final issues = <String>[];
      final unknown = <String>[];

      List<ColourUse> colourList(String text) {
        final out = <ColourUse>[];
        for (final part in text.split(RegExp(r'[;|]'))) {
          final p = part.trim();
          if (p.isEmpty) continue;
          final m = RegExp(r'^(.*?)\s*\((.*)\)\s*$').firstMatch(p);
          final name = (m?.group(1) ?? p).trim();
          final use = m?.group(2)?.trim();
          final cid = byName[normalize(name)];
          if (cid == null) {
            unknown.add(name);
          } else {
            out.add(ColourUse(cid, (use == null || use.isEmpty) ? null : use));
          }
        }
        return out;
      }

      final lic = normalizeLicence(r['licence']);
      final defaults = licenceDefaults[lic];
      final folder = r['photo_folder'].isEmpty ? id : r['photo_folder'];
      final files = [...(photoIndex[folder] ?? const <String>[])];
      final model3d = files.where(is3dModelFile).toList()..sort();
      files.removeWhere(is3dModelFile);
      files.sort(comparePhotoFiles);

      final m = Model(
        id: id,
        visible: parseBool(r['visible']),
        name: r['name'],
        description: r['description'],
        category: r['category'],
        price: parseInt(r['price']),
        available: normalize(r['availability']).startsWith('dispo'),
        required: colourList(r['colours_required']),
        choice: colourList(r['colours_choice']).map((c) => c.colourId).toList(),
        material: r['material'].isEmpty ? 'PLA' : r['material'],
        gramsPerItem: parseDouble(r['grams_per_item']),
        size: r['size'],
        toy: parseBool(r['toy']),
        photos: [
          for (final f in files)
            Photo(
              url: '$photoBase${Uri.encodeComponent(folder)}/${Uri.encodeComponent(f)}',
              fromDesigner: isDesignerPhoto(f),
              preview: isPreviewPhoto(f),
            ),
        ],
        photoFit: normalize(r['photo_fit']) == 'contain' ? PhotoFit.contain : PhotoFit.cover,
        model3d: model3d.isEmpty
            ? null
            : '$photoBase${Uri.encodeComponent(folder)}/${Uri.encodeComponent(model3d.first)}',
        icon: r['icon'],
        originalTitle: r['original_title'],
        author: r['author'],
        site: r['site'],
        url: r['url'],
        licence: lic,
        licenceName: r['licence_name'].isNotEmpty ? r['licence_name'] : (defaults?.name ?? ''),
        licenceUrl: r['licence_url'].isNotEmpty ? r['licence_url'] : (defaults?.url ?? ''),
        licenceEnd: parseDate(r['licence_end']),
        changes: r['changes'],
        attribution: r['attribution'],
        makes: parseInt(r['makes']),
        toCheck: r['to_check'],
        checkedOn: r['checked_on'],
        line: r.line,
        issues: issues,
      );

      // ---- rules: a model shows only when all of these pass ----
      if (id.isEmpty) issues.add('Identifiant (id) manquant.');
      if (!seen.add(id)) issues.add('Identifiant « $id » en double : chaque modèle doit avoir le sien.');
      if (m.name.isEmpty) issues.add('Nom manquant.');
      if (m.price <= 0) issues.add('Prix manquant.');
      switch (lic) {
        case '':
          issues.add('Aucune licence indiquée.');
        case 'nc':
          issues.add('Licence non commerciale (NC) : la vente des impressions est interdite.');
        case 'personal':
          issues.add('Licence « usage personnel », tous droits réservés ou aucune licence : la vente est interdite sans licence commerciale à part.');
        case 'other':
          issues.add('Licence GPL, BSD, Apache, CERN ou autre : à vérifier avant de l’afficher.');
        case 'paid':
          if (m.licenceEnd.isEmpty) issues.add('Licence payante : indiquez sa date de fin (licence_end).');
      }
      if (m.licenceEnd.isNotEmpty && m.licenceEnd.compareTo(todayStr) < 0) {
        issues.add('Licence expirée depuis le ${frDate(m.licenceEnd)}.');
      }
      if (r['licence_end'].isNotEmpty && m.licenceEnd.isEmpty) {
        issues.add('Date de fin de licence « ${r['licence_end']} » illisible (format AAAA-MM-JJ).');
      }
      if (lic == 'cc-by-nd' && m.changes.isNotEmpty && !RegExp(r'^aucune?\.?$', caseSensitive: false).hasMatch(m.changes)) {
        issues.add('Licence CC BY-ND : aucune modification permise, il faut imprimer le fichier tel quel.');
      }
      if (m.makes <= 0) {
        issues.add('0 make : il faut au moins une impression réelle, avec photo, postée par quelqu’un d’autre que l’auteur.');
      }
      if (unknown.isNotEmpty) {
        issues.add('Couleur inconnue : ${unknown.join(', ')}. Ajoutez-la dans colours.csv ou corrigez son nom.');
      }
      final n = m.colourCount;
      if (n < 1 && unknown.isEmpty) issues.add('Aucune couleur choisie.');
      if (n > 8) issues.add('$n couleurs : le maximum est 8.');
      if (creditLicences.contains(lic)) {
        final miss = <String>[];
        if (m.originalTitle.isEmpty) miss.add('le titre original');
        if (m.author.isEmpty) miss.add('l’auteur');
        if (safeUrl(m.url) == null) miss.add('le lien du modèle (https://…)');
        if (m.licenceName.isEmpty) miss.add('le nom de la licence');
        if (safeUrl(m.licenceUrl) == null) miss.add('le lien de la licence (https://…)');
        if (miss.isNotEmpty) issues.add('Crédit incomplet : il manque ${miss.join(', ')}.');
      }
      if (m.toCheck.isNotEmpty) issues.add('À vérifier : ${m.toCheck}');

      if (m.category.isNotEmpty && !categories.any((c) => c.id == m.category)) {
        warnings.add('models.csv, ligne ${r.line} (${m.id}) : catégorie « ${m.category} » absente de categories.csv.');
      }
      if (m.visible && m.photos.isEmpty && photoIndex.isNotEmpty) {
        warnings.add('${m.id} : aucune photo dans photos/$folder/ (la carte affiche « Photo bientôt »).');
      }
      models.add(m);
    }

    return Catalogue(
      models: models,
      colours: colours,
      categories: categories,
      settings: settings,
      warnings: warnings,
    );
  }
}

const requiredColumns = [
  'id', 'visible', 'name', 'description', 'category', 'price', 'colours_required', 'colours_choice',
  'author', 'url', 'licence', 'makes',
];

class TpColour {
  const TpColour({required this.id, required this.name, required this.hex, this.hex2, required this.material});
  final String id;
  final String name;
  final Color hex;

  /// Second tint for multicolour (silk) filaments, drawn as a gradient.
  final Color? hex2;
  final String material;
}

class Category {
  const Category({required this.id, required this.label, required this.icon});
  final String id;
  final String label;
  final String icon;
}

class ColourUse {
  const ColourUse(this.colourId, this.use);
  final String colourId;

  /// What the colour is for in a multicolour print ("couronne"...).
  final String? use;
}

enum PhotoFit { cover, contain }

class Photo {
  const Photo({required this.url, required this.fromDesigner, this.preview = false});
  final String url;

  /// A photo from the model's designer (file name starts with "createur"):
  /// shown with « Photo : author ». Any other file is the shop's own photo.
  final bool fromDesigner;

  /// A 3D preview from the slicer file (file name starts with "apercu"):
  /// shown with « Aperçu 3D », after the photos.
  final bool preview;
}

class Settings {
  const Settings({
    required this.contactType,
    required this.contactValue,
    required this.tahitiNumber,
    required this.shopPlace,
    this.orderEndpoint = '',
  });
  final String contactType;
  final String contactValue;
  final String tahitiNumber;
  final String shopPlace;

  /// Address of the order e-mail service (server/order-mailer). Empty:
  /// orders are sent by message only.
  final String orderEndpoint;

  /// Confirmed orders are e-mailed to the shop, with a confirmation to the customer.
  bool get ordersByEmail => RegExp(r'^https?://\S+$').hasMatch(orderEndpoint);

  bool get contactSet => contactTypes.containsKey(contactType) && contactValue.trim().isNotEmpty;
}

const contactTypes = {
  'whatsapp': 'WhatsApp',
  'messenger': 'Messenger',
  'instagram': 'Instagram',
  'phone': 'SMS',
  'email': 'e-mail',
};

class Model {
  Model({
    required this.id,
    required this.visible,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.available,
    required this.required,
    required this.choice,
    required this.material,
    required this.gramsPerItem,
    required this.size,
    required this.toy,
    required this.photos,
    required this.photoFit,
    this.model3d,
    required this.icon,
    required this.originalTitle,
    required this.author,
    required this.site,
    required this.url,
    required this.licence,
    required this.licenceName,
    required this.licenceUrl,
    required this.licenceEnd,
    required this.changes,
    required this.attribution,
    required this.makes,
    required this.toCheck,
    required this.checkedOn,
    required this.line,
    required this.issues,
  });

  final String id;
  final bool visible;
  final String name;
  final String description;
  final String category;
  final int price;

  /// true: « Disponible ». false: « Sur commande » (the default).
  final bool available;

  /// Colours a multicolour print needs, all of them.
  final List<ColourUse> required;

  /// Colours the customer picks one from (single-colour prints).
  final List<String> choice;
  final String material;
  final double? gramsPerItem;
  final String size;
  final bool toy;
  final List<Photo> photos;
  final PhotoFit photoFit;

  /// The 3D model customers can turn in the model window (modele.glb in the
  /// photo folder, made by tool/modele_3d.py), or null.
  final String? model3d;
  final String icon;
  final String originalTitle;
  final String author;
  final String site;
  final String url;
  final String licence;
  final String licenceName;
  final String licenceUrl;
  final String licenceEnd;
  final String changes;
  final String attribution;
  final int makes;
  final String toCheck;
  final String checkedOn;
  final int line;

  /// Why the model can't be shown; empty when it passes every rule.
  final List<String> issues;

  bool get live => visible && issues.isEmpty;

  /// Colours needed for one item: every required colour, plus one if the
  /// customer chooses a colour. Alternatives for a single-colour print count as 1.
  int get colourCount => required.length + (choice.isNotEmpty ? 1 : 0);

  List<String> get colourIds => [...required.map((c) => c.colourId), ...choice];
}

// ---------------------------------------------------------------- licences

class LicenceInfo {
  const LicenceInfo(this.name, this.url);
  final String name;
  final String url;
}

const licenceDefaults = {
  'cc0': LicenceInfo('CC0 1.0', 'https://creativecommons.org/publicdomain/zero/1.0/'),
  'cc-by': LicenceInfo('CC BY 4.0', 'https://creativecommons.org/licenses/by/4.0/'),
  'cc-by-sa': LicenceInfo('CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0/'),
  'cc-by-nd': LicenceInfo('CC BY-ND 4.0', 'https://creativecommons.org/licenses/by-nd/4.0/'),
  'paid': LicenceInfo('Licence commerciale', ''),
};

const creditLicences = {'cc-by', 'cc-by-sa', 'cc-by-nd'};

/// Accepts a licence code (cc-by-sa) or a label as written on the model page
/// (CC BY-SA 4.0, Creative Commons - Attribution - Non-Commercial...).
String normalizeLicence(String raw) {
  final s = normalize(raw).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  if (s.isEmpty) return '';
  final w = ' $s ';
  if (w.contains(' nc ') || s.contains('noncommercial') || s.contains('non commercial')) return 'nc';
  if (w.contains(' cc0 ') || w.contains(' cc 0 ') || s.contains('public domain') || s.contains('domaine public')) return 'cc0';
  if (w.contains(' nd ') || s.contains('noderiv') || s.contains('no deriv')) return 'cc-by-nd';
  if (w.contains(' sa ') || s.contains('sharealike') || s.contains('share alike')) return 'cc-by-sa';
  if (w.contains(' by ') || s.contains('attribution')) return 'cc-by';
  if (s.startsWith('paid') || s.contains('payant') || s.contains('commercial') || s.contains('abonnement') || s.contains('membership')) return 'paid';
  if (s.contains('personal') || s.contains('personnel') || s.contains('all rights') || s.contains('standard digital') || s == 'none' || s == 'aucune') return 'personal';
  return 'other';
}

// ---------------------------------------------------------------- helpers

String normalize(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final ch in s.trim().toLowerCase().split('')) {
    final i = from.indexOf(ch);
    if (i < 0) {
      b.write(ch);
    } else if (i >= to.length) {
      b.write(ch == 'œ' ? 'oe' : 'ae');
    } else {
      b.write(to[i]);
    }
  }
  return b.toString();
}

bool parseBool(String s) => const {'yes', 'y', 'oui', 'o', 'true', 'vrai', '1', 'x'}.contains(normalize(s));

int parseInt(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

double? parseDouble(String s) => double.tryParse(s.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), ''));

Color? parseHex(String s) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
  return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

/// AAAA-MM-JJ, or JJ/MM/AAAA as typed in France. Returns '' when unreadable.
String parseDate(String s) {
  final t = s.trim();
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
  if (m != null) return '${m[1]}-${m[2]!.padLeft(2, '0')}-${m[3]!.padLeft(2, '0')}';
  m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(t);
  if (m != null) return '${m[3]}-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
  return '';
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String frDate(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  return m == null ? iso : '${m[3]}/${m[2]}/${m[1]}';
}

String? safeUrl(String u) {
  final s = u.trim();
  return RegExp(r'^https://[^\s"<>]+$', caseSensitive: false).hasMatch(s) ? s : null;
}

bool isDesignerPhoto(String file) => normalize(file).startsWith('createur');

bool isPreviewPhoto(String file) => normalize(file).startsWith('apercu');

/// A 3D model file of the photo folder (modele.glb), shown in the 3D viewer.
bool is3dModelFile(String file) => file.toLowerCase().endsWith('.glb');

/// The shop's own photos come first, then the designer's, then the 3D
/// previews. Inside each group: by name, numbers in order and the name
/// without a number first (createur, createur-2, createur-3…, 2 before 10).
int comparePhotoFiles(String a, String b) {
  int rank(String f) => isPreviewPhoto(f) ? 2 : isDesignerPhoto(f) ? 1 : 0;
  final ra = rank(a), rb = rank(b);
  if (ra != rb) return ra - rb;
  String stem(String f) {
    final dot = f.lastIndexOf('.');
    return (dot > 0 ? f.substring(0, dot) : f).toLowerCase();
  }

  final c = _naturalCompare(stem(a), stem(b));
  return c != 0 ? c : a.toLowerCase().compareTo(b.toLowerCase());
}

int _naturalCompare(String a, String b) {
  final re = RegExp(r'\d+|\D+');
  final pa = re.allMatches(a).map((m) => m[0]!).toList();
  final pb = re.allMatches(b).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final x = pa[i], y = pb[i];
    final nx = int.tryParse(x), ny = int.tryParse(y);
    final c = (nx != null && ny != null) ? nx.compareTo(ny) : x.compareTo(y);
    if (c != 0) return c;
  }
  return pa.length - pb.length;
}

/// « 1 000 frs », with no-break spaces so the price never splits.
String formatPrice(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('\u00A0');
    b.write(s[i]);
  }
  return '$b\u00A0frs';
}
