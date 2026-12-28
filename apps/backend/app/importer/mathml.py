# ruff: noqa: RUF001  (this module maps look-alike Unicode maths symbols on purpose)
"""MathML → LaTeX for the app's maths renderer (FR-10.3, docs/Content_Pipeline.md §5, D-019).

Each `<math>` in a field becomes `<tex>…</tex>` (`<tex display>` for display="block"). The converter is deliberately
small and strict: it knows the presentation-MathML elements the question bank uses and emits only commands that
flutter_math_fork renders (`ALLOWED_COMMANDS`). Anything else (an unknown element or symbol, text the maths fonts
can't draw such as Bangla, a LaTeX result that fails `latex_problems`) is a *failure*: the original MathML is kept as
`<mathml>…</mathml>`, the field gets `latex_ok = false`, and the app shows its fallback (Mobile_Guidelines §6). The
converter never guesses: no output is better than wrong maths. Text and numbers are carried over as written (Rule A1).
"""

import html
import re
import unicodedata
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from html.entities import html5

_MATH = re.compile(r"<math\b[^>]*>.*?</math\s*>", re.S | re.I)
# Any other trace of MathML (an unclosed <math>, a prefixed <m:math>) must not pass as plain text with latex_ok true.
_MATH_LEFTOVER = re.compile(r"</?\s*(?:[A-Za-z][\w.-]*:)?math\b", re.I)
_NAMED_ENTITY = re.compile(r"&([A-Za-z][A-Za-z0-9]*);")
_XML_ENTITIES = {"lt", "gt", "amp", "quot", "apos"}
_NBSP = "\u00a0"
_PRIMES = {"′": 1, "″": 2, "‴": 3}

# Attributes each element may carry. Every one listed here either is handled below or only changes spacing/stretching
# (never which symbol is drawn); any other attribute, or a value not handled, fails the formula (never a guess).
ALLOWED_ATTRIBUTES = {
    "math": {"display", "alttext"},
    "mi": {"mathvariant"},
    "mn": {"mathvariant"},
    "mtext": {"mathvariant"},
    "mo": {"mathvariant", "stretchy", "fence", "form", "separator"},
    "mfrac": {"linethickness"},
    "mfenced": {"open", "close", "separators"},
    "mover": {"accent"},
    "munder": {"accentunder"},
    "munderover": {"accent", "accentunder"},
    "mspace": {"width", "height", "depth", "linebreak"},  # linebreak: only "newline" at either end (_parts)
    "mpadded": {"width", "height", "depth", "lspace"},  # voffset: only as a whole over/under script (_script)
    "mstyle": {"scriptlevel", "displaystyle"},
    "mtable": {"columnalign", "rowalign"},
    "mtr": {"columnalign", "rowalign"},
    "mtd": {"columnalign", "rowalign"},
}

FUNCTIONS = {
    "sin", "cos", "tan", "cot", "sec", "csc", "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "coth",
    "log", "ln", "lg", "exp", "lim", "max", "min", "sup", "inf", "det", "gcd", "deg", "arg", "dim", "ker",
}  # fmt: skip
LIMIT_FUNCTIONS = {"lim", "max", "min", "sup", "inf"}

GREEK = {
    "α": "alpha", "β": "beta", "γ": "gamma", "δ": "delta", "ε": "varepsilon", "ϵ": "epsilon", "ζ": "zeta",
    "η": "eta", "θ": "theta", "ϑ": "vartheta", "ι": "iota", "κ": "kappa", "λ": "lambda", "μ": "mu", "µ": "mu",
    "ν": "nu", "ξ": "xi", "π": "pi", "ρ": "rho", "σ": "sigma", "ς": "varsigma", "τ": "tau", "υ": "upsilon",
    "φ": "varphi", "ϕ": "phi", "χ": "chi", "ψ": "psi", "ω": "omega", "Γ": "Gamma", "Δ": "Delta", "∆": "Delta",
    "Θ": "Theta", "Λ": "Lambda", "Ξ": "Xi", "Π": "Pi", "Σ": "Sigma", "Υ": "Upsilon", "Φ": "Phi", "Ψ": "Psi",
    "Ω": "Omega", "\u2126": "Omega",
}  # fmt: skip

SYMBOLS = {
    "−": "-", "–": "-", "×": r"\times", "·": r"\cdot", "⋅": r"\cdot", "∙": r"\cdot", "÷": r"\div",
    "±": r"\pm", "∓": r"\mp", "⇒": r"\Rightarrow", "⟹": r"\Rightarrow", "⇐": r"\Leftarrow",
    "⇔": r"\Leftrightarrow", "→": r"\rightarrow", "⟶": r"\longrightarrow", "←": r"\leftarrow",
    "↔": r"\leftrightarrow", "⇌": r"\rightleftharpoons", "↑": r"\uparrow", "↓": r"\downarrow",
    "∫": r"\int", "∬": r"\iint", "∮": r"\oint", "∑": r"\sum", "∏": r"\prod", "≤": r"\le", "⩽": r"\le",
    "≥": r"\ge", "⩾": r"\ge", "≠": r"\ne", "≈": r"\approx", "≃": r"\simeq", "≅": r"\cong", "≡": r"\equiv",
    "∼": r"\sim", "∝": r"\propto", "∞": r"\infty", "∘": r"\circ", "°": r"^{\circ}", "∂": r"\partial", "∇": r"\nabla",
    "∈": r"\in", "∉": r"\notin", "⊂": r"\subset", "⊆": r"\subseteq", "⊃": r"\supset", "∪": r"\cup",
    "∩": r"\cap", "∀": r"\forall", "∃": r"\exists",
    "…": r"\ldots", "⋯": r"\cdots", "∥": r"\parallel", "‖": r"\|", "⊥": r"\perp", "∠": r"\angle",
    "△": r"\triangle", "∴": r"\therefore", "∵": r"\because", "ı": r"\imath", "ȷ": r"\jmath",
    "ℏ": r"\hbar", "ħ": r"\hbar",
    "ℝ": r"\mathbb{R}", "ℕ": r"\mathbb{N}", "ℤ": r"\mathbb{Z}", "ℚ": r"\mathbb{Q}", "ℂ": r"\mathbb{C}",
    "√": r"\surd", "∅": r"\emptyset", "ℓ": r"\ell", "\u2009": r"\,", "\u2006": r"\,", "\u200a": r"\,",
    _NBSP: r"\ ", "{": r"\{", "}": r"\}", "%": r"\%", "#": r"\#", "&": r"\&", "~": r"\sim",
    # invisible operators (function application, times, separator, plus) draw nothing
    "\u2061": "", "\u2062": "", "\u2063": "", "\u2064": "",
}  # fmt: skip
SYMBOLS.update({k: "\\" + v for k, v in GREEK.items()})
_PLAIN = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-=<>()[]|/,.:;?!'* ")
_TEXT_ESCAPES = {"{": r"\{", "}": r"\}", "$": r"\$", "&": r"\&", "#": r"\#", "_": r"\_", "%": r"\%"}
_ZERO_WIDTH_JOINERS = {"\u200c", "\u200d"}  # ZWNJ/ZWJ shape Bangla conjuncts


def _is_bangla(ch: str) -> bool:
    return "\u0980" <= ch <= "\u09ff" or ch in _ZERO_WIDTH_JOINERS


def _check_bangla(text: str) -> None:
    """A lone Bangla letter is fine in `\\text{}`; a word is not (D-019).

    flutter_math_fork lays out text one code point at a time, so vowel signs, nukta and conjuncts of a Bangla word
    can't be shaped (a widget test drew a four-letter word as five separate glyphs). Such a formula fails and the app
    shows its fallback.
    """
    for run in re.findall(r"[\u0980-\u09ff\u200c\u200d]+", text):
        if len(run) > 1 or unicodedata.category(run) != "Lo":
            raise MathConversionError("Bangla word inside a formula (the maths renderer can't shape it)")


# Text-mode characters that are safe in `\text{}`. Left out on purpose: `"`, `` ` ``, `|`, `<`, `>` (font-dependent or
# changed glyphs in TeX text mode) and the ligatures `--`, `''` (checked in _mtext). None occurs in the source yet.
_TEXT_PLAIN = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-=()[]/,.:;?!'*@ ")

OVER_ACCENTS = {
    "→": r"\overrightarrow", "⃗": r"\overrightarrow", "⟶": r"\overrightarrow", "←": r"\overleftarrow",
    "↔": r"\overleftrightarrow", "^": r"\hat", "ˆ": r"\hat", "̂": r"\hat", "¯": r"\overline", "‾": r"\overline",
    "̅": r"\overline", "˙": r"\dot", "̇": r"\dot", "¨": r"\ddot", "̈": r"\ddot", "~": r"\tilde", "˜": r"\tilde",
    "̃": r"\tilde", "⏞": r"\overbrace",
}  # fmt: skip
UNDER_ACCENTS = {"_": r"\underline", "̲": r"\underline", "¯": r"\underline", "⏟": r"\underbrace"}
BIG_OPERATORS = {r"\int", r"\iint", r"\oint", r"\sum", r"\prod"}
FENCES = {"(": "(", ")": ")", "[": "[", "]": "]", "|": "|", "‖": r"\|", "{": r"\{", "}": r"\}", "": "."}

ALLOWED_COMMANDS = {
    "frac", "binom", "sqrt", "text", "mathrm", "mathbf", "boldsymbol", "mathbb", "left", "right", "begin", "end",
    "overset", "underset", "overrightarrow", "overleftarrow", "overleftrightarrow", "hat", "overline", "underline",
    "dot", "ddot", "tilde", "overbrace", "underbrace", "quad",
    *FUNCTIONS, *GREEK.values(),
    *(m for v in SYMBOLS.values() for m in re.findall(r"\\([A-Za-z]+)", v)),
    "circ", "prime",
}  # fmt: skip
ALLOWED_ESCAPES = {r"\,", r"\:", r"\;", r"\ ", r"\{", r"\}", r"\%", r"\#", r"\&", r"\_", r"\$", r"\|", r"\\"}
ALLOWED_ENVIRONMENTS = {"matrix"}


class MathConversionError(ValueError):
    pass


@dataclass
class MathResult:
    """A field after conversion. `latex_ok` is false when any `<math>` in it could not be converted."""

    html: str
    converted: int = 0
    failures: list[str] = field(default_factory=list)
    repaired: int = 0  # formulas converted after closing elements left open before </math> (F103, _close_left_open)

    @property
    def latex_ok(self) -> bool:
        return not self.failures


def _local(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def _check_attributes(el: ET.Element) -> None:
    tag = _local(el.tag)
    unknown = sorted(set(el.attrib) - ALLOWED_ATTRIBUTES.get(tag, set()))
    if unknown:
        raise MathConversionError(f"unsupported attribute {unknown[0]!r} on <{tag}>")
    variant = el.get("mathvariant")
    if variant is not None and tag != "mi" and variant != "normal":
        raise MathConversionError(f"unsupported mathvariant {variant!r} on <{tag}>")


def _text(el: ET.Element) -> str:
    # Token text exactly as written; only XML layout whitespace (not NBSP) is trimmed. A token with child elements
    # (<mtext>m<sup>2</sup></mtext>) would lose them, so it fails.
    if len(el):
        raise MathConversionError(f"element <{_local(el[0].tag)}> inside <{_local(el.tag)}>")
    return (el.text or "").strip(" \t\r\n")


def _join(parts: list[str]) -> str:
    out = ""
    for part in parts:
        if not part:
            continue
        if re.search(r"\\[A-Za-z]+$", out) and part[0].isalpha():
            out += " "  # `\times x`, never `\timesx`
        out += part
    return out


def _group(latex: str) -> str:
    r"""`latex` as one script base / argument: braces unless it is already a single token or `\cmd{…}`."""
    command = re.match(r"\\[A-Za-z]+", latex)
    if (
        len(latex) == 1
        or (command and command.end() == len(latex))
        or _is_braced(latex)
        or (command and _is_braced(latex[command.end() :]))
    ):
        return latex
    return "{" + latex + "}"


def _is_braced(latex: str) -> bool:
    if not (latex.startswith("{") and latex.endswith("}")):
        return False
    depth = 0
    for i, ch in enumerate(latex):
        if ch == "{" and (i == 0 or latex[i - 1] != "\\"):
            depth += 1
        elif ch == "}" and latex[i - 1] != "\\":
            depth -= 1
            if depth == 0 and i != len(latex) - 1:
                return False
    return True


def _symbols(text: str, where: str) -> str:
    out = []
    primes = 0
    for ch in text:
        if ch in _PRIMES:
            primes += _PRIMES[ch]  # two primes → ^{\prime\prime}, not ^{\prime}^{\prime} (a double superscript)
            continue
        if primes:
            out.append("^{" + r"\prime" * primes + "}")
            primes = 0
        if ch in _PLAIN and ch != " ":
            out.append(ch)
        elif ch in SYMBOLS:
            out.append(SYMBOLS[ch])
        elif ch == " ":
            continue
        else:
            raise MathConversionError(f"unsupported character U+{ord(ch):04X} in <{where}>")
    if primes:
        out.append("^{" + r"\prime" * primes + "}")
    return _join(out)


def _identifier(el: ET.Element) -> str:
    text = _text(el)
    if not text:
        return ""
    variant = el.get("mathvariant", "italic" if len(text) == 1 else "normal")
    # only single Latin letters carry a style here; bold Greek or a bold word would be drawn plain
    if (len(text) > 1 or not (text.isascii() and text.isalpha())) and (
        variant not in {"normal", "italic"} or (len(text) > 1 and variant != "normal")
    ):
        raise MathConversionError(f"unsupported mathvariant {variant!r} on <mi>")
    if text in FUNCTIONS:
        return "\\" + text
    if len(text) == 1 and text in GREEK:
        return "\\" + GREEK[text]  # upright/italic Greek both render as the Greek letter
    if len(text) == 1 and text.isascii() and text.isalpha():
        styled = {
            "italic": text,
            "normal": rf"\mathrm{{{text}}}",
            "bold": rf"\mathbf{{{text}}}",
            "bold-italic": rf"\boldsymbol{{{text}}}",
        }
        if variant not in styled:
            raise MathConversionError(f"unsupported mathvariant {variant!r}")
        return styled[variant]
    if text.isascii() and text.isalpha():
        return rf"\mathrm{{{text}}}"
    if all(_is_bangla(ch) for ch in text):
        _check_bangla(text)
        return rf"\text{{{text}}}"
    if len(text) == 1:
        return _symbols(text, "mi")
    raise MathConversionError(f"unsupported identifier text in <mi> ({len(text)} characters, non-ASCII)")


def _operator(el: ET.Element) -> str:
    text = _text(el)
    if text in FUNCTIONS:
        return "\\" + text
    if len(text) > 1 and text.isascii() and text.isalpha():
        return rf"\mathrm{{{text}}}"  # <mo>mod</mo>, upright like a multi-letter <mi>
    return _symbols(text, "mo")


def _mtext(el: ET.Element) -> str:
    r"""Text runs as `\text{…}`; a maths symbol inside the text (Ω, ·) is set as maths between the runs."""
    _text(el)  # fails on child elements
    text = (el.text or "").replace(_NBSP, " ").strip("\t\r\n")
    _check_bangla(text)
    if "--" in text or "''" in text:
        raise MathConversionError("text-mode ligature (-- or '') in <mtext>")
    parts: list[str] = []
    run = ""

    def flush() -> None:
        nonlocal run
        if run:
            parts.append(r"\ " if not run.strip() else rf"\text{{{run}}}")
        run = ""

    for ch in text:
        if ch in _TEXT_PLAIN or _is_bangla(ch):
            run += ch
        elif ch in _TEXT_ESCAPES:
            run += _TEXT_ESCAPES[ch]
        elif ch in SYMBOLS and ch not in _PLAIN:
            flush()
            parts.append(SYMBOLS[ch])
        else:
            raise MathConversionError(f"unsupported character U+{ord(ch):04X} in <mtext>")
    flush()
    return _join(parts)


def _space(el: ET.Element) -> str:
    if el.get("linebreak") is not None:
        raise MathConversionError(
            f"unsupported mspace linebreak {el.get('linebreak')!r} (only one at either end of the formula is dropped)"
        )
    width = (el.get("width") or "").strip().lstrip("+")
    match = re.fullmatch(r"(-?[0-9.]+)\s*(px|em|pt)?", width) if width else None
    if width and not match:
        raise MathConversionError(f"unsupported mspace width {width!r}")
    if not match:
        return ""  # MathML's default width is 0
    value = float(match.group(1))
    em = value / {"px": 16, "pt": 10, "em": 1, None: 1}[match.group(2)]
    if em < 0:
        raise MathConversionError("negative mspace width")
    if em == 0:
        return ""
    return r"\," if em < 0.2 else r"\:" if em < 0.3 else r"\;" if em < 0.6 else r"\quad"


def _children(el: ET.Element) -> list[ET.Element]:
    # Text between elements is never drawn (MathML Core renders text only inside token elements), so layout
    # whitespace there, NBSP included (F101: `&nbsp;` indentation in the source), is ignored. Any other text fails.
    for part in [el.text, *(child.tail for child in el)]:
        if part and part.strip(" \t\r\n" + _NBSP):
            raise MathConversionError(f"stray text inside <{_local(el.tag)}>")
    return list(el)


_OPENING_FENCES = {"(", "[", "{", "|", "‖", ""}
_CLOSING_FENCES = {")", "]", "}", "|", "‖", ""}


def _row(children: list[ET.Element]) -> str:
    parts: list[str] = []
    i = 0
    while i < len(children):
        child = children[i]
        nxt = children[i + 1 : i + 3]
        # ( mfrac without a bar ) → \binom (the only bar-less fraction the source uses)
        if (
            len(nxt) == 2
            and _local(child.tag) == "mo"
            and _text(child) == "("
            and _local(nxt[0].tag) == "mfrac"
            and nxt[0].get("linethickness") in {"0", "0px", "0em"}
            and _local(nxt[1].tag) == "mo"
            and _text(nxt[1]) == ")"
        ):
            top, bottom = _expect(nxt[0], 2)
            parts.append(rf"\binom{{{_convert(top)}}}{{{_convert(bottom)}}}")
            i += 3
            continue
        # [ mtable ] → \left[ matrix \right]
        if (
            len(nxt) == 2
            and _local(child.tag) == "mo"
            and _local(nxt[0].tag) == "mtable"
            and _local(nxt[1].tag) == "mo"
            and _text(child) in _OPENING_FENCES
            and _text(nxt[1]) in _CLOSING_FENCES
        ):
            parts.append(rf"\left{FENCES[_text(child)]}{_convert(nxt[0])}\right{FENCES[_text(nxt[1])]}")
            i += 3
            continue
        parts.append(_convert(child))
        i += 1
    return _join(parts)


def _expect(el: ET.Element, count: int) -> list[ET.Element]:
    kids = _children(el)
    if len(kids) != count:
        raise MathConversionError(f"<{_local(el.tag)}> needs {count} children, has {len(kids)}")
    return kids


def _script(el: ET.Element) -> str:
    """An over/under script. Here (only) an <mpadded> may carry voffset: the script's place is already fixed by its
    <mover>/<munder>, so the offset just nudges it (DU_A_2024-25_EN Q51, Δ over →). Anywhere else voffset could fake
    a superscript (x<mpadded voffset>2</mpadded> drawn as x2), so it fails."""
    if _local(el.tag) == "mpadded" and "voffset" in el.attrib:
        unknown = sorted(set(el.attrib) - ALLOWED_ATTRIBUTES["mpadded"] - {"voffset"})
        if unknown:
            raise MathConversionError(f"unsupported attribute {unknown[0]!r} on <mpadded>")
        return _row(_children(el))
    return _convert(el)


def _is_limit_function(base: ET.Element) -> bool:
    return _local(base.tag) in {"mi", "mo"} and _text(base) in LIMIT_FUNCTIONS


def _mover(el: ET.Element) -> str:
    base, over = _expect(el, 2)
    if _local(over.tag) == "mo" and _local(base.tag) != "mo" and _text(over) in OVER_ACCENTS:
        return f"{OVER_ACCENTS[_text(over)]}{{{_convert(base)}}}"
    return rf"\overset{{{_script(over)}}}{{{_convert(base)}}}"


def _munder(el: ET.Element) -> str:
    base, under = _expect(el, 2)
    base_tex = _convert(base)
    if _is_limit_function(base) or base_tex in BIG_OPERATORS:
        return f"{base_tex}_{{{_script(under)}}}"
    if _local(under.tag) == "mo" and _text(under) in UNDER_ACCENTS:
        return f"{UNDER_ACCENTS[_text(under)]}{{{base_tex}}}"
    return rf"\underset{{{_script(under)}}}{{{base_tex}}}"


def _munderover(el: ET.Element) -> str:
    base, under, over = _expect(el, 3)
    base_tex = _convert(base)
    if base_tex in BIG_OPERATORS or _is_limit_function(base):
        return f"{base_tex}_{{{_script(under)}}}^{{{_script(over)}}}"
    return rf"\overset{{{_script(over)}}}{{\underset{{{_script(under)}}}{{{base_tex}}}}}"


def _mfenced(el: ET.Element) -> str:
    open_, close = el.get("open", "("), el.get("close", ")")
    separators = [s for s in el.get("separators", ",") if not s.isspace()]
    if open_ not in FENCES or close not in FENCES:
        raise MathConversionError("unsupported mfenced delimiter")
    parts: list[str] = []
    for index, child in enumerate(_children(el)):
        if index and separators:
            parts.append(_symbols(separators[min(index - 1, len(separators) - 1)], "mfenced"))
        parts.append(_convert(child))
    return rf"\left{FENCES[open_]}{_join(parts)}\right{FENCES[close]}"


def _mtable(el: ET.Element) -> str:
    rows = []
    for tr in _children(el):
        _check_attributes(tr)
        if _local(tr.tag) != "mtr":
            raise MathConversionError(f"unsupported <{_local(tr.tag)}> in <mtable>")
        cells = []
        for td in _children(tr):
            _check_attributes(td)
            if _local(td.tag) != "mtd":
                raise MathConversionError(f"unsupported <{_local(td.tag)}> in <mtr>")
            cells.append(_row(_children(td)))
        rows.append(" & ".join(cells))
    return r"\begin{matrix}" + r" \\ ".join(rows) + r"\end{matrix}"


def _mmultiscripts(el: ET.Element) -> str:
    kids = _children(el)
    if not kids:
        raise MathConversionError("empty <mmultiscripts>")
    base, rest = kids[0], kids[1:]
    split = next((i for i, k in enumerate(rest) if _local(k.tag) == "mprescripts"), len(rest))
    post, pre = rest[:split], rest[split + 1 :]
    if len(post) % 2 or len(pre) % 2:
        raise MathConversionError("<mmultiscripts> scripts must come in sub/sup pairs")

    def scripts(pairs: list[ET.Element]) -> str:
        # each further sub/sup pair sits on an empty group after the previous one (side by side, as MathML draws it)
        out: list[str] = []
        for sub, sup in zip(pairs[::2], pairs[1::2], strict=True):
            sub_tex, sup_tex = _convert(sub), _convert(sup)
            out.append((f"_{{{sub_tex}}}" if sub_tex else "") + (f"^{{{sup_tex}}}" if sup_tex else ""))
        return "{}".join(piece for piece in out if piece)

    prefix = scripts(pre)
    return (("{}" + prefix) if prefix else "") + _group(_convert(base)) + scripts(post)


def _scripted(el: ET.Element, marks: str) -> str:
    kids = _expect(el, 1 + len(marks))
    base = _convert(kids[0])
    out = _group(base) if base else "{}"
    for mark, script in zip(marks, kids[1:], strict=True):
        script_tex = _convert(script)
        lone_mark = re.fullmatch(r"\^\{((?:\\prime)+|\\circ)\}", script_tex)
        if mark == "^" and lone_mark:
            script_tex = lone_mark.group(1)  # a prime as the whole superscript → x^{\prime}, not x^{^{\prime}}
        out += f"{mark}{{{script_tex}}}"
    return out


_ELEMENTS = {
    "mrow", "mstyle", "mpadded", "mtd", "semantics", "mi", "mn", "mo", "mtext", "mspace", "none", "msub", "msup",
    "msubsup", "mfrac", "msqrt", "mroot", "mover", "munder", "munderover", "mfenced", "mtable", "mmultiscripts",
}  # fmt: skip


def _convert(el: ET.Element) -> str:
    tag = _local(el.tag)
    if tag not in _ELEMENTS:
        raise MathConversionError(f"unsupported element <{tag}>")
    _check_attributes(el)
    if tag in {"mrow", "mstyle", "mpadded", "mtd"}:
        return _row(_children(el))
    if tag == "semantics":
        kids = _children(el)
        return _convert(kids[0]) if kids else ""
    if tag == "mi":
        return _identifier(el)
    if tag == "mn":
        return _symbols(_text(el), "mn")
    if tag == "mo":
        return _operator(el)
    if tag == "mtext":
        return _mtext(el)
    if tag == "mspace":
        return _space(el)
    if tag == "none":
        return ""
    if tag == "msub":
        return _scripted(el, "_")
    if tag == "msup":
        return _scripted(el, "^")
    if tag == "msubsup":
        return _scripted(el, "_^")
    if tag == "mfrac":
        if el.get("linethickness") not in {None, "1", "medium", "thin", "thick"}:
            raise MathConversionError("mfrac without a fraction bar (linethickness) is not supported")
        num, den = _expect(el, 2)
        return rf"\frac{{{_convert(num)}}}{{{_convert(den)}}}"
    if tag == "msqrt":
        return rf"\sqrt{{{_row(_children(el))}}}"
    if tag == "mroot":
        base, index = _expect(el, 2)
        index_tex = _convert(index)
        if "[" in index_tex or "]" in index_tex:
            raise MathConversionError("a bracket in an <mroot> index")  # would end LaTeX's [optional] argument early
        return rf"\sqrt[{index_tex}]{{{_convert(base)}}}"
    if tag == "mover":
        return _mover(el)
    if tag == "munder":
        return _munder(el)
    if tag == "munderover":
        return _munderover(el)
    if tag == "mfenced":
        return _mfenced(el)
    if tag == "mtable":
        return _mtable(el)
    if tag == "mmultiscripts":
        return _mmultiscripts(el)
    raise MathConversionError(f"unsupported element <{tag}>")


def latex_problems(latex: str) -> list[str]:
    """Sanity check of converter output: balanced groups and delimiters, and only commands the app renders."""
    problems = []
    depth, stack = 0, []
    for match in re.finditer(r"\\([A-Za-z]+)(?:\{([A-Za-z]+)\})?|\\.|[{}]", latex, re.S):
        piece = match.group(0)
        if piece == "{":
            depth += 1
        elif piece == "}":
            depth -= 1
            if depth < 0:
                problems.append("unbalanced '}'")
                depth = 0
        elif match.group(1):
            name = match.group(1)
            if name not in ALLOWED_COMMANDS:
                problems.append(f"command \\{name} is not in the renderer allow-list")
            elif name in {"begin", "end"}:
                env = match.group(2)
                if env not in ALLOWED_ENVIRONMENTS:
                    problems.append(f"environment {env!r} not allowed")
                elif name == "begin":
                    stack.append(("env", env))
                elif not stack or stack.pop() != ("env", env):
                    problems.append(f"\\end{{{env}}} without matching \\begin")
            elif name == "left":
                stack.append(("left", ""))
            elif name == "right" and (not stack or stack.pop() != ("left", "")):
                problems.append("\\right without matching \\left")
        elif piece == "\\\\" and ("env", "matrix") not in stack:
            problems.append("a row break (\\\\) outside a matrix")
        elif piece not in ALLOWED_ESCAPES:
            problems.append(f"escape {piece!r} not allowed")
    if depth:
        problems.append("unbalanced '{'")
    if stack:
        problems.append("unclosed \\left or \\begin")
    if (len(latex) - len(latex.rstrip("\\"))) % 2:
        problems.append("a lone '\\' at the end")
    problems.extend(_double_scripts(latex))
    return problems


_TOKEN = re.compile(r"\\[A-Za-z]+|\\.|\s+|.", re.S)


def _double_scripts(latex: str) -> list[str]:
    """Two superscripts (or subscripts) on one base, which the renderer rejects ("Double superscript")."""
    problems: list[str] = []
    seen: list[set[str]] = [set()]  # scripts already on the current base, per group depth
    expect_argument: list[bool] = [False]  # the next piece is a script's argument, not a new base
    script_group: list[bool] = []  # per open group: was it a script argument?
    for piece in _TOKEN.findall(latex):
        if piece.isspace():
            continue
        if piece in {"^", "_"}:
            if piece in seen[-1]:
                problems.append(f"double {'superscript' if piece == '^' else 'subscript'}")
            seen[-1].add(piece)
            expect_argument[-1] = True
            continue
        if piece == "'":
            if "^" in seen[-1]:
                problems.append("double superscript")
            seen[-1].add("'")
            continue
        is_argument = expect_argument[-1]
        expect_argument[-1] = False
        if not is_argument:
            seen[-1] = set()  # a new base atom
        if piece == "{":
            script_group.append(is_argument)
            seen.append(set())
            expect_argument.append(False)
        elif piece == "}" and script_group:
            script_group.pop()
            seen.pop()
            expect_argument.pop()
    return problems


def mathml_to_latex(mathml: str) -> str:
    """One `<math>` element → LaTeX. Raises MathConversionError with the reason."""
    return _to_latex(mathml)[0]


def _is_newline(el: ET.Element) -> bool:
    return _local(el.tag) == "mspace" and el.get("linebreak") == "newline"


def _parts(root: ET.Element) -> list[ET.Element]:
    """The formula's parts, without `<mspace linebreak="newline"/>` at either end (F101, D-083).

    Browsers ignore `linebreak` (not MathML Core) and such a break at the very start or end draws nothing anywhere,
    so it is dropped (DU_A_2020-21 Q21). A break between parts is kept by the source's author but drawn on one line by
    the browser: we can't tell which the paper meant (in JU_A_2017-18_S1 Q15 it is a matrix row of broken LaTeX), so
    it still fails (_space) and the field keeps its MathML.
    """
    kids = _children(root)
    while kids and _is_newline(kids[-1]) and set(kids[-1].attrib) == {"linebreak"}:
        kids.pop()
    while kids and _is_newline(kids[0]) and set(kids[0].attrib) == {"linebreak"}:
        kids.pop(0)
    return kids


def _to_latex(mathml: str) -> tuple[str, bool]:
    """LaTeX and whether the formula is display="block"."""
    if "<!" in mathml:
        raise MathConversionError("DOCTYPE, ENTITY, CDATA or a comment inside <math> is not accepted")
    # The source sometimes writes a bare `<` as an operator (`<mo><</mo>`), which is not XML; escape just that.
    mathml = re.sub(r"<mo>(<=?)</mo>", lambda m: "<mo>" + html.escape(m.group(1)) + "</mo>", mathml)
    source = _NAMED_ENTITY.sub(
        lambda m: m.group(0) if m.group(1) in _XML_ENTITIES or m.group(1) + ";" not in html5
        else "".join(f"&#{ord(ch)};" for ch in html5[m.group(1) + ";"]),
        mathml,
    )  # fmt: skip
    try:
        root = ET.fromstring(source)  # noqa: S314  # no DTD/entities possible: "<!" is rejected above
    except ET.ParseError as exc:
        raise MathConversionError(f"not well-formed XML ({exc})") from None
    if _local(root.tag) != "math":
        raise MathConversionError("the root element is not <math>")
    _check_attributes(root)
    display = root.get("display")
    if display not in {None, "inline", "block"}:
        raise MathConversionError(f"unsupported display {display!r}")
    latex = _trim(_row(_parts(root)))
    if not latex:
        raise MathConversionError("the formula is empty")
    problems = latex_problems(latex)
    if problems:
        raise MathConversionError("LaTeX sanity check failed: " + "; ".join(problems))
    return latex, display == "block"


_SPACING = {r"\ ", r"\,", r"\:", r"\;", r"\quad"}


def _trim(latex: str) -> str:
    r"""Drop spacing at both ends (a trailing NBSP gives `\ `), token by token so an escape is never cut in half."""
    tokens = _TOKEN.findall(latex)
    while tokens and (tokens[0].isspace() or tokens[0] in _SPACING):
        tokens.pop(0)
    while tokens and (tokens[-1].isspace() or tokens[-1] in _SPACING):
        tokens.pop()
    return "".join(tokens)


_TAG = re.compile(r"<(/?)([A-Za-z][\w:.-]*)\b[^<>]*?(/?)>")


def _close_left_open(mathml: str) -> str | None:
    """`mathml` with elements left open right before its final `</math>` closed there, as a browser's HTML parser
    closes them (F103, D-083: the human's answer; `…<mo>=</mo><mn>141</math>` in older pages). Every other tag must
    pair up exactly: a wrong or stray closing tag anywhere, or anything after `</math>`, returns None (not repaired).
    None too when nothing was left open."""
    tags = list(_TAG.finditer(mathml))
    if not tags or tags[-1].group(2).lower() != "math" or tags[-1].group(1) != "/" or mathml[tags[-1].end() :].strip():
        return None
    stack: list[str] = []
    for tag in tags[:-1]:
        closing, name, self_closing = tag.group(1) == "/", tag.group(2), tag.group(3) == "/"
        if self_closing:
            continue
        if not closing:
            stack.append(name)
        elif stack and stack[-1] == name:
            stack.pop()
        else:
            return None
    if not stack or stack[0].lower() != "math" or len(stack) == 1:
        return None
    end = tags[-1].start()
    return mathml[:end] + "".join(f"</{name}>" for name in reversed(stack[1:])) + mathml[end:]


def convert_math_in_html(field_html: str) -> MathResult:
    """Replace every `<math>` in a field's HTML by `<tex>` (or keep it as `<mathml>` on failure)."""
    result = MathResult(html=field_html)

    def replace(match: re.Match[str]) -> str:
        mathml = match.group(0)
        try:
            latex, display = _to_latex(mathml)
        except MathConversionError as exc:
            closed = _close_left_open(mathml) if "not well-formed" in str(exc) else None
            try:
                if closed is None:
                    raise exc
                latex, display = _to_latex(closed)
            except MathConversionError:
                result.failures.append(str(exc))
                return f"<mathml>{mathml}</mathml>"  # the source as it was, never the repaired copy
            result.repaired += 1
        result.converted += 1
        opening = "<tex display>" if display else "<tex>"
        return f"{opening}{html.escape(latex, quote=False)}</tex>"

    result.html = _MATH.sub(replace, field_html)
    if _MATH_LEFTOVER.search(_MATH.sub("", field_html)):
        result.failures.append("MathML that is not a complete <math>…</math> element (unclosed or prefixed)")
    return result
