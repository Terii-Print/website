import 'package:flutter_test/flutter_test.dart';
import 'package:teriiprint_site/data/build_info.dart';

void main() {
  test('footer label', () {
    expect(const BuildInfo(version: '0.1.0', commit: '6da25bd', date: '2026-12-16').label,
        'Version 0.1.0 du 16/12/2026 (6da25bd)');
    expect(const BuildInfo(version: '1.0.0', date: '2027-01-05').label, 'Version 1.0.0 du 05/01/2027');
    expect(const BuildInfo(commit: 'abc1234').label, 'Version (abc1234)');
    expect(const BuildInfo(version: '0.1.0', date: 'hier').label, 'Version 0.1.0');
  });

  test('reads build-info.json safely', () {
    final b = BuildInfo.fromJson({'version': ' 0.1.0 ', 'commit': 6, 'date': '2026-12-16'});
    expect([b.version, b.commit, b.date], ['0.1.0', '', '2026-12-16']);
    expect(BuildInfo.fromJson('nonsense').isEmpty, isTrue);
  });
}
