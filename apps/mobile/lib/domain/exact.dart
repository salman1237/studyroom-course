/// An exact rational number for marks, percents and readiness (Exam_Engine_Spec §2, §6). No floating point anywhere:
/// a student's mark must come out the same on the phone as on course-service (Python `Decimal`/`Fraction`).
final class Exact implements Comparable<Exact> {
  Exact._(this.numerator, this.denominator);

  factory Exact.fraction(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) throw ArgumentError('denominator is zero');
    if (denominator.isNegative) {
      numerator = -numerator;
      denominator = -denominator;
    }
    final gcd = numerator.gcd(denominator);
    return gcd == BigInt.one || gcd == BigInt.zero
        ? Exact._(numerator, denominator)
        : Exact._(numerator ~/ gcd, denominator ~/ gcd);
  }

  factory Exact.integer(int value) => Exact._(BigInt.from(value), BigInt.one);

  static final Exact zero = Exact.integer(0);
  static final Exact one = Exact.integer(1);
  static final Exact hundred = Exact.integer(100);

  static final _decimal = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$');

  /// A plain decimal string ("0.25", "-1", "61.75"). Anything else (a number, an exponent, "NaN") is null.
  static Exact? tryParse(Object? text) {
    if (text is! String) return null;
    final match = _decimal.firstMatch(text);
    if (match == null) return null;
    final fraction = match.group(3) ?? '';
    final units = BigInt.parse('${match.group(2)}$fraction');
    final value = Exact.fraction(units, BigInt.from(10).pow(fraction.length));
    return match.group(1) == '-' ? -value : value;
  }

  final BigInt numerator;
  final BigInt denominator; // > 0, coprime with numerator

  bool get isNegative => numerator.isNegative;

  Exact operator +(Exact other) =>
      Exact.fraction(numerator * other.denominator + other.numerator * denominator, denominator * other.denominator);

  Exact operator -(Exact other) => this + (-other);

  Exact operator -() => Exact._(-numerator, denominator);

  Exact operator *(Exact other) => Exact.fraction(numerator * other.numerator, denominator * other.denominator);

  Exact operator /(Exact other) => Exact.fraction(numerator * other.denominator, denominator * other.numerator);

  bool operator <(Exact other) => compareTo(other) < 0;

  bool operator >(Exact other) => compareTo(other) > 0;

  @override
  int compareTo(Exact other) => (numerator * other.denominator).compareTo(other.numerator * denominator);

  @override
  bool operator ==(Object other) => other is Exact && other.numerator == numerator && other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  static BigInt _scale(int places) => BigInt.from(10).pow(places);

  /// True when this has at most [places] decimal places (`Decimal.quantize` leaves it unchanged in Python).
  bool fits(int places) => (numerator * _scale(places)) % denominator == BigInt.zero;

  /// floor(x): BigInt `%` is never negative, so this is right for negative values too.
  BigInt floor() => (numerator - numerator % denominator) ~/ denominator;

  /// Half-up to [places] for a non-negative value: floor(x·10^places + 1/2) / 10^places (Python `half_up`).
  Exact halfUp(int places) {
    if (isNegative) throw ArgumentError('halfUp is for non-negative values');
    final scale = _scale(places);
    final shifted = this * Exact.fraction(scale, BigInt.one) + Exact.fraction(BigInt.one, BigInt.two);
    return Exact.fraction(shifted.floor(), scale);
  }

  /// Exactly [places] decimals ("2.80", "0.0"); never "-0.00". The value must fit [places] (round first).
  String format(int places) {
    if (!fits(places)) throw ArgumentError('$this has more than $places decimal places');
    final units = numerator * _scale(places) ~/ denominator;
    final digits = units.abs().toString().padLeft(places + 1, '0');
    final whole = digits.substring(0, digits.length - places);
    final text = places == 0 ? whole : '$whole.${digits.substring(digits.length - places)}';
    return units.isNegative ? '-$text' : text;
  }

  @override
  String toString() => denominator == BigInt.one ? '$numerator' : '$numerator/$denominator';
}
