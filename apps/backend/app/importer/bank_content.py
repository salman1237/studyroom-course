"""What the app draws of a bank question (F113, docs/Content_Pipeline.md §11): each text as the bundle's rich field,
clean HTML with `<tex>` maths. A text that can't be drawn as written gives None, and the question is kept back."""

import html
import re
from typing import TypedDict

from app.importer.html_clean import clean_html, visible_text
from app.importer.mathml import ALLOWED_COMMANDS, ALLOWED_ENVIRONMENTS, convert_math_in_html

_DOLLARS = re.compile(r"\$\$(?P<display>.+?)\$\$|\$(?P<inline>[^$]+)\$", re.DOTALL)
_UNDERLINED = re.compile(r"__(?=\S)([^_]+?)(?<=\S)__")
# "m^2", "10^{-5}", "H_2O", "log_{a}": a power or an index written with its sign
_LEADING = re.compile(r"(?:(?<=[\s(+=\u2192])|^)([\^_])\{([^{}^_]{1,6})\}")
_BOLD = re.compile(r"\*\*(?=\S)([^*]+?)(?<=\S)\*\*")
_RAISED = re.compile(r"(?<=[\w)\]\u00b0])\^(?:\{([^{}^_]{1,12})\}|([-+\u2212]?\d{1,3}|[A-Za-z]|[-+\u2212]))")
_NAMED = re.compile(r"(?<=[A-Z])_([A-Za-z])(?=[\dH])")  # S_N2, C_nH
_WORD_INDEX = re.compile(r"(?<=\bK)_([A-Za-z]{2})\b")  # K_sp, K_IP
_ISOTOPE = re.compile(r"(?<![\w)\]])\^(\d{1,3}|n)(?:_(\d{1,3}))?(?=[A-Z])")  # ^nC, ^1_1H, ^12C
_LOWERED = re.compile(
    r"(?<=[A-Za-z)\]\u0370-\u03ff\u222b\u2211>])_(?:\{([^{}^_]{1,12})\}|(\d{1,3})(?![\da-z])|([A-Za-z])(?![\w]))"
)
_NOT_BANGLA = re.compile(r"([\u0980-\u09ff\u0964\u200c\u200d]+)")
_PROSE = re.compile(r"[A-Za-z]{3,}")
_GROUPED_WORDS = re.compile(r"\{[^{}]*\}")
_COMMAND = re.compile(r"\\([A-Za-z]+)")
_ENVIRONMENT = re.compile(r"\\(?:begin|end)\s*\{([^}]*)\}")
_MARKUP = re.compile(r"(<(?:tex|svg)\b.*?</(?:tex|svg)>|<[^>]+>)", re.DOTALL)
_TEX = re.compile(r"<tex(?: display)?>(.*?)</tex>", re.DOTALL)
_MATHS = re.compile(r"<(tex|mathml)\b.*?</\1>", re.DOTALL)

# LaTeX that people wrote by hand uses more than our MathML converter does. Every one of these is drawn by the app's
# renderer (flutter_math_fork 0.7.4): checked by parsing the bank's own formulas with it.
WRITTEN_COMMANDS = ALLOWED_COMMANDS | frozenset({
    "Alpha", "Beta", "Big", "Bigg", "Delta", "Gamma", "Lambda", "Leftrightarrow", "Lim", "Longrightarrow",
    "Omega", "Phi", "Pi", "Psi", "Rightarrow", "Sigma", "Theta", "Xi", "alpha", "angle", "approx", "arccos",
    "arcsin", "arctan", "ast", "bar", "because", "begin", "beta", "big", "bigg", "binom", "boldsymbol", "bot",
    "bullet", "cap", "cdot", "cdots", "chi", "circ", "colon", "cong", "cos", "cosec", "cosh", "cot", "csc",
    "cup", "ddot", "ddots", "deg", "degree", "delta", "det", "dfrac", "displaystyle", "div", "dot", "dots",
    "downarrow", "ell", "emptyset", "end", "epsilon", "equiv", "eta", "exists", "exp", "forall", "frac",
    "gamma", "ge", "geq", "gg", "gt", "hat", "hbar", "hline", "hspace", "iff", "imath", "in", "infty", "int",
    "iota", "jmath", "kappa", "lambda", "land", "langle", "ldots", "le", "left", "leftarrow", "leftrightarrow",
    "leftrightharpoons", "leq", "lfloor", "lim", "limits", "ll", "ln", "log", "longrightarrow", "lor", "lt",
    "mathbb", "mathbf", "mathcal", "mathit", "mathrm", "mathsf", "max", "mid", "min", "mp", "mu", "nabla", "ne",
    "neg", "neq", "ni", "not", "notin", "nu", "oint", "omega", "operatorname", "oplus", "overline",
    "overrightarrow", "overset", "parallel", "partial", "perp", "phi", "pi", "pm", "prime", "prod", "propto",
    "psi", "qquad", "quad", "rangle", "rfloor", "rho", "right", "rightarrow", "rightleftharpoons", "rm", "sec",
    "sigma", "sim", "simeq", "sin", "sinh", "sqrt", "stackrel", "star", "subset", "subseteq", "sum", "supset",
    "supseteq", "tan", "tanh", "tau", "text", "textbf", "textit", "tfrac", "therefore", "theta", "tilde",
    "times", "to", "triangle", "underline", "underset", "uparrow", "upsilon", "varepsilon", "varnothing",
    "varphi", "vartheta", "vdots", "vec", "vee", "wedge", "widehat", "xi", "xrightarrow", "zeta",
})  # fmt: skip
WRITTEN_ENVIRONMENTS = ALLOWED_ENVIRONMENTS | {
    "matrix", "bmatrix", "pmatrix", "vmatrix", "Bmatrix", "Vmatrix", "array", "cases", "aligned", "gathered",
}  # fmt: skip


class Rich(TypedDict):
    html: str
    latex_ok: bool


def _tidy(latex: str) -> str:
    """The same formula in the renderer's own words: it has no `cosec` or `Lim` operator and reads `%` as a comment."""
    latex = re.sub(r"\\operatorname\s*\{(cosec|Lim)\}", r"\\mathrm{\1}", latex.strip())
    latex = re.sub(r"(?<!\\)%", r"\\%", latex)
    return latex[:-1].rstrip() if re.search(r"(?<!\\)\\$", latex) else latex


def _drawable(latex: str) -> bool:
    plain = latex.replace("\\{", "").replace("\\}", "")
    return (
        bool(latex)
        and not re.search(r"[_^]\s*\\rm\b", latex)
        and plain.count("{") == plain.count("}")
        and all(name in WRITTEN_COMMANDS for name in _COMMAND.findall(latex))
        and all(name in WRITTEN_ENVIRONMENTS for name in _ENVIRONMENT.findall(latex))
        and latex.count("\\left") - latex.count("\\leftarrow") - latex.count("\\leftrightarrow")
        == latex.count("\\right") - latex.count("\\rightarrow") - latex.count("\\rightleftharpoons")
    )


# A formula whose layout the source itself broke: "10^{-} 5", "log_{1} 0", a sentence set as one formula.
_BROKEN = re.compile(r"\^\s*(?:\{\s*[-\u2212]\s*\}|[-\u2212])\s*\d|_\s*(?:\{1\}|1)\s*0")
_NAMED_WORDS = re.compile(r"\\(?:text|mathrm|operatorname|mbox|textbf|textit|mathbf)\s*\{[^{}]*\}")
_SENTENCE = re.compile(r"[A-Za-z]{12,}")


def misprinted(rich: Rich | None) -> bool:
    """Whether a formula in it is broken in the source, so a student would read something else than was printed."""
    for tex in _TEX.findall(rich["html"] if rich else ""):
        latex = html.unescape(tex)
        if _BROKEN.search(latex):
            return True
        letters = re.sub(r"\\[ ,;:!]|\s|~", "", _COMMAND.sub(";", _NAMED_WORDS.sub(";", latex)))
        if _SENTENCE.search(letters):
            return True
    return False


def from_text(text: str) -> Rich | None:
    """Plain words with `$...$` maths and `__underlined__` words. None when a formula can't be drawn."""
    parts: list[str] = []
    end = 0
    for match in _DOLLARS.finditer(text):
        latex = _tidy(match["display"] or match["inline"])
        if not _drawable(latex):
            return None
        words = _written(text[end : match.start()])
        if words is None:
            return None
        parts += [words, f"<tex>{html.escape(latex, quote=False)}</tex>"]
        end = match.end()
    rest = text[end:]
    words = None if "$" in rest else _written(rest)
    return None if words is None else {"html": "".join([*parts, words]), "latex_ok": True}


def _written(text: str) -> str | None:
    """The words between the dollar signs. LaTeX that was left without them is drawn too when it stands on its own or
    among Bangla words, where its ends are clear; among English prose they aren't, and that gives None."""
    if not _COMMAND.search(text):
        return _words(text)
    parts = []
    for piece in _NOT_BANGLA.split(text):
        if not _COMMAND.search(piece):
            parts.append(_words(piece))
            continue
        latex = _for_latex(piece.strip())
        if _PROSE.search(_GROUPED_WORDS.sub("", _COMMAND.sub("", latex))) or not _drawable(latex):
            return None
        lead, tail = piece[: len(piece) - len(piece.lstrip())], piece[len(piece.rstrip()) :]
        parts.append(f"{lead}<tex>{html.escape(latex, quote=False)}</tex>{tail}")
    return "".join(parts)


def _for_latex(text: str) -> str:
    return text.replace("\u2212", "-").replace("\u00d7", "\\times ").replace("\u00b0", "^{\\circ}")


def _words(text: str) -> str:
    escaped = html.escape(text, quote=False).replace("\r\n", "\n").replace("\n", "<br>")
    escaped = _UNDERLINED.sub(r"<u>\1</u>", escaped)
    return _scripts(escaped)


def _scripts(words: str) -> str:
    """Powers and indices written with their signs, raised and lowered; [words] is escaped text without tags."""
    words = _BOLD.sub(r"<b>\1</b>", words)
    words = _LEADING.sub(lambda m: f"<sup>{m[2]}</sup>" if m[1] == "^" else f"<sub>{m[2]}</sub>", words)
    words = _WORD_INDEX.sub(r"<sub>\1</sub>", _NAMED.sub(r"<sub>\1</sub>", words))
    words = _ISOTOPE.sub(lambda m: f"<sup>{m[1]}</sup>" + (f"<sub>{m[2]}</sub>" if m[2] else ""), words)
    raised = _RAISED.sub(lambda m: f"<sup>{m[1] or m[2]}</sup>", words)
    return _LOWERED.sub(lambda m: f"<sub>{m[1] or m[2] or m[3]}</sub>", raised)


def from_html(source: str) -> Rich | None:
    """An exam page's own HTML, converted and cleaned as a paper's is. None when a student would read
    anything else."""
    maths = convert_math_in_html(source)
    if not maths.latex_ok:
        return None
    cleaned = clean_html(maths.html)
    # `<math>` in the source, `<tex>` in the result: the words around the maths must be the same
    before = visible_text(re.sub(r"<math\b.*?</math>", "", source, flags=re.DOTALL))
    if cleaned.lossy or before != visible_text(_MATHS.sub("", cleaned.html)):
        return None
    pieces = _MARKUP.split(cleaned.html)  # words at the even places, maths, drawings and tags at the odd ones
    if any(_COMMAND.search(words) for words in pieces[::2]):
        return None
    pieces[::2] = [_scripts(words) for words in pieces[::2]]
    return {"html": "".join(pieces), "latex_ok": True}
