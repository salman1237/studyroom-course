# ruff: noqa: RUF001  (maths symbols on purpose)
"""F013: MathML → LaTeX wrapped as <tex>; on failure the original MathML is kept and latex_ok is false. No network."""

import html
import json
import re
from pathlib import Path

import pytest

from app.importer.mathml import (
    ALLOWED_COMMANDS,
    MathConversionError,
    convert_math_in_html,
    latex_problems,
    mathml_to_latex,
)
from app.importer.paths import content_dir

GOLDEN = content_dir() / "fixtures" / "mathml"
GOLDEN_CASES = sorted(GOLDEN.glob("*.xml"))
DU_A_EN = content_dir() / "fixtures" / "publications" / "DU_A_2025-26_EN.offline.html"
NS = 'xmlns="http://www.w3.org/1998/Math/MathML"'


def m(body: str, attrs: str = "") -> str:
    return f"<math {NS}{attrs}>{body}</math>"


# --- golden cases (real formulas from the question bank) ----------------------------------------------------------


def test_there_are_golden_cases() -> None:
    assert len(GOLDEN_CASES) >= 22


@pytest.mark.parametrize("case", GOLDEN_CASES, ids=[c.stem for c in GOLDEN_CASES])
def test_golden_case(case: Path) -> None:
    mathml = case.read_text(encoding="utf-8").strip()
    fail = case.with_suffix(".fail")
    if fail.exists():  # a real formula that must NOT convert; .fail holds the expected reason
        with pytest.raises(MathConversionError, match=re.escape(fail.read_text(encoding="utf-8").strip())):
            mathml_to_latex(mathml)
        return
    expected = case.with_suffix(".tex").read_text(encoding="utf-8").strip()
    latex = mathml_to_latex(mathml)
    assert latex == expected
    assert latex_problems(latex) == []


def test_every_golden_case_has_one_expectation() -> None:
    for case in GOLDEN_CASES:
        assert case.with_suffix(".tex").exists() != case.with_suffix(".fail").exists(), case.name


# --- the whole recorded set ---------------------------------------------------------------------------------------


def exam_fields(path: Path) -> list[str]:
    page = path.read_text(encoding="utf-8")
    start = page.index("const EXAM = ") + len("const EXAM = ")
    exam, _ = json.JSONDecoder().raw_decode(page, start)
    return [f for q in exam["questions"] for f in [q["q_html"], q["explanation"] or "", *q["options"].values()]]


def test_every_formula_in_the_english_fixture_converts() -> None:
    fields = exam_fields(DU_A_EN)
    formulas = sum(len(re.findall(r"<math\b", f)) for f in fields)
    assert formulas == 295  # Content_Pipeline §5: the fixture's MathML count
    converted = 0
    for field in fields:
        result = convert_math_in_html(field)
        assert result.latex_ok, result.failures
        assert "<math" not in result.html
        converted += result.converted
        for tex in re.findall(r"<tex>(.*?)</tex>", result.html, re.S):
            assert latex_problems(html.unescape(tex)) == []
    assert converted == formulas


def test_text_outside_maths_is_untouched() -> None:
    for field in exam_fields(DU_A_EN):
        result = convert_math_in_html(field)
        outside_before = re.sub(r"<math\b.*?</math\s*>", "\x00", field, flags=re.S)
        outside_after = re.sub(r"<tex>.*?</tex>", "\x00", result.html, flags=re.S)
        assert outside_after == outside_before  # Rule A1


# --- HTML wrapping ------------------------------------------------------------------------------------------------


def test_field_html_gets_tex_elements() -> None:
    result = convert_math_in_html(f"Force {m('<mi>F</mi><mo>=</mo><mi>m</mi><mi>a</mi>')} holds.")
    assert result.html == "Force <tex>F=ma</tex> holds."
    assert result.latex_ok
    assert result.converted == 1


def test_display_is_read_from_the_attribute_not_the_text() -> None:
    result = convert_math_in_html(f"<math {NS} alttext='a>b' display='block'><mi>x</mi></math>")
    assert result.html == "<tex display>x</tex>"  # nit #12


@pytest.mark.parametrize(
    "field",
    [
        "a <math><mi>x</mi> b",  # unclosed
        '<m:math xmlns:m="http://www.w3.org/1998/Math/MathML"><m:mi>x</m:mi></m:math>',  # prefixed
        "a </math> b",  # stray end tag
        f"<MATH {NS}><mi>x</mi></MATH> <math><mi>y</mi>",
    ],
)
def test_mathml_that_is_not_a_complete_element_fails(field: str) -> None:
    result = convert_math_in_html(field)  # review F013 #4: never raw MathML with latex_ok true
    assert not result.latex_ok
    assert any("not a complete <math>" in f for f in result.failures)


def test_nested_math_fails() -> None:
    nested = m("<mi>x</mi><math><mi>y</mi></math>")
    with pytest.raises(MathConversionError, match="unsupported element <math>"):
        mathml_to_latex(nested)
    assert not convert_math_in_html(nested).latex_ok


def test_display_block_becomes_tex_display() -> None:
    result = convert_math_in_html(m("<mi>x</mi>", ' display="block"'))
    assert result.html == "<tex display>x</tex>"


def test_latex_is_html_escaped_inside_tex() -> None:
    result = convert_math_in_html(m("<mi>x</mi><mo>&lt;</mo><mn>1</mn><mo>&amp;</mo>"))
    assert result.html == r"<tex>x&lt;1\&amp;</tex>"
    assert html.unescape(re.findall(r"<tex>(.*)</tex>", result.html)[0]) == r"x<1\&"


def test_field_without_maths_is_unchanged() -> None:
    text = "সাধারণ জ্ঞান &amp; <b>bold</b>"
    result = convert_math_in_html(text)
    assert result.html == text
    assert result.latex_ok
    assert result.converted == 0


# --- failures keep the MathML and set latex_ok = false ------------------------------------------------------------


def test_unsupported_element_keeps_original_mathml() -> None:
    bad = m("<menclose notation='box'><mi>x</mi></menclose>")
    good = m("<mi>y</mi>")
    result = convert_math_in_html(f"{bad} and {good}")
    assert not result.latex_ok
    assert result.html == f"<mathml>{bad}</mathml> and <tex>y</tex>"
    assert result.converted == 1
    assert result.failures == ["unsupported element <menclose>"]


@pytest.mark.parametrize(
    ("mathml", "reason"),
    [
        (m("<mo>⊕</mo>"), "U+2295"),
        (m("<mi mathvariant='fraktur'>g</mi>"), "mathvariant"),
        (m("<mi>Ж</mi>"), "U+0416"),
        (m("<mtext>a\\b</mtext>"), "U+005C"),
        (m("<mfrac><mn>1</mn></mfrac>"), "needs 2 children"),
        (m("<mfrac linethickness='0'><mn>1</mn><mn>2</mn></mfrac>"), "fraction bar"),
        (m("<mspace width='-1em'/>"), "negative"),
        (m("<mrow>stray<mi>x</mi></mrow>"), "stray text"),
        (m("<mi>x</mi"), "well-formed"),
        ("<!DOCTYPE math><math><mi>x</mi></math>", "DOCTYPE"),
        (m(""), "empty"),
        ("<mrow><mi>x</mi></mrow>", "root element"),
        (m("<mfenced open='⟨'><mi>x</mi></mfenced>"), "delimiter"),
        (m("<mtable><mlabeledtr><mtd><mn>1</mn></mtd></mlabeledtr></mtable>"), "mlabeledtr"),
        # a token with child elements would lose them (review F013 #1)
        (m("<mtext>m<sup>2</sup></mtext>"), "element <sup> inside <mtext>"),
        (m("<mn>12<mspace/>34</mn>"), "element <mspace> inside <mn>"),
        (m("<mi>x<mglyph src='a.png'/></mi>"), "element <mglyph> inside <mi>"),
        (m("<mo>+<b>-</b></mo>"), "element <b> inside <mo>"),
        # a bracket would end \sqrt's [index] early (#2)
        (m("<mroot><mi>x</mi><mrow><mo>[</mo><mi>n</mi><mo>]</mo></mrow></mroot>"), "bracket"),
        (m("<mroot><mi>x</mi><mo>]</mo></mroot>"), "bracket"),
        # two scripts of one kind on one base: the renderer rejects them (#5)
        (m("<msup><mi>x</mi><mn>2</mn></msup><mo>′</mo>"), "double superscript"),
        (m("<msup><mi>x</mi><mn>2</mn></msup><mo>°</mo>"), "double superscript"),
        # styles and attributes that are not handled fail instead of being dropped (#6, #7)
        (m("<mstyle mathvariant='bold'><mi>F</mi></mstyle>"), "mathvariant"),
        (m("<mi mathvariant='bold'>π</mi>"), "mathvariant"),
        (m("<mi mathvariant='fraktur'>α</mi>"), "mathvariant"),
        (m("<mi mathvariant='bold'>AB</mi>"), "mathvariant"),
        (m("<mi mathvariant='double-struck'>RR</mi>"), "mathvariant"),
        (m("<mn mathvariant='bold'>2</mn>"), "mathvariant"),
        (m("<mtext mathvariant='bold'>N</mtext>"), "mathvariant"),
        (m("<mtable><mtr><mtd columnspan='2'><mn>1</mn></mtd></mtr></mtable>"), "columnspan"),
        (m("<mtable><mtr><mtd rowspan='2'><mn>1</mn></mtd></mtr></mtable>"), "rowspan"),
        (m("<mi>x</mi><mspace linebreak='newline'/><mi>y</mi>"), "linebreak"),
        # only a break at either end of the formula is dropped (F101); any other break fails
        (m("<mfrac><mrow><mi>x</mi><mspace linebreak='newline'/><mi>y</mi></mrow><mn>2</mn></mfrac>"), "linebreak"),
        (m("<msub><mi>x</mi><mrow><mn>1</mn><mspace linebreak='newline'/></mrow></msub>"), "linebreak"),
        (m("<mi>x</mi><mspace linebreak='goodbreak'/><mi>y</mi>"), "linebreak"),
        (m("<mrow><mi>x</mi><mspace linebreak='newline'/><mi>y</mi></mrow><mi>z</mi>"), "linebreak"),
        (m("<mrow>\u00a0x<mi>y</mi></mrow>"), "stray text"),  # NBSP layout is ignored, other text still fails
        (m("<mi>x</mi><mpadded voffset='-0.5em'><mn>2</mn></mpadded>"), "voffset"),  # a faked script (re-review #1)
        (m("<mover><mi>x</mi><mpadded voffset='1em' mathcolor='red'><mi>y</mi></mpadded></mover>"), "mathcolor"),
        (m("<mi style='color:red'>x</mi>"), "style"),
        (m("<mi>x</mi>", " display='weird'"), "display"),
        # text the renderer can't draw faithfully (content review F013 #1, review #9)
        (m("<mtext>পীড়ন</mtext>"), "Bangla word"),
        (m("<mi>যোজনী</mi>"), "Bangla word"),
        (m("<mtext>\u09bf</mtext>"), "Bangla word"),  # a lone vowel sign
        (m("<mtext>a--b</mtext>"), "ligature"),
        (m("<mtext>''x''</mtext>"), "ligature"),
        (m('<mtext>"y"</mtext>'), "U+0022"),
        (m("<mtext>|z|</mtext>"), "U+007C"),
        (m("<mtext>&lt;w&gt;</mtext>"), "U+003C"),
    ],
)
def test_conversion_failures_have_a_reason(mathml: str, reason: str) -> None:
    with pytest.raises(MathConversionError, match=re.escape(reason)):
        mathml_to_latex(mathml)
    if mathml.startswith("<math"):  # as a whole element inside a field: kept as MathML, latex_ok false
        result = convert_math_in_html(mathml)
        assert result.html == f"<mathml>{mathml}</mathml>"
        assert not result.latex_ok


# --- conversion details -------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("body", "latex"),
    [
        ("<mi>x</mi><mo>×</mo><mi>y</mi>", r"x\times y"),  # a command never runs into the next letter
        ("<mi>sin</mi><mi>x</mi>", r"\sin x"),
        ("<mi>ABC</mi>", r"\mathrm{ABC}"),
        ("<mi mathvariant='normal'>C</mi>", r"\mathrm{C}"),
        ("<mi mathvariant='bold'>v</mi>", r"\mathbf{v}"),
        ("<mi>θ</mi><mo>=</mo><mn>30</mn><mo>°</mo>", r"\theta=30^{\circ}"),
        ("<mi>&pi;</mi><mo>&nbsp;</mo><mi>r</mi>", r"\pi\ r"),  # HTML named entities inside maths
        ("<mroot><mi>x</mi><mn>3</mn></mroot>", r"\sqrt[3]{x}"),
        ("<munderover><mo>∑</mo><mrow><mi>i</mi><mo>=</mo><mn>1</mn></mrow><mi>n</mi></munderover>", r"\sum_{i=1}^{n}"),
        ("<munder><mi>x</mi><mo>⏟</mo></munder>", r"\underbrace{x}"),
        ("<mover><mi>x</mi><mo>¯</mo></mover>", r"\overline{x}"),
        ("<mover><mi>x</mi><mn>2</mn></mover>", r"\overset{2}{x}"),
        ("<mfenced><mi>a</mi><mi>b</mi></mfenced>", r"\left(a,b\right)"),
        ("<mtext>CO{2}</mtext>", r"\text{CO\{2\}}"),
        ("<mtext>ও</mtext>", r"\text{ও}"),  # a lone Bangla letter renders (no shaping needed)
        ("<msub><mrow><mi>a</mi><mi>b</mi></mrow><mn>2</mn></msub>", r"{ab}_{2}"),
        ("<msup><mtext>Li</mtext><mrow><mn>2</mn><mo>+</mo></mrow></msup>", r"\text{Li}^{2+}"),
        ("<mi>ℝ</mi>", r"\mathbb{R}"),
        ("<mi>a</mi><mspace width='1em'/><mi>b</mi>", r"a\quad b"),
        ("<mi>a</mi><mspace/><mi>b</mi>", "ab"),  # MathML's default mspace width is 0 (nit #13)
        ("<mi>a</mi><mspace width='0'/><mi>b</mi>", "ab"),
        # a trailing NBSP or space never leaves a lone backslash (#3)
        ("<mi>x</mi><mo>&#160;</mo>", "x"),
        ("<mi>x</mi><mtext>&#160;</mtext>", "x"),
        ("<mo>&#160;</mo><mi>x</mi><mspace width='1em'/>", "x"),
        ("<mi>x</mi><mo>&#160;</mo><mi>y</mi>", r"x\ y"),  # kept between symbols
        # primes and degrees: one superscript (#5, content review)
        ("<mi>f</mi><mo>′′</mo>", r"f^{\prime\prime}"),
        ("<mi>f</mi><mo>′</mo><mo>(</mo><mi>x</mi><mo>)</mo>", r"f^{\prime}(x)"),
        ("<msup><mi>λ</mi><mo>′</mo></msup>", r"\lambda^{\prime}"),
        ("<msup><mi>E</mi><mo>°</mo></msup>", r"E^{\circ}"),
        ("<msup><mi>f</mi><mo>″</mo></msup>", r"f^{\prime\prime}"),  # re-review #3
        # an over/under script may be nudged by voffset (DU_A_2024-25_EN Q51)
        (
            "<mover><mo>→</mo><mpadded width='+0.833em' voffset='-.2em'><mi>Δ</mi><mspace depth='.25em'/></mpadded>"
            "</mover>",
            r"\overset{\Delta}{\rightarrow}",
        ),
        # a non-token base under/over (re-review #2)
        ("<munder><mrow><mi>a</mi><mo>+</mo><mi>b</mi></mrow><mo>⏟</mo></munder>", r"\underbrace{a+b}"),
        ("<munder><mrow><mi>a</mi><mi>b</mi></mrow><mi>n</mi></munder>", r"\underset{n}{ab}"),
        ("<munder><msub><mi>x</mi><mn>1</mn></msub><mi>n</mi></munder>", r"\underset{n}{x_{1}}"),
        ("<munderover><mrow><mi>a</mi></mrow><mn>0</mn><mn>1</mn></munderover>", r"\overset{1}{\underset{0}{a}}"),
        ("<munder><mi>lim</mi><mi>n</mi></munder>", r"\lim_{n}"),
        # several script pairs sit side by side (#5)
        ("<mmultiscripts><mi>X</mi><mi>a</mi><mi>b</mi><mi>c</mi><mi>d</mi></mmultiscripts>", r"X_{a}^{b}{}_{c}^{d}"),
        (
            "<mmultiscripts><mi>X</mi><mprescripts/><mi>a</mi><mi>b</mi><mi>c</mi><mi>d</mi></mmultiscripts>",
            r"{}_{a}^{b}{}_{c}^{d}X",
        ),
        # the glyph as published: ε, φ (the curly forms) are \varepsilon, \varphi (#8)
        ("<mi>ε</mi><mi>ϵ</mi><mi>φ</mi><mi>ϕ</mi>", r"\varepsilon\epsilon\varphi\phi"),
        ("<mo>mod</mo>", r"\mathrm{mod}"),  # nit #16
        ("<mi>a</mi><mo>&InvisibleTimes;</mo><mi>b</mi>", "ab"),  # nit #18, HTML5 entity
        ("<mi>sin</mi><mo>\u2061</mo><mi>x</mi>", r"\sin x"),
        # only an opening fence opens a matrix (nit #14)
        (
            "<mo>(</mo><mi>a</mi><mo>)</mo><mtable><mtr><mtd><mn>1</mn></mtd></mtr></mtable><mo>(</mo>",
            r"(a)\begin{matrix}1\end{matrix}(",
        ),
        ("<mo stretchy='false' fence='true' form='prefix'>(</mo><mi>x</mi><mo>)</mo>", "(x)"),
    ],
)
def test_conversion(body: str, latex: str) -> None:
    assert mathml_to_latex(m(body)) == latex


# --- the LaTeX sanity check ---------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("latex", "problem"),
    [
        (r"\frac{a}{b", "unbalanced '{'"),
        (r"a}", "unbalanced '}'"),
        (r"\href{x}", r"\href"),
        (r"\left(x", "unclosed"),
        (r"x\right)", r"\right without"),
        (r"\begin{array}x\end{array}", "environment"),
        (r"\begin{matrix}x", "unclosed"),
        (r"a\@b", "escape"),
        ("x\\", "lone"),
        (r"x\\y", "row break"),
        (r"x\\", "row break"),
        (r"x^{2}^{3}", "double superscript"),
        (r"x^2^3", "double superscript"),
        (r"x^{2}'", "double superscript"),
        (r"x_{1}_{2}", "double subscript"),
        (r"x^\prime^{2}", "double superscript"),
    ],
)
def test_latex_problems_are_found(latex: str, problem: str) -> None:
    assert any(problem in p for p in latex_problems(latex))


@pytest.mark.parametrize(
    "latex",
    [
        r"x^{2}_{1}", r"x_{1}^{2}", r"x'^{2}", r"x''", r"{x^{2}}^{3}", r"x^{2}{}^{3}", r"\frac{a^{2}}{b}^{2}",
        r"\left(x\right)^{2}", r"\begin{matrix}a^{1} & a^{2}\end{matrix}", r"{}_{a}^{b}{}_{c}^{d}X",
    ],
)  # fmt: skip
def test_latex_problems_accepts_valid_scripts(latex: str) -> None:
    problems = latex_problems(latex)
    assert [p for p in problems if "double" in p] == []


def test_allow_list_has_no_dangerous_commands() -> None:
    assert not ALLOWED_COMMANDS & {"href", "url", "includegraphics", "def", "newcommand", "input", "html"}


# --- F101: end-of-formula line breaks and layout spaces from the refused papers -------------------------------------


@pytest.mark.parametrize(
    "body",
    [
        "<mi>x</mi><mspace linebreak='newline'/>",
        "<mspace linebreak='newline'/><mi>x</mi>",
        "<mi>x</mi><mspace linebreak='newline'/><mspace linebreak='newline'/>",
    ],
)
def test_a_line_break_at_either_end_draws_nothing(body: str) -> None:
    assert convert_math_in_html(m(body)).html == "<tex>x</tex>"


def test_a_break_at_the_end_with_a_width_still_fails() -> None:
    with pytest.raises(MathConversionError, match="linebreak"):
        mathml_to_latex(m("<mi>x</mi><mspace linebreak='newline' width='1em'/>"))


def test_a_break_at_the_end_inside_the_only_row_still_fails() -> None:
    # only a direct child of <math> at either end is dropped; nothing is looked for deeper
    with pytest.raises(MathConversionError, match="linebreak"):
        mathml_to_latex(m("<mrow><mi>x</mi><mspace linebreak='newline'/></mrow>"))


def test_a_formula_that_is_only_a_line_break_is_empty() -> None:
    with pytest.raises(MathConversionError, match="empty"):
        mathml_to_latex(m("<mspace linebreak='newline'/>"))


def test_nbsp_layout_between_elements_is_ignored() -> None:
    assert mathml_to_latex(m("\u00a0<mi>x</mi> \u00a0<mo>+</mo>\u00a0 <mn>1</mn>\u00a0")) == "x+1"


# --- F103: an element left open right before </math> is closed there, as browsers do (D-083) ----------------------


def test_the_recorded_unclosed_formula_is_closed_like_a_browser() -> None:
    mathml = (GOLDEN / "22_unclosed_number.xml").read_text(encoding="utf-8").strip()
    result = convert_math_in_html(mathml)
    assert result.latex_ok
    assert result.repaired == 1
    assert result.html.endswith(r"=15\times16=240</tex>")


@pytest.mark.parametrize(
    ("body", "latex"),
    [
        ("<mi>x</mi><mo>=</mo><mn>141", "x=141"),
        ("<mrow><mi>a</mi><mo>+</mo><mi>b", "a+b"),  # two left open: closed innermost first
        ("<msub><mi>O</mi><mn>2", "O_{2}"),
    ],
)
def test_elements_left_open_at_the_end_are_closed(body: str, latex: str) -> None:
    result = convert_math_in_html(f"<math {NS}>{body}</math>")
    assert (result.html, result.latex_ok, result.repaired) == (f"<tex>{latex}</tex>", True, 1)


@pytest.mark.parametrize(
    "mathml",
    [
        f"<math {NS}><mi>x</mn><mo>=</mo><mn>1</mn></math>",  # a wrong closing tag inside: not just left open
        f"<math {NS}><mrow><mi>x</mi></msub><mn>1</math>",
        f"<math {NS}><mn>1</mn></mrow></math>",  # a stray closing tag
        f"<math {NS}><mn>1&</mn></math>",  # broken for another reason
    ],
)
def test_other_broken_maths_is_still_refused(mathml: str) -> None:
    result = convert_math_in_html(mathml)
    assert not result.latex_ok
    assert result.repaired == 0
    assert result.html == f"<mathml>{mathml}</mathml>"


def test_well_formed_maths_is_never_counted_as_repaired() -> None:
    assert convert_math_in_html(m("<mi>x</mi>")).repaired == 0


@pytest.mark.parametrize(
    ("body", "html"),
    [
        ("<mspace width='1em'/><mn>1", "<tex>1</tex>"),  # a self-closing element before the open one
        ("<mo><</mo><mn>1", "<tex>&lt;1</tex>"),  # the source's bare < operator, then an open number
    ],
)
def test_closing_left_open_elements_edge_cases_that_convert(body: str, html: str) -> None:
    result = convert_math_in_html(f"<math {NS}>{body}</math>")
    assert (result.html, result.repaired) == (html, 1)


@pytest.mark.parametrize(
    "mathml",
    [
        f"<math {NS}><!-- c --><mn>1</math>",  # comments are never accepted
        f"<math {NS}><math><mn>1</math>",  # nested math
        f"<math {NS}><mi title='a>b'>x</math>",  # an attribute value holding >
        f"<math {NS}><mi title='</math>'>x</math>",  # </math> inside an attribute value
        f"<math {NS}><mn>1<mi>x</mi></math>",  # the open token holds an element
        f"<math {NS}><mtext><b>x</math>",  # HTML inside a token (a browser would not close at </math> here)
    ],
)
def test_closing_left_open_elements_refuses_what_a_browser_reads_differently(mathml: str) -> None:
    result = convert_math_in_html(mathml)
    assert (result.latex_ok, result.repaired) == (False, 0)
    assert "<tex" not in result.html  # nothing converted: the source MathML is kept as it is
