import 'dart:convert';

import 'package:http/http.dart' as http;

import 'catalogue.dart';
import 'csv.dart';

/// Folder, next to index.html, that holds the CSV files and the photos.
/// Relative URLs resolve against the page's `<base href>`, so the site works
/// at the root of a domain and under /repository-name/ on GitHub Pages.
const catalogueDir = 'catalogue/';

Future<Catalogue> loadCatalogue() async {
  // The CSV files are small: ask for a fresh copy (GitHub Pages caches files
  // for 10 minutes), so a change shows as soon as it is deployed.
  final v = DateTime.now().millisecondsSinceEpoch ~/ 60000;
  Future<String> get(String file, {bool optional = false}) async {
    final r = await http.get(Uri.parse('$catalogueDir$file?v=$v'));
    if (r.statusCode != 200) {
      if (optional) return '';
      throw Exception('$file : erreur ${r.statusCode}');
    }
    return decodeCsvBytes(r.bodyBytes);
  }

  final files = await Future.wait([
    get('models.csv'),
    get('colours.csv'),
    get('categories.csv'),
    get('settings.csv', optional: true),
    get('photos.json', optional: true),
  ]);

  final index = <String, List<String>>{};
  if (files[4].isNotEmpty) {
    final j = jsonDecode(files[4]) as Map<String, dynamic>;
    j.forEach((k, v) => index[k] = (v as List).cast<String>());
  }

  return Catalogue.parse(
    modelsCsv: files[0],
    coloursCsv: files[1],
    categoriesCsv: files[2],
    settingsCsv: files[3],
    photoIndex: index,
    photoBase: '${catalogueDir}photos/',
  );
}
