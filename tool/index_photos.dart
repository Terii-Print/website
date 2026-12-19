// Lists the photos of every model folder into web/catalogue/photos.json.
//
// A web page can't list a folder on the server, so the site reads this
// index to know which photos each model has. The GitHub workflow runs it
// before every build. Run it yourself after adding photos if you test the
// site on your computer:
//
//   dart run tool/index_photos.dart
//
// It also writes web/build-info.json, which the footer shows as
// « Version 0.1.0 du 16/12/2026 (6da25bd) »: the version in pubspec.yaml,
// the day of the build (Tahiti time) and the git commit being published.
import 'dart:convert';
import 'dart:io';

// .glb: the 3D model of the model window (tool/modele_3d.py).
const photoExtensions = {'.webp', '.jpg', '.jpeg', '.png', '.gif', '.glb'};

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
  writeBuildInfo();
}

void writeBuildInfo() {
  var version = '';
  final pubspec = File('pubspec.yaml');
  if (pubspec.existsSync()) {
    final m = RegExp(r'^version:\s*([^\s+#]+)', multiLine: true).firstMatch(pubspec.readAsStringSync());
    version = m?.group(1) ?? '';
  }
  // GitHub sets GITHUB_SHA in the workflow; on a computer, ask git.
  var commit = Platform.environment['GITHUB_SHA'] ?? '';
  if (commit.isEmpty) {
    try {
      final r = Process.runSync('git', ['rev-parse', 'HEAD']);
      if (r.exitCode == 0) commit = (r.stdout as String).trim();
    } catch (_) {}
  }
  if (commit.length > 7) commit = commit.substring(0, 7);
  // Tahiti is UTC-10 all year.
  final tahiti = DateTime.now().toUtc().subtract(const Duration(hours: 10));
  final date = tahiti.toIso8601String().substring(0, 10);
  final out = File('web/build-info.json');
  out.writeAsStringSync('${jsonEncode({'version': version, 'commit': commit, 'date': date})}\n');
  stdout.writeln('Version $version, $date, $commit written to ${out.path}');
}
