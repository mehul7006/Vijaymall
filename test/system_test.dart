import 'package:flutter_test/flutter_test.dart';
import 'package:vijay_super_mall/data/app_version.dart';
import 'package:vijay_super_mall/screens/admin/admin_printers_screen.dart';

void main() {
  test('versions are compared number by number', () {
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('1.1.0', '1.1'), 0);
    expect(compareVersions('1.1.0', '2.0.0'), lessThan(0));
  });

  test('the test receipt fills the paper exactly', () {
    for (final w in [32, 48]) {
      final lines = sampleReceipt(w).split('\n');
      expect(lines.every((l) => l.length <= w), isTrue);
      expect(lines.where((l) => l.startsWith('12345')).single.length, w);
    }
  });
}
