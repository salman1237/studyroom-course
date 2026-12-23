/// Western digits in [text] as the [languageCode] writes them: Bangla digits for `bn`, unchanged otherwise. For
/// numbers that are already exact decimal text (a percent, a negative mark), so no double is ever involved.
String localDigits(String text, String languageCode) {
  if (languageCode != 'bn') return text;
  const bangla = '০১২৩৪৫৬৭৮৯';
  return text.replaceAllMapped(RegExp('[0-9]'), (m) => bangla[m[0]!.codeUnitAt(0) - 0x30]);
}
