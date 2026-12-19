// Checks the catalogue files before each deployment (the GitHub workflow
// runs `flutter test`). A broken CSV stops the deployment instead of
// putting an empty site online.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teriiprint_site/data/catalogue.dart';
import 'package:teriiprint_site/data/csv.dart';

String read(String name) => decodeCsvBytes(File('web/catalogue/$name').readAsBytesSync());

Map<String, List<String>> photoIndex() {
  final f = File('web/catalogue/photos.json');
  if (!f.existsSync()) return {};
  return (jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)
      .map((k, v) => MapEntry(k, (v as List).cast<String>()));
}

void main() {
  group('CSV reader', () {
    test('quotes, doubled quotes and line breaks', () {
      final rows = parseCsv('a,b\r\n"x, y","say ""hi""\nthere"\n');
      expect(rows, [
        ['a', 'b'],
        ['x, y', 'say "hi"\nthere'],
      ]);
    });

    test('semicolons from French Excel', () {
      expect(parseCsv('﻿id;name\nrex;"T-rex; articulé"'), [
        ['id', 'name'],
        ['rex', 'T-rex; articulé'],
      ]);
    });
  });

  group('rules', () {
    const colours = 'id,name,hex\nvert,Vert,#2f9e57\n';
    const cats = 'id,label\nanimaux,Animaux\n';
    const head = 'id,visible,name,description,category,price,colours_required,colours_choice,'
        'original_title,author,site,url,licence,makes\n';
    Model one(String row) => Catalogue.parse(
          modelsCsv: head + row,
          coloursCsv: colours,
          categoriesCsv: cats,
          today: DateTime(2026, 12, 15),
        ).models.single;

    test('a complete CC BY-SA model is shown', () {
      final m = one('rex,yes,T-rex,Texte,animaux,1000,,Vert,Rex,DrLex,Printables,https://x.org/1,CC BY-SA 4.0,12');
      expect(m.issues, isEmpty);
      expect(m.live, isTrue);
      expect(m.licence, 'cc-by-sa');
      expect(m.licenceUrl, startsWith('https://creativecommons.org/'));
    });

    test('NC licence, 0 makes and 9 colours are refused', () {
      expect(one('a,yes,A,T,animaux,500,,vert,A,B,S,https://x.org/1,CC BY-NC 4.0,3').live, isFalse);
      expect(one('a,yes,A,T,animaux,500,,vert,A,B,S,https://x.org/1,cc-by,0').live, isFalse);
      final nine = List.filled(9, 'vert').join('; ');
      expect(one('a,yes,A,T,animaux,500,$nine,,A,B,S,https://x.org/1,cc-by,3').live, isFalse);
    });

    test('unknown colour and missing credit are reported', () {
      final m = one('a,yes,A,T,animaux,500,,rose,A,,S,,cc-by,3');
      expect(m.issues.join(' '), contains('Couleur inconnue'));
      expect(m.issues.join(' '), contains('Crédit incomplet'));
    });

    test('price format', () => expect(formatPrice(1500), '1\u00A0500\u00A0frs'));

    test('modele.glb is the 3D model, not a photo', () {
      final m = Catalogue.parse(
        modelsCsv: '${head}rex,yes,T-rex,Texte,animaux,1000,,Vert,Rex,DrLex,Printables,https://x.org/1,CC BY-SA 4.0,12',
        coloursCsv: colours,
        categoriesCsv: cats,
        today: DateTime(2026, 12, 15),
        photoIndex: {
          'rex': ['apercu.webp', 'createur.webp', 'modele.glb'],
        },
      ).models.single;
      expect(m.photos.map((p) => p.url.split('/').last), ['createur.webp', 'apercu.webp']);
      expect(m.model3d, 'catalogue/photos/rex/modele.glb');
    });

    test('photo order: own photos, designer photos, then 3D previews', () {
      final files = ['apercu.webp', 'createur-3.webp', 'createur.webp', '10.jpg', 'createur-2.webp', '2.jpg']
        ..sort(comparePhotoFiles);
      expect(files, ['2.jpg', '10.jpg', 'createur.webp', 'createur-2.webp', 'createur-3.webp', 'apercu.webp']);
      expect(isPreviewPhoto('apercu-2.webp'), isTrue);
      expect(isDesignerPhoto('apercu.webp'), isFalse);
    });
  });

  test('the real catalogue files can be read', () {
    final cat = Catalogue.parse(
      modelsCsv: read('models.csv'),
      coloursCsv: read('colours.csv'),
      categoriesCsv: read('categories.csv'),
      settingsCsv: read('settings.csv'),
      photoIndex: photoIndex(),
    );
    final missing = requiredColumns.where((c) => cat.warnings.any((w) => w.contains('« $c »')));
    expect(missing, isEmpty, reason: 'models.csv must keep these columns');
    final ids = cat.models.map((m) => m.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'each model needs its own id');
    expect(cat.live, isNotEmpty, reason: 'at least one model should be online');
    // Print what the #/verif page would show, for the workflow log.
    for (final w in cat.warnings) {
      // ignore: avoid_print
      print('Remarque : $w');
    }
    // ignore: avoid_print
    print('${cat.models.length} modèles, ${cat.live.length} en ligne.');
  });
}
