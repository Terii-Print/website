import 'dart:convert';

import 'package:http/http.dart' as http;

/// Which version of the site is online: written into build-info.json by
/// tool/index_photos.dart, which the GitHub workflow runs before each build.
class BuildInfo {
  const BuildInfo({this.version = '', this.commit = '', this.date = ''});

  /// From pubspec.yaml, without the build number (0.1.0).
  final String version;

  /// The first 7 characters of the git commit that was published.
  final String commit;

  /// Day of the build, Tahiti time, as 2026-12-16.
  final String date;

  factory BuildInfo.fromJson(Object? json) {
    final m = json is Map ? json : const {};
    String s(String key) => m[key] is String ? (m[key] as String).trim() : '';
    return BuildInfo(version: s('version'), commit: s('commit'), date: s('date'));
  }

  bool get isEmpty => version.isEmpty && commit.isEmpty && date.isEmpty;

  /// « Version 0.1.0 du 16/12/2026 (6da25bd) ». Keep in step with the
  /// footer script in web/index.html.
  String get label {
    final parts = <String>[version.isEmpty ? 'Version' : 'Version $version'];
    final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date);
    if (d != null) parts.add('du ${d[3]}/${d[2]}/${d[1]}');
    if (commit.isNotEmpty) parts.add('($commit)');
    return parts.join(' ');
  }
}

/// Reads build-info.json next to index.html; null if there is none (a build
/// made without running tool/index_photos.dart first).
Future<BuildInfo?> loadBuildInfo() async {
  try {
    final v = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final r = await http.get(Uri.parse('build-info.json?v=$v'));
    if (r.statusCode != 200) return null;
    final info = BuildInfo.fromJson(jsonDecode(utf8.decode(r.bodyBytes)));
    return info.isEmpty ? null : info;
  } catch (_) {
    return null;
  }
}
