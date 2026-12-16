// Lists the photos of every model folder into web/catalogue/photos.json.
//
// A web page can't list a folder on the server, so the site reads this
// index to know which photos each model has. The GitHub workflow runs it
// before every build. Run it yourself after adding photos if you test the
// site on your computer:
//
//   dart run tool/index_photos.dart
import 'dart:convert';
import 'dart:io';

const photoExtensions = {'.webp', '.jpg', '.jpeg', '.png', '.gif'};

void main() {
  final root = Directory('web/catalogue/photos');
  if (!root.existsSync()) {
    stderr.writeln('Folder ${root.path} not found: run this from the project folder.');
    exit(1);
  }
  final index = <String, List<String>>{};
  final folders = root.listSync().whereType<Directory>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final dir in folders) {
    final files = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => !n.startsWith('.') && photoExtensions.any((e) => n.toLowerCase().endsWith(e)))
        .toList()
      ..sort();
    if (files.isNotEmpty) index[dir.uri.pathSegments.where((s) => s.isNotEmpty).last] = files;
  }
  final out = File('web/catalogue/photos.json');
  out.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(index)}\n');
  stdout.writeln('${index.length} photo folders listed in ${out.path}');
}
