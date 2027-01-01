import 'dart:io';

import 'package:flutter/services.dart';

/// The app's own fonts in place of the test font, which draws every glyph 1 em wide: for a test of what fits on a
/// phone. They stay loaded for the rest of the test file.
Future<void> loadRealFonts() async {
  for (final (family, files) in const [
    ('BalooDa2', ['BalooDa2-Variable']),
    ('HindSiliguri', ['HindSiliguri-Regular', 'HindSiliguri-Medium', 'HindSiliguri-SemiBold', 'HindSiliguri-Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(File('assets/fonts/$file.ttf').readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
