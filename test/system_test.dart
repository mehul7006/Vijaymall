import 'package:flutter_test/flutter_test.dart';
import 'package:vijay_super_mall/data/app_version.dart';

void main() {
  test('versions are compared number by number', () {
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('1.1.0', '1.1'), 0);
    expect(compareVersions('1.1.0', '2.0.0'), lessThan(0));
  });
}
