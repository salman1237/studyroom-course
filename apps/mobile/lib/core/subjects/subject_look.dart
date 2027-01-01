import 'package:material_ui/material_ui.dart';

import '../bubbles/bubble_glyphs.dart';

/// A subject's own colour and picture (Redesign 3.0, F109). Colour never says anything alone: the subject's name always
/// stands beside it (Rule E5).
@immutable
class SubjectLook {
  const SubjectLook._(this.picture, this._light, this._dark);

  /// Drawn in bubbles.
  final List<String> picture;
  final SubjectColors _light;
  final SubjectColors _dark;

  /// The colours by day, for a picture on a light cover in either theme.
  SubjectColors get day => _light;

  SubjectColors colors(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  static const physics = SubjectLook._(
    BubblePictures.physics,
    SubjectColors(Color(0xFF2B6BFF), Color(0xFFDCE7FF), Color(0xFF1D55D8)),
    SubjectColors(Color(0xFF7AA2FF), Color(0xFF1C2750), Color(0xFF8FB1FF)),
  );
  static const chemistry = SubjectLook._(
    BubblePictures.chemistry,
    SubjectColors(Color(0xFFFF6B1A), Color(0xFFFFE3D1), Color(0xFFB0420A)),
    SubjectColors(Color(0xFFFF9459), Color(0xFF432414), Color(0xFFFFA06C)),
  );
  static const maths = SubjectLook._(
    BubblePictures.maths,
    SubjectColors(Color(0xFF8A3FFC), Color(0xFFEADEFF), Color(0xFF6F2BDC)),
    SubjectColors(Color(0xFFB98CFF), Color(0xFF31204F), Color(0xFFC7A5FF)),
  );
  static const biology = SubjectLook._(
    BubblePictures.biology,
    SubjectColors(Color(0xFF0EA35A), Color(0xFFD2F3E1), Color(0xFF07703F)),
    SubjectColors(Color(0xFF45CF8B), Color(0xFF123626), Color(0xFF5FDC9D)),
  );
  static const bangla = SubjectLook._(
    BubblePictures.bangla,
    SubjectColors(Color(0xFFEE2F7B), Color(0xFFFFDCE9), Color(0xFFB81458)),
    SubjectColors(Color(0xFFFF7CAE), Color(0xFF45182D), Color(0xFFFF94BD)),
  );
  static const english = SubjectLook._(
    BubblePictures.english,
    SubjectColors(Color(0xFF0095C8), Color(0xFFD0F0FB), Color(0xFF006A92)),
    SubjectColors(Color(0xFF4CC6EE), Color(0xFF0F3342), Color(0xFF6FD3F3)),
  );
  static const knowledge = SubjectLook._(
    BubblePictures.knowledge,
    SubjectColors(Color(0xFFD98E00), Color(0xFFFFEDC2), Color(0xFF835500)),
    SubjectColors(Color(0xFFF3B843), Color(0xFF3B2D0F), Color(0xFFF3B843)),
  );
  static const ict = SubjectLook._(
    BubblePictures.ict,
    SubjectColors(Color(0xFF5561D6), Color(0xFFE0E3FB), Color(0xFF3D49B8)),
    SubjectColors(Color(0xFF98A1FF), Color(0xFF25294F), Color(0xFFAAB2FF)),
  );

  /// The commerce subjects share one look.
  static const commerce = SubjectLook._(
    BubblePictures.bars,
    SubjectColors(Color(0xFF0EA35A), Color(0xFFD2F3E1), Color(0xFF07703F)),
    SubjectColors(Color(0xFF45CF8B), Color(0xFF123626), Color(0xFF5FDC9D)),
  );
  static const reasoning = SubjectLook._(
    BubblePictures.bolt,
    SubjectColors(Color(0xFF5561D6), Color(0xFFE0E3FB), Color(0xFF3D49B8)),
    SubjectColors(Color(0xFF98A1FF), Color(0xFF25294F), Color(0xFFAAB2FF)),
  );

  /// By the subject ids of `content/catalog/subjects.json`; one it doesn't name is general knowledge's.
  static SubjectLook of(String subject) => switch (subject) {
    'physics' => physics,
    'chemistry' => chemistry,
    'math' => maths,
    'biology' => biology,
    'bangla' => bangla,
    'english' || 'english_general' || 'english_elective' => english,
    'ict' => ict,
    'analytical_ability' => reasoning,
    'accounting' ||
    'business' ||
    'business_org_management' ||
    'business_principles' ||
    'management' ||
    'finance' ||
    'finance_banking' ||
    'finance_banking_insurance' ||
    'marketing' ||
    'production_management_marketing' ||
    'economics' => commerce,
    _ => knowledge,
  };
}

/// [fill] for bubbles, [soft] for the ground, [text] for words on [soft] or on the paper.
@immutable
class SubjectColors {
  const SubjectColors(this.fill, this.soft, this.text);

  final Color fill;
  final Color soft;
  final Color text;
}
