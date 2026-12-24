/// Storage sizes as the Downloads screen shows them (FR-3.5, F063). Decimal units, as Android's own storage settings
/// count them (1 KB = 1000 bytes). Pure: no Flutter, no doubles.
library;

enum StorageUnit { kb, mb }

/// [bytes] as an amount and its unit: whole kilobytes, rounded up (anything stored shows at least 1 KB), up to 999 KB;
/// above that, megabytes with one decimal, rounded half up. The amount is Western digits; the screen localises them.
({String amount, StorageUnit unit}) storageSize(int bytes) {
  if (bytes < 0) throw ArgumentError.value(bytes, 'bytes', 'must not be negative');
  final kb = (bytes + 999) ~/ 1000;
  if (kb < 1000) return (amount: '$kb', unit: StorageUnit.kb); // 999 001 bytes and up read as 1.0 MB, never 1000 KB
  final tenths = (bytes + 50000) ~/ 100000; // half up, in tenths of a megabyte
  return (amount: '${tenths ~/ 10}.${tenths % 10}', unit: StorageUnit.mb);
}
