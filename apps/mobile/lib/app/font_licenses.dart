import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bundled fonts' SIL Open Font Licences (D-045), shown on the licence page beside the packages' licences.
const fontLicenseAssets = {
  'Baloo Da 2': 'assets/fonts/OFL-BalooDa2.txt',
  'Hind Siliguri': 'assets/fonts/OFL-HindSiliguri.txt',
};

Stream<LicenseEntry> fontLicenses() async* {
  for (final MapEntry(key: family, value: asset) in fontLicenseAssets.entries) {
    yield LicenseEntryWithLineBreaks([family], await rootBundle.loadString(asset));
  }
}

void registerFontLicenses() => LicenseRegistry.addLicense(fontLicenses);
