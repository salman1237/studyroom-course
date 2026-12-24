// F063: storage sizes as the Downloads screen shows them (decimal units, as Android counts them).
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/downloads/domain/storage_size.dart';

void main() {
  test('kilobytes are whole and rounded up: anything stored shows at least 1 KB', () {
    expect(storageSize(0), (amount: '0', unit: StorageUnit.kb));
    expect(storageSize(1), (amount: '1', unit: StorageUnit.kb));
    expect(storageSize(1000), (amount: '1', unit: StorageUnit.kb));
    expect(storageSize(1001), (amount: '2', unit: StorageUnit.kb));
    expect(storageSize(98524), (amount: '99', unit: StorageUnit.kb));
    expect(storageSize(999000), (amount: '999', unit: StorageUnit.kb));
  });

  test('from just over 999 KB: megabytes with one decimal, rounded half up (never "1000 KB")', () {
    expect(storageSize(999001), (amount: '1.0', unit: StorageUnit.mb));
    expect(storageSize(1000000), (amount: '1.0', unit: StorageUnit.mb));
    expect(storageSize(1049999), (amount: '1.0', unit: StorageUnit.mb));
    expect(storageSize(1050000), (amount: '1.1', unit: StorageUnit.mb));
    expect(storageSize(12345678), (amount: '12.3', unit: StorageUnit.mb));
    expect(storageSize(1999999999), (amount: '2000.0', unit: StorageUnit.mb));
  });

  test('a negative size is a bug, not a size', () {
    expect(() => storageSize(-1), throwsArgumentError);
  });
}
