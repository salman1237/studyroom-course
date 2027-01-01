import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/icons.dart';
import '../../app/theme/tokens.dart';
import '../content/rich_field.dart';
import '../content/svg_markers.dart';
import '../l10n/l10n.dart';

/// Renders a stem, option or explanation (docs/Mobile_Guidelines.md §6, Rule E8): the bundle's HTML subset
/// (Content_Pipeline §3) as text, `<tex>` through flutter_math_fork (inline formulas break at relations and operators
/// like text; a part wider than the line scrolls sideways, never clips; display formulas scroll), inline `<svg>` and
/// data-URI images as diagrams (light backing, at most 240 dp high, tap to zoom), tables scrolling sideways.
///
/// A formula the importer could not convert (`<mathml>`, `latex_ok: false`) is never dropped: it is shown as readable
/// text with real sub/superscripts, followed by the "Formula shown in simplified form" note, and [onMathFallback] is
/// called once for the field (the screen records the non-PII `math_fallback{question_id}` event). No web view.
class RichQuestion extends StatefulWidget {
  const RichQuestion(this.field, {this.style, this.onMathFallback, super.key});

  final RichField field;

  /// Merged over the ambient body style (e.g. a bold option, a smaller explanation).
  final TextStyle? style;
  final VoidCallback? onMathFallback;

  @override
  State<RichQuestion> createState() => _RichQuestionState();
}

class _RichQuestionState extends State<RichQuestion> {
  late dom.DocumentFragment _fragment;
  String? _reportedFor;

  @override
  void initState() {
    super.initState();
    _fragment = html.parseFragment(widget.field.html);
  }

  @override
  void didUpdateWidget(RichQuestion old) {
    super.didUpdateWidget(old);
    if (old.field.html != widget.field.html) _fragment = html.parseFragment(widget.field.html);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = DefaultTextStyle.of(context).style.merge(theme.textTheme.bodyLarge).merge(widget.style);
    final builder = _Builder(context, base.copyWith(color: base.color ?? theme.colorScheme.onSurface));
    final blocks = builder.build(_fragment.nodes);
    final fallback = builder.fallback || !widget.field.latexOk;
    if (fallback && _reportedFor != widget.field.html) {
      _reportedFor = widget.field.html;
      final report = widget.onMathFallback;
      if (report != null) WidgetsBinding.instance.addPostFrameCallback((_) => report());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, block) in blocks.indexed) ...[if (i > 0) const SizedBox(height: AppSpacing.sm), block],
        if (fallback) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Icon(AppIcons.info, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  context.l10n.mathFallbackNote,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

const _blockTags = {'p', 'table', 'ul', 'ol', 'svg', 'img'};

/// Walks the parsed fragment: runs of inline content become one paragraph; block elements become their own widgets.
class _Builder {
  _Builder(this.context, this.base);

  final BuildContext context;
  final TextStyle base;
  final _out = <Widget>[];
  var _inline = <InlineSpan>[];
  var _inScript = 0;
  bool fallback = false;

  double get _textScale => MediaQuery.textScalerOf(context).scale(base.fontSize ?? 16) / (base.fontSize ?? 16);

  List<Widget> build(List<dom.Node> nodes) {
    for (final node in nodes) {
      _node(node, base);
    }
    _flush();
    return _out;
  }

  void _flush() {
    final spans = _inline;
    _inline = [];
    // Whitespace-only runs between blocks are layout, not content.
    if (spans.every((s) => s is TextSpan && (s.text ?? '').trim().isEmpty && (s.children ?? const []).isEmpty)) return;
    _out.add(Text.rich(TextSpan(children: spans), style: base));
  }

  void _node(dom.Node node, TextStyle style) {
    if (node is dom.Text) {
      _inline.add(TextSpan(text: node.data, style: style));
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName;
    if (tag == 'tex' && node.attributes.containsKey('display') && _inScript == 0) {
      _flush();
      _out.add(_displayFormula(node.text, style));
      return;
    }
    if (_inScript > 0 && _blockTags.contains(tag) ||
        _inScript > 0 && tag == 'tex' && node.attributes.containsKey('display')) {
      // Inside a sub/superscript everything stays inline, in order: blocks give their content, figures sit inline.
      switch (tag) {
        case 'svg' || 'img':
          final block = _block(node, style);
          if (block != null) _inline.add(WidgetSpan(child: block));
        case 'tex':
          _inline.addAll(_inlineFormula(node.text, style));
        default:
          _children(node, style);
      }
      return;
    }
    if (_blockTags.contains(tag)) {
      _flush();
      final block = _block(node, style);
      if (block != null) _out.add(block);
      return;
    }
    switch (tag) {
      case 'br':
        _inline.add(TextSpan(text: '\n', style: style));
      case 'b' || 'strong' || 'th':
        _children(node, style.copyWith(fontWeight: FontWeight.bold));
      case 'i' || 'em':
        _children(node, style.copyWith(fontStyle: FontStyle.italic));
      case 'u':
        _children(node, style.copyWith(decoration: TextDecoration.underline));
      case 'sub' || 'sup':
        _inline.add(_script(_sub(node.nodes, style), style, superscript: tag == 'sup'));
      case 'tex':
        _inline.addAll(_inlineFormula(node.text, style));
      case 'mathml':
        fallback = true;
        _inline.addAll(_MathmlText(style).spans(node.nodes));
      default: // span, and anything else the cleaner let through: its content, as text
        _children(node, style);
    }
  }

  void _children(dom.Element element, TextStyle style) {
    for (final child in element.nodes) {
      _node(child, style);
    }
  }

  /// The inline content of [nodes] alone (inside a sub/superscript or a table cell).
  List<InlineSpan> _sub(List<dom.Node> nodes, TextStyle style) {
    final saved = _inline;
    _inline = [];
    _inScript++;
    for (final n in nodes) {
      _node(n, style);
    }
    _inScript--;
    final spans = _inline;
    _inline = saved;
    return spans;
  }

  Widget? _block(dom.Element element, TextStyle style) {
    switch (element.localName) {
      case 'p':
        final nested = _Builder(context, style);
        final blocks = nested.build(element.nodes);
        fallback |= nested.fallback;
        if (blocks.isEmpty) return null;
        return blocks.length == 1
            ? blocks.single
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: blocks);
      case 'ul' || 'ol':
        final items = element.children.where((e) => e.localName == 'li').toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, li) in items.indexed)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28 * _textScale,
                    child: Text(element.localName == 'ol' ? '${i + 1}.' : '•', style: style),
                  ),
                  Expanded(child: _cell(li.nodes, style)),
                ],
              ),
          ],
        );
      case 'table':
        return _table(element, style);
      case 'svg':
        // A copy: the parsed fragment is kept for rebuilds.
        final svg = element.clone(true);
        final complete = expandSvgMarkers(svg);
        return _Diagram.svg(svg.outerHtml, complete: complete);
      case 'img':
        // Only data URIs (the importer allows whitespace in the base64). Anything else is said, never dropped.
        final src = element.attributes['src'] ?? '';
        final comma = src.indexOf(',');
        if (comma < 0 || !src.startsWith('data:image/') || !src.substring(0, comma).endsWith(';base64')) {
          return const _FigureNotShown();
        }
        try {
          final bytes = base64Decode(src.substring(comma + 1).replaceAll(RegExp(r'\s'), ''));
          return _Diagram.image(bytes, element.attributes['alt']);
        } on FormatException {
          return const _FigureNotShown();
        }
    }
    return null;
  }

  Widget _cell(List<dom.Node> nodes, TextStyle style) {
    final nested = _Builder(context, style);
    final blocks = nested.build(nodes);
    fallback |= nested.fallback;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: blocks);
  }

  /// Rows scroll sideways together. Flutter's Table has no spans, so a table with colspan/rowspan (none in the demo
  /// sets) is laid out row by row, 120 dp per column spanned (a rowspan cell stays in its first row).
  Widget _table(dom.Element table, TextStyle style) {
    final border = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
    final rows = table.querySelectorAll('tr');
    List<dom.Element> cells(dom.Element tr) =>
        tr.children.where((c) => c.localName == 'td' || c.localName == 'th').toList();
    Widget cellOf(dom.Element c) => Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: _cell(c.nodes, c.localName == 'th' ? style.copyWith(fontWeight: FontWeight.bold) : style),
    );
    final spans = rows
        .expand(cells)
        .any((c) => (c.attributes['colspan'] ?? '1') != '1' || (c.attributes['rowspan'] ?? '1') != '1');
    final widths = rows.map((r) => cells(r).length).toSet();
    if (!spans && widths.length == 1 && widths.single > 0) {
      // Fixed column widths: intrinsic widths would measure the cells, and inline formulas can't be measured ahead
      // of layout. Columns share the line, at least 120 dp each (scaled with the text); wider tables scroll.
      final columns = widths.single;
      return LayoutBuilder(
        builder: (context, constraints) {
          final column = math.max(constraints.maxWidth / columns, 120 * _textScale);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: column * columns,
              child: Table(
                border: TableBorder.all(color: border.color),
                defaultColumnWidth: FixedColumnWidth(column),
                children: [for (final r in rows) TableRow(children: cells(r).map(cellOf).toList())],
              ),
            ),
          );
        },
      );
    }
    final grid = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final r in rows)
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in cells(r))
                SizedBox(
                  width: 120 * _textScale * (int.tryParse(c.attributes['colspan'] ?? '') ?? 1).clamp(1, 20),
                  child: DecoratedBox(
                    decoration: BoxDecoration(border: Border.fromBorderSide(border)),
                    child: cellOf(c),
                  ),
                ),
            ],
          ),
      ],
    );
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: grid);
  }

  InlineSpan _script(List<InlineSpan> spans, TextStyle style, {required bool superscript}) {
    final size = (style.fontSize ?? 16) * 0.75;
    final small = style.copyWith(fontSize: size);
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      // Unscaled inside: Flutter scales a WidgetSpan's child by the text scale itself.
      child: Transform.translate(
        offset: Offset(0, (superscript ? -0.45 : 0.25) * size),
        child: Text.rich(
          TextSpan(children: _restyle(spans, small)),
          style: small,
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }

  /// Child spans keep their own weight/slant/decoration but take the smaller size.
  List<InlineSpan> _restyle(List<InlineSpan> spans, TextStyle small) => [
    for (final s in spans)
      if (s is TextSpan)
        TextSpan(
          text: s.text,
          style: (s.style ?? small).copyWith(fontSize: small.fontSize),
        )
      else
        s,
  ];

  List<InlineSpan> _inlineFormula(String tex, TextStyle style) {
    // Scale 1: the WidgetSpan scales its child by the text scale (a display formula, outside text, scales itself).
    final whole = Math.tex(tex, mathStyle: MathStyle.text, textStyle: style, textScaleFactor: 1);
    if (whole.parseError != null) return [_unrendered(tex, style)];
    return [
      for (final part in whole.texBreak().parts)
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: _ScrollIfWide(part, minScale: 1 / _textScale),
        ),
    ];
  }

  Widget _displayFormula(String tex, TextStyle style) {
    final formula = Math.tex(tex, mathStyle: MathStyle.display, textStyle: style, textScaleFactor: _textScale);
    if (formula.parseError != null) return Text.rich(_unrendered(tex, style));
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: formula);
  }

  /// A `<tex>` the renderer refuses (the importer checks every formula, so this should not happen): its source, never
  /// nothing, and the fallback note.
  InlineSpan _unrendered(String tex, TextStyle style) {
    fallback = true;
    return TextSpan(text: tex, style: style);
  }
}

/// Presentation MathML as readable text: tokens as written, msub/msup with real sub/superscripts, fractions as
/// `(a)/(b)`, roots as `√(…)`, an over/under script (the Δ over a reaction arrow) as a superscript/subscript.
class _MathmlText {
  _MathmlText(this.style);

  final TextStyle style;

  List<InlineSpan> spans(List<dom.Node> nodes) => [for (final n in nodes) ..._node(n, style)];

  List<InlineSpan> _node(dom.Node node, TextStyle style) {
    if (node is! dom.Element) return const [];
    final kids = node.children;
    List<InlineSpan> at(int i, [TextStyle? s]) => i < kids.length ? _node(kids[i], s ?? style) : const [];
    List<InlineSpan> all() => [for (final k in kids) ..._node(k, style)];
    switch (node.localName) {
      case 'mi':
        final text = node.text;
        // MathML's default: a single Latin or Greek letter is italic; anything else (a Bangla digit) stays upright.
        final italic = RegExp(r'^[A-Za-z\u0370-\u03FF]$').hasMatch(text) && node.attributes['mathvariant'] != 'normal';
        return [
          TextSpan(
            text: text,
            style: italic ? style.copyWith(fontStyle: FontStyle.italic) : style,
          ),
        ];
      case 'mn' || 'mo' || 'mtext' || 'ms':
        return [TextSpan(text: node.text, style: style)];
      case 'mspace':
        return [TextSpan(text: ' ', style: style)];
      case 'msub':
        return [...at(0), _script(at(1, _small), superscript: false)];
      case 'msup':
        return [...at(0), _script(at(1, _small), superscript: true)];
      case 'msubsup':
        return [...at(0), _script(at(1, _small), superscript: false), _script(at(2, _small), superscript: true)];
      case 'mover':
        return [_stacked(at(0), over: at(1, _small))];
      case 'munder':
        return [_stacked(at(0), under: at(1, _small))];
      case 'munderover':
        return [_stacked(at(0), under: at(1, _small), over: at(2, _small))];
      case 'mfrac':
        return [
          ..._grouped(at(0), kids.isNotEmpty ? kids[0] : null),
          _t('/'),
          ..._grouped(at(1), kids.length > 1 ? kids[1] : null),
        ];
      case 'msqrt':
        return [_t('√('), ...all(), _t(')')];
      case 'mroot':
        return [_script(at(1, _small), superscript: true), _t('√('), ...at(0), _t(')')];
      case 'mfenced':
        final open = node.attributes['open'] ?? '(';
        final close = node.attributes['close'] ?? ')';
        final sep = node.attributes['separators'] ?? ',';
        return [
          _t(open),
          for (final (i, k) in kids.indexed) ...[if (i > 0) _t(sep.isEmpty ? '' : sep[0]), ..._node(k, style)],
          _t(close),
        ];
      case 'mtable':
        return [
          _t('['),
          for (final (i, row) in kids.indexed) ...[
            if (i > 0) _t('; '),
            for (final (j, cell) in row.children.indexed) ...[if (j > 0) _t(', '), ..._node(cell, style)],
          ],
          _t(']'),
        ];
      case 'mphantom' || 'annotation' || 'annotation-xml':
        return const [];
      default: // math, mrow, mstyle, mpadded, semantics, menclose, …: their content
        return all();
    }
  }

  TextStyle get _small => style.copyWith(fontSize: (style.fontSize ?? 16) * 0.75);

  TextSpan _t(String text) => TextSpan(text: text, style: style);

  /// More than one token gets brackets, so `a+b` over `c` reads `(a+b)/c`.
  List<InlineSpan> _grouped(List<InlineSpan> spans, dom.Element? element) {
    final single = element != null && const {'mi', 'mn', 'mtext', 'ms'}.contains(element.localName);
    return single ? spans : [_t('('), ...spans, _t(')')];
  }

  /// An over/under script centred above/below its base (the Δ on a reaction arrow), aligned to the text by the
  /// base's baseline.
  InlineSpan _stacked(List<InlineSpan> base, {List<InlineSpan>? over, List<InlineSpan>? under}) {
    Widget text(List<InlineSpan> spans, TextStyle s) => Text.rich(
      TextSpan(children: spans),
      style: s,
      textScaler: TextScaler.noScaling,
    );
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tight line height for the scripts, so the Δ sits just above the arrow, not a line away.
          if (over != null) IgnoreBaseline(child: text(over, _small.copyWith(height: 1))),
          text(base, style),
          if (under != null) IgnoreBaseline(child: text(under, _small.copyWith(height: 1))),
        ],
      ),
    );
  }

  InlineSpan _script(List<InlineSpan> spans, {required bool superscript}) {
    final small = _small;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, (superscript ? -0.45 : 0.25) * (small.fontSize ?? 12)),
        child: Text.rich(
          TextSpan(children: spans),
          style: small,
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}

/// An inline formula part. It keeps its baseline. When it fits the line it is drawn as is; wider than the line it is
/// first shrunk to fit, but never below the size it has at text scale 1.0 ([minScale]: a student who chose large text
/// still reads it at least at normal size); what still doesn't fit scrolls sideways (drag). The side hiding more of
/// it fades out under a chevron, so the student can see there is more (in 534432 the options differ at the end).
class _ScrollIfWide extends StatefulWidget {
  const _ScrollIfWide(this.child, {required this.minScale});

  final Widget child;
  final double minScale;

  @override
  State<_ScrollIfWide> createState() => _ScrollIfWideState();
}

class _ScrollIfWideState extends State<_ScrollIfWide> {
  double _offset = 0;
  double _maxOffset = 0;

  void _onOverflow(double overflow) {
    if (overflow == _maxOffset) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _maxOffset = overflow);
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewport = _FitOrScroll(
      offset: _offset.clamp(0, _maxOffset).toDouble(),
      minScale: widget.minScale,
      indicator: Theme.of(context).colorScheme.primary,
      onOverflow: _onOverflow,
      child: widget.child,
    );
    if (_maxOffset <= 0) return viewport;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => setState(() => _offset = (_offset - d.delta.dx).clamp(0, _maxOffset).toDouble()),
      child: viewport,
    );
  }
}

class _FitOrScroll extends SingleChildRenderObjectWidget {
  const _FitOrScroll({
    required this.offset,
    required this.minScale,
    required this.indicator,
    required this.onOverflow,
    required super.child,
  });

  final double offset;
  final double minScale;
  final Color indicator;
  final ValueChanged<double> onOverflow;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFitOrScroll(offset: offset, minScale: minScale, indicator: indicator, onOverflow: onOverflow);

  @override
  void updateRenderObject(BuildContext context, RenderFitOrScroll renderObject) {
    renderObject
      ..offset = offset
      ..minScale = minScale
      ..indicator = indicator
      ..onOverflow = onOverflow;
  }
}

// Alpha values for the fade mask (BlendMode.dstIn keeps the content's own colours): not theme colours.
const _maskKeep = Color(0xFF000000);
const _maskClear = Color(0x00000000);

/// The render side of [_ScrollIfWide] (public for tests: [scale], [maxOffset]).
///
/// Its child (flutter_math_fork's RenderLine) has no dry layout, so a RichQuestion with maths must not sit inside
/// IntrinsicWidth/IntrinsicHeight (AlertDialog content uses IntrinsicWidth); Mobile_Guidelines §6.
class RenderFitOrScroll extends RenderProxyBox {
  RenderFitOrScroll({
    required this._offset,
    required this._minScale,
    required this._indicator,
    required this.onOverflow,
  });

  static const fadeWidth = 24.0;

  ValueChanged<double> onOverflow;
  double _offset;
  double _minScale;
  Color _indicator;
  double _scale = 1;
  double _maxOffset = 0;

  double get scale => _scale;
  double get maxOffset => _maxOffset;
  double get offset => _offset.clamp(0, _maxOffset).toDouble();

  set offset(double value) {
    if (value == _offset) return;
    _offset = value;
    markNeedsPaint();
  }

  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  set indicator(Color value) {
    if (value == _indicator) return;
    _indicator = value;
    markNeedsPaint();
  }

  bool get _overflows => _maxOffset > 0;

  @override
  bool get alwaysNeedsCompositing => _overflows;

  Matrix4 get _transform => Matrix4.identity()
    ..translateByDouble(-offset, 0, 0, 1)
    ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(BoxConstraints(maxHeight: constraints.maxHeight), parentUsesSize: true);
    final width = child.size.width;
    final fits = width <= constraints.maxWidth;
    _scale = fits ? 1 : math.min(1, math.max(constraints.maxWidth / width, _minScale));
    size = constraints.constrain(child.size * _scale);
    final overflowsBefore = _overflows;
    _maxOffset = math.max(0, width * _scale - size.width);
    if (overflowsBefore != _overflows) markNeedsCompositingBitsUpdate();
    onOverflow(_maxOffset);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final b = child?.getDistanceToActualBaseline(baseline);
    return b == null ? null : b * _scale;
  }

  /// The fade mask's alpha from start to end: clear on each side that hides content (read by tests).
  @visibleForTesting
  List<Color> get maskColors => [
    if (offset > 0) _maskClear else _maskKeep,
    _maskKeep,
    _maskKeep,
    if (offset < _maxOffset) _maskClear else _maskKeep,
  ];

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (!_overflows && _scale == 1) {
      context.paintChild(child, offset);
      return;
    }
    if (!_overflows) {
      context.pushTransform(needsCompositing, offset, _transform, (c, o) => c.paintChild(child, o));
      return;
    }
    final hiddenStart = this.offset > 0;
    final hiddenEnd = this.offset < _maxOffset;
    final bounds = Offset.zero & size;
    void content(PaintingContext c, Offset o) =>
        c.pushTransform(needsCompositing, o, _transform, (c, o) => c.paintChild(child, o));
    context.pushClipRect(needsCompositing, offset, bounds, (c, o) {
      final fade = math.min(fadeWidth, size.width / 3) / size.width;
      final mask = LinearGradient(colors: maskColors, stops: [0, fade, 1 - fade, 1]).createShader(bounds);
      c.pushLayer(
        ShaderMaskLayer()
          ..shader = mask
          ..maskRect = bounds.shift(o)
          ..blendMode = BlendMode.dstIn,
        content,
        o,
      );
      final paint = Paint()..color = _indicator;
      final h = math.min(10.0, size.height / 2);
      final cy = o.dy + size.height / 2;
      if (hiddenEnd) {
        final x = o.dx + size.width - 1;
        c.canvas.drawPath(
          Path()
            ..moveTo(x - h * 0.6, cy - h / 2)
            ..lineTo(x, cy)
            ..lineTo(x - h * 0.6, cy + h / 2)
            ..close(),
          paint,
        );
      }
      if (hiddenStart) {
        final x = o.dx + 1;
        c.canvas.drawPath(
          Path()
            ..moveTo(x + h * 0.6, cy - h / 2)
            ..lineTo(x, cy)
            ..lineTo(x + h * 0.6, cy + h / 2)
            ..close(),
          paint,
        );
      }
    });
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, transformed) => child.hitTest(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_transform);
}

/// A diagram (inline SVG or a data-URI image): on a light backing (the source draws in fixed dark colours, so dark
/// mode needs it), at most 240 dp high, tap to see it full screen with pinch zoom.
class _Diagram extends StatelessWidget {
  const _Diagram.svg(String this.svg, {this.complete = true}) : bytes = null, alt = null;
  const _Diagram.image(List<int> this.bytes, this.alt) : svg = null, complete = true;

  static const maxHeight = 240.0;

  final String? svg;
  final List<int>? bytes;
  final String? alt;

  /// False when part of the drawing (a marker) could not be placed: said under the diagram.
  final bool complete;

  Widget _picture({double? height}) => svg != null
      ? SvgPicture.string(svg!, height: height, fit: BoxFit.contain, errorBuilder: (_, _, _) => const _FigureNotShown())
      : Image.memory(
          Uint8List.fromList(bytes!),
          height: height,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const _FigureNotShown(),
        );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final diagram = Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        image: true,
        label: alt == null || alt!.isEmpty ? l10n.diagramZoom : '$alt. ${l10n.diagramZoom}',
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _zoom(context),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight, minHeight: AppSizes.minTapTarget),
                child: ExcludeSemantics(child: _picture()),
              ),
            ),
          ),
        ),
      ),
    );
    if (complete) return diagram;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        diagram,
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.diagramIncomplete, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ],
    );
  }

  void _zoom(BuildContext context) {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.white,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: SizedBox.expand(child: _picture()),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: AppSpacing.sm,
              end: AppSpacing.sm,
              child: SafeArea(
                child: IconButton.filledTonal(
                  icon: const Icon(AppIcons.close),
                  tooltip: l10n.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In place of a figure that can't be drawn (an undecodable image, an SVG flutter_svg can't parse): said, never blank.
class _FigureNotShown extends StatelessWidget {
  const _FigureNotShown();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(AppIcons.brokenImage, color: theme.colorScheme.error),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            context.l10n.figureNotShown,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      ],
    );
  }
}
