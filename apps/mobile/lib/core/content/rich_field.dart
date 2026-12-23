/// A rich text field of a question bundle (stem, option or explanation; docs/Content_Pipeline.md §3): the cleaned HTML
/// subset with `<tex>` maths, and whether every formula in it converted to LaTeX.
class RichField {
  const RichField({required this.html, required this.latexOk});

  /// Reads `{"html": "...", "latex_ok": bool}`. Throws a [FormatException] for any other shape; nothing is guessed.
  factory RichField.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('rich field: not an object');
    final html = json['html'];
    final latexOk = json['latex_ok'];
    if (html is! String) throw const FormatException('rich field: html');
    if (latexOk is! bool) throw const FormatException('rich field: latex_ok');
    return RichField(html: html, latexOk: latexOk);
  }

  final String html;

  /// `false` when at least one formula is kept as `<mathml>` (shown through the fallback, Mobile_Guidelines §6).
  final bool latexOk;
}
