"""Clean a field's HTML down to the bundle subset (docs/Content_Pipeline.md §3, D-020).

Runs after `mathml.convert_math_in_html`, so maths is already `<tex>`/`<tex display>` (or `<mathml>` on failure).
The output is rebuilt from scratch out of an allow-list: allowed elements with allowed, checked attribute values,
and all text re-escaped. So nothing the source sends can reach the app as markup unless it is on the list, however
the source is formed.

Text is never changed (Rule A1). Every removal is recorded; a removal that could change what a student sees (a
dropped word, a lost underline or colour, an unknown element, text that would become invisible, a mis-nested or
unclosed formatting tag) is **lossy**, and the bundle builder refuses a set with any lossy removal (ERROR/WHY/FIX), so
a person looks at it instead of a student seeing a changed question. Harmless removals (layout-only `style` on a
wrapper, `class`, a `div` becoming `<p>`, comments) are only reported.

A `<` that does not start a well-formed tag (`0<x<1`, `a<b, so`) is the source's literal less-than sign: it is kept as
text. html.parser would otherwise read it as the start of a tag and lose the text after it.

Three vocabularies:
- HTML: the §3 subset, plus our `<tex>` and `<mathml>`;
- inline `<svg>` diagrams (circuit and graph options in Unit-A sets): shapes and text, no scripts, links or styles;
- inside `<mathml>` (a formula the converter could not convert, kept for a later converter): presentation MathML.
"""

import html
import re
from dataclasses import dataclass, field
from html.parser import HTMLParser

HTML_ELEMENTS = {
    "p", "br", "b", "strong", "i", "em", "u", "sub", "sup", "span", "table", "tr", "td", "th", "ul", "ol", "li",
    "img", "tex", "mathml",
}  # fmt: skip
VOID_ELEMENTS = {"br", "img"}
# Block wrappers become <p> so their line break survives (harmless).
BLOCK_TO_P = {"div", "figure", "section", "article", "blockquote", "center"}
# Elements whose content is never question text: dropped whole. Dropping text from any but the first three is lossy.
DROP_WITH_CONTENT = {
    "script", "style", "template", "iframe", "object", "embed", "noscript", "head", "title", "link", "meta", "base",
    "foreignobject", "audio", "video", "canvas", "source", "track", "param", "input",
}  # fmt: skip
SILENT_DROPS = {"script", "style", "template"}
VOID_DROPS = {"embed", "source", "track", "param", "input", "link", "meta", "base"}
# Known HTML that is unwrapped (text kept). Structural ones are harmless; the rest lose formatting → lossy.
HARMLESS_UNWRAP = {"thead", "tbody", "tfoot", "html", "body", "colgroup", "col", "nobr"}
LOSSY_UNWRAP = {
    "font", "a", "small", "big", "s", "strike", "del", "ins", "mark", "abbr", "code", "kbd", "var", "cite", "q",
    "label", "caption", "dl", "dt", "dd", "hr", "pre", "form", "button", "select", "option", "textarea", "h1", "h2",
    "h3", "h4", "h5", "h6", "header", "footer", "address", "tt", "wbr",
}  # fmt: skip
# HTML closes these implicitly, so the source may leave them open (harmless when we close them).
AUTO_CLOSING = {"p", "li", "td", "th", "tr"}
# A new <tag> ends the open element in `targets`, unless a `boundaries` element is open in between.
_IMPLIED_END: dict[str, tuple[set[str], set[str]]] = {
    "li": ({"li"}, {"ul", "ol"}),
    "td": ({"td", "th"}, {"tr", "table"}),
    "th": ({"td", "th"}, {"tr", "table"}),
    "tr": ({"tr"}, {"table"}),
    "p": ({"p"}, {"td", "th", "li"}),
}

SVG_ELEMENTS = {
    "svg", "g", "defs", "marker", "line", "circle", "ellipse", "path", "polygon", "polyline", "rect", "text", "tspan",
}  # fmt: skip
SVG_TEXT_ELEMENTS = {"text", "tspan"}
MATHML_ELEMENTS = {
    "math", "mrow", "mi", "mn", "mo", "mtext", "mspace", "ms", "msub", "msup", "msubsup", "mfrac", "msqrt", "mroot",
    "mover", "munder", "munderover", "mfenced", "mtable", "mtr", "mtd", "mlabeledtr", "mmultiscripts", "mprescripts",
    "none", "mstyle", "mpadded", "mphantom", "menclose", "semantics", "annotation", "merror", "maction", "mglyph",
}  # fmt: skip
KNOWN_ELEMENTS = (
    HTML_ELEMENTS | BLOCK_TO_P | DROP_WITH_CONTENT | HARMLESS_UNWRAP | LOSSY_UNWRAP | SVG_ELEMENTS | MATHML_ELEMENTS
)

SVG_NS = "http://www.w3.org/2000/svg"
MATHML_NS = "http://www.w3.org/1998/Math/MathML"

# html.parser lowercases attribute names; SVG's are case-sensitive.
SVG_ATTRIBUTE_CASE = {
    "viewbox": "viewBox", "preserveaspectratio": "preserveAspectRatio", "markerwidth": "markerWidth",
    "markerheight": "markerHeight", "markerunits": "markerUnits", "refx": "refX", "refy": "refY",
}  # fmt: skip

_SVG_PAINT = {
    "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-dasharray", "stroke-opacity",
    "fill-opacity", "opacity", "transform", "marker-start", "marker-mid", "marker-end",
}  # fmt: skip
_SVG_TEXT = {"x", "y", "dx", "dy", "font-family", "font-size", "font-weight", "font-style", "text-anchor"}
SVG_ATTRIBUTES: dict[str, set[str]] = {
    "svg": {"width", "height", "viewBox", "xmlns", "preserveAspectRatio"},
    "g": _SVG_PAINT | {"font-family", "font-size", "font-weight", "text-anchor"},
    "defs": set(),
    "marker": _SVG_PAINT | {"id", "markerWidth", "markerHeight", "markerUnits", "refX", "refY", "orient", "viewBox"},
    "line": _SVG_PAINT | {"x1", "y1", "x2", "y2"},
    "circle": _SVG_PAINT | {"cx", "cy", "r"},
    "ellipse": _SVG_PAINT | {"cx", "cy", "rx", "ry"},
    "path": _SVG_PAINT | {"d"},
    "polygon": _SVG_PAINT | {"points"},
    "polyline": _SVG_PAINT | {"points"},
    "rect": _SVG_PAINT | {"x", "y", "width", "height", "rx", "ry"},
    "text": _SVG_PAINT | _SVG_TEXT,
    "tspan": _SVG_PAINT | _SVG_TEXT,
}

MATHML_ATTRIBUTES = {
    "display", "mathvariant", "stretchy", "fence", "form", "separator", "linethickness", "open", "close", "separators",
    "accent", "accentunder", "width", "height", "depth", "lspace", "rspace", "voffset", "scriptlevel", "displaystyle",
    "columnalign", "rowalign", "columnspan", "rowspan", "notation", "xmlns", "alttext", "movablelimits", "largeop",
    "symmetric", "minsize", "maxsize", "bevelled", "numalign", "denomalign",
}  # fmt: skip

# Values: numbers, lengths, colours, path data, point lists, keywords, font lists. No ':' (no URLs or schemes), no
# '(' (no url()/expression()), no quotes or semicolons (no CSS).
_PLAIN_VALUE = re.compile(r"[A-Za-z0-9#.,%+\-\s]*", re.ASCII)
_LOCAL_URL = re.compile(r"url\(#[A-Za-z][\w-]*\)", re.ASCII)
_TRANSFORM = re.compile(r"(?:\s*(?:matrix|translate|scale|rotate|skewX|skewY)\([-0-9.,eE\s]*\)\s*)+", re.ASCII)
_ID = re.compile(r"[A-Za-z][\w-]*", re.ASCII)
_INTEGER = re.compile(r"[1-9][0-9]{0,2}", re.ASCII)
_PIXELS = re.compile(r"[0-9]{1,4}", re.ASCII)
_DATA_IMAGE = re.compile(r"data:image/(?:png|jpeg|gif|webp);base64,[A-Za-z0-9+/=\s]+", re.ASCII)
# A layout-only inline style (wrappers in the source: "margin:5px 0 4px;", "vertical-align:middle;").
_LAYOUT_PROPERTIES = {
    "display", "vertical-align", "margin", "margin-top", "margin-bottom", "margin-left", "margin-right", "padding",
    "padding-top", "padding-bottom", "padding-left", "padding-right",
}  # fmt: skip
_LAYOUT_STYLE_ELEMENTS = {"svg", "div", "figure", "section", "p", "center"}
# Attributes that never change what is drawn (behaviour, metadata): dropping them is harmless. Event handlers
# (on*) are dropped for safety and are harmless in this sense too.
_HARMLESS_ATTRIBUTES = {"class", "id", "lang", "title", "tabindex"}

# A well-formed tag at a '<' (name, attributes with or without quoted values, optional '/').
_TAG = re.compile(
    r"""</?([A-Za-z][A-Za-z0-9-]*)(?:\s+[^\s"'<>/=]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'<>=`]+))?)*\s*/?>""",
    re.ASCII,
)


@dataclass
class CleanResult:
    html: str
    removed: list[str] = field(default_factory=list)  # every removal, for the import report
    lossy: list[str] = field(default_factory=list)  # removals that may change what a reader sees: the build fails

    @property
    def ok(self) -> bool:
        return not self.lossy


def _svg_value_ok(name: str, value: str) -> bool:
    if name == "xmlns":
        return value == SVG_NS
    if name.startswith("marker-"):
        return value == "none" or bool(_LOCAL_URL.fullmatch(value))
    if name == "transform":
        return bool(_TRANSFORM.fullmatch(value))
    if name == "id":
        return bool(_ID.fullmatch(value))
    return bool(_PLAIN_VALUE.fullmatch(value))


def _layout_only(style: str) -> bool:
    declarations = [d for d in style.split(";") if d.strip()]
    return bool(declarations) and all(
        ":" in d and d.split(":", 1)[0].strip().lower() in _LAYOUT_PROPERTIES for d in declarations
    )


_COMPLETE_SPECIAL = re.compile(r"<!--.*?-->|<!\[CDATA\[.*?\]\]>|<!DOCTYPE[^<>]*>|<\?[^<>]*\?>", re.S | re.I)


def _escape_stray_less_than(field_html: str) -> tuple[str, int, int]:
    """Escape every '<' that html.parser must not read as markup.

    Returns the text, how many literal less-than signs were escaped (harmless: no '>' follows before the next '<' or
    the end, as in `0<x<1`, so the student sees the source's sign), and how many were *malformed* tags (lossy: a '>'
    does follow, as in `<o:p>`, `<img …"alt=…>`, `<m:math>`, or an unfinished `<!` or `<?`, which a browser reads as a
    bogus comment that hides text; the student would see something other than the source shows). A '<' before a
    non-ASCII letter (a Bangla inequality) starts no tag in HTML or html.parser and stays as it is. A well-formed
    tag is copied whole, so a '<' inside one of its quoted attribute values is not looked at again.
    """
    out: list[str] = []
    stray = malformed = 0
    i = 0
    while True:
        j = field_html.find("<", i)
        if j < 0:
            out.append(field_html[i:])
            return "".join(out), stray, malformed
        out.append(field_html[i:j])
        rest = field_html[j : j + 2]
        special = _COMPLETE_SPECIAL.match(field_html, j) if rest in {"<!", "<?"} else None
        if special:
            out.append(special.group(0))  # a complete comment / CDATA / doctype / PI: the parser handles it
            i = special.end()
            continue
        tag = _TAG.match(field_html, j) if rest not in {"<!", "<?"} else None
        if tag:
            out.append(tag.group(0))
            i = tag.end()
            continue
        if len(rest) == 2 and ((rest[1].isascii() and rest[1].isalpha()) or rest[1] in "/!?"):
            out.append("&lt;")  # html.parser would take it for markup
            next_lt, next_gt = field_html.find("<", j + 1), field_html.find(">", j + 1)
            if rest[1] in "!?" or (next_gt >= 0 and (next_lt < 0 or next_gt < next_lt)):
                # an unfinished <! or <? is a bogus comment in a browser: it hides text up to the next '>' or the end
                malformed += 1
            else:
                stray += 1
        else:
            out.append("<")  # '<' before a space, digit, '=' …: html.parser keeps it as text
        i = j + 1


def visible_text(markup: str) -> str:
    """The text a reader sees, by a regex tag strip that does not use html.parser: the independent check the bundle
    builder runs on every field (source vs output), so a cleaner bug can never silently change question text."""
    markup = re.sub(r"<(script|style|template)\b.*?</\1\s*>", "", markup, flags=re.S | re.I)
    markup = re.sub(r"<!--.*?-->|<!\[CDATA\[.*?\]\]>", "", markup, flags=re.S)
    # HTML starts a tag only at '<' + ASCII letter, '/', '!' or '?' (`a < b and c > d` is text), and a quoted
    # attribute value may hold '<' or '>' (`alt="a<b"`)
    return html.unescape(re.sub(r"""<[A-Za-z/!?](?:"[^"]*"|'[^']*'|[^<>"'])*>""", "", markup))


class _Cleaner(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.out: list[str] = []
        self.removed: list[str] = []
        self.lossy: list[str] = []
        self.stack: list[str] = []  # open output elements
        self.skip_depth = 0  # inside a DROP_WITH_CONTENT element
        self.skip_tag = ""

    # --- helpers ---------------------------------------------------------------------------------------------------

    def _note(self, what: str, *, lossy: bool) -> None:
        if what not in self.removed:
            self.removed.append(what)
        if lossy and what not in self.lossy:
            self.lossy.append(what)

    def _context(self) -> str:
        for tag in reversed(self.stack):
            if tag in {"svg", "mathml", "tex"}:
                return tag
        return "html"

    def _attribute_ok(self, tag: str, name: str, value: str | None, context: str) -> bool:
        if context == "svg":
            return value is not None and name in SVG_ATTRIBUTES.get(tag, set()) and _svg_value_ok(name, value)
        if context == "mathml":
            if value is None or name not in MATHML_ATTRIBUTES:
                return False
            return value == MATHML_NS if name == "xmlns" else bool(_PLAIN_VALUE.fullmatch(value))
        if tag == "tex":
            return name == "display" and not value
        if tag == "img":
            return value is not None and (
                (name == "src" and bool(_DATA_IMAGE.fullmatch(value)))
                or name == "alt"
                or (name in {"width", "height"} and bool(_PIXELS.fullmatch(value)))
            )
        if tag in {"td", "th"}:
            return name in {"colspan", "rowspan"} and value is not None and bool(_INTEGER.fullmatch(value))
        return False

    def _attributes(self, tag: str, source_tag: str, attrs: list[tuple[str, str | None]], context: str) -> str:
        kept: list[str] = []
        for raw_name, value in attrs:
            name = SVG_ATTRIBUTE_CASE.get(raw_name, raw_name) if context == "svg" else raw_name
            if self._attribute_ok(tag, name, value, context):
                kept.append(f" {name}" if value is None else f' {name}="{html.escape(value, quote=True)}"')
                continue
            harmless = (
                raw_name in _HARMLESS_ATTRIBUTES
                or raw_name.startswith(("on", "data-"))
                or (raw_name == "style" and source_tag in _LAYOUT_STYLE_ELEMENTS and _layout_only(value or ""))
            )
            self._note(f"<{source_tag} {raw_name}>", lossy=not harmless)
        return "".join(kept)

    def _allowed(self, tag: str, context: str) -> bool:
        if context == "svg":
            return tag in SVG_ELEMENTS
        if context == "mathml":
            return tag in MATHML_ELEMENTS
        if context == "tex":
            return False  # LaTeX is text only
        return tag in HTML_ELEMENTS or tag == "svg"

    def _close_implied(self, tag: str) -> None:
        """HTML ends an open <li>/<td>/<th>/<tr>/<p> when the next one starts (`<li>i<li>ii`): do the same, so the
        structure is the one a browser shows (not a list inside a list item)."""
        targets, boundaries = _IMPLIED_END[tag]
        for open_tag in reversed(self.stack):
            if open_tag in boundaries:
                return
            if open_tag in targets:
                self._close_to(open_tag)
                return

    def _close_to(self, tag: str) -> None:
        """Close open elements down to `tag`; closing a formatting element early (mis-nesting) is lossy."""
        while self.stack:
            open_tag = self.stack.pop()
            self.out.append(f"</{open_tag}>")
            if open_tag == tag:
                return
            if open_tag not in AUTO_CLOSING:
                self._note(f"<{open_tag}> closed by </{tag}> (mis-nested)", lossy=True)

    # --- parser callbacks ------------------------------------------------------------------------------------------

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self._start(tag, attrs, self_closing=False)

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self._start(tag, attrs, self_closing=True)

    def _start(self, tag: str, attrs: list[tuple[str, str | None]], *, self_closing: bool) -> None:
        if self.skip_depth:
            if tag == self.skip_tag and not self_closing:
                self.skip_depth += 1
            return
        context = self._context()
        if tag not in KNOWN_ELEMENTS:
            self._note(f"unknown element <{tag}>", lossy=True)
            return
        if tag in DROP_WITH_CONTENT:
            self._note(f"<{tag}> and its content", lossy=False)
            if tag == "input" and any(name == "value" and (value or "").strip() for name, value in attrs):
                self._note("text inside <input> dropped", lossy=True)  # a browser shows the value
            if not self_closing and tag not in VOID_DROPS:
                self.skip_depth, self.skip_tag = 1, tag
            return
        source_tag = tag
        if context == "html" and tag in _IMPLIED_END:
            self._close_implied(tag)
        if context == "html" and tag in BLOCK_TO_P:
            self._note(f"<{tag}> → <p>", lossy=False)
            if "p" in self.stack:
                self._close_to("p")  # a block starts a new paragraph (no <p> inside <p>)
            tag = "p"
        if not self._allowed(tag, context):
            harmless = context == "html" and tag in HARMLESS_UNWRAP
            self._note(f"<{tag}>" + ("" if harmless else " (formatting lost)"), lossy=not harmless)
            return
        element_context = "svg" if tag == "svg" else context
        self.out.append(f"<{tag}{self._attributes(tag, source_tag, attrs, element_context)}")
        if tag in VOID_ELEMENTS and context == "html":
            self.out.append(">")
        elif self_closing and element_context in {"svg", "mathml"}:
            self.out.append("/>")
        else:
            self.out.append(">")
            self.stack.append(tag)

    def handle_endtag(self, tag: str) -> None:
        if self.skip_depth:
            if tag == self.skip_tag:
                self.skip_depth -= 1
            return
        if self._context() == "html" and tag in BLOCK_TO_P:
            tag = "p"
        if tag in self.stack:
            self._close_to(tag)
        # else: the end of an unwrapped element, or of one never opened: nothing to close

    def handle_data(self, data: str) -> None:
        if self.skip_depth:
            if data.strip() and self.skip_tag not in SILENT_DROPS:
                self._note(f"text inside <{self.skip_tag}> dropped", lossy=True)
            return
        if data.strip() and self._context() == "svg" and self.stack[-1] not in SVG_TEXT_ELEMENTS:
            self._note("text outside <text> in an <svg> (it would not be drawn)", lossy=True)
        self.out.append(html.escape(data, quote=False))

    def handle_comment(self, data: str) -> None:
        self._note("<!-- comment -->", lossy=False)

    def handle_decl(self, decl: str) -> None:
        self._note("<!declaration>", lossy=False)

    def unknown_decl(self, data: str) -> None:
        self._note("<![CDATA[…]]> (its text is not kept)", lossy=True)

    def handle_pi(self, data: str) -> None:
        self._note("<?processing instruction?>", lossy=False)

    def finish(self) -> CleanResult:
        self.close()
        if self.skip_depth:
            self._note(f"<{self.skip_tag}> never closed (the rest of the field would be dropped)", lossy=True)
        while self.stack:
            open_tag = self.stack.pop()
            self.out.append(f"</{open_tag}>")
            if open_tag not in AUTO_CLOSING:
                self._note(f"<{open_tag}> never closed", lossy=True)
        return CleanResult(html="".join(self.out), removed=self.removed, lossy=self.lossy)


def clean_html(field_html: str) -> CleanResult:
    """The field's HTML reduced to the bundle subset, what was removed, and which removals are lossy."""
    escaped, stray, malformed = _escape_stray_less_than(field_html)
    cleaner = _Cleaner()
    if stray:
        cleaner._note("'<' that starts no tag, kept as text", lossy=False)
    if malformed:
        cleaner._note("malformed or prefixed tag (it would show as text)", lossy=True)
    cleaner.feed(escaped)
    return cleaner.finish()
