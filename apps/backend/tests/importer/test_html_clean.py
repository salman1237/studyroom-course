"""F014: field HTML is reduced to the bundle subset (Content_Pipeline §3); text is never changed, and any removal
that could change what a student sees is flagged lossy (the bundle builder then refuses the set). No network.

Text fidelity is checked with an oracle independent of the cleaner's parser: strip tags with a regex, unescape."""

import html as html_lib
import re

import pytest

from app.importer import html_clean
from app.importer.html_clean import clean_html

SVG = 'xmlns="http://www.w3.org/2000/svg"'


def visible_text(markup: str) -> str:
    """What a reader sees, by a regex tag strip (not html.parser): an independent oracle."""
    markup = re.sub(r"<(script|style|template)\b.*?</\1\s*>", "", markup, flags=re.S | re.I)
    markup = re.sub(r"<!--.*?-->", "", markup, flags=re.S)
    # an HTML tag starts '<' + letter, / ! or ?, and its quoted attribute values may hold '<' or '>'
    return html_lib.unescape(re.sub(r"""<[A-Za-z/!?](?:"[^"]*"|'[^']*'|[^<>"'])*>""", "", markup))


@pytest.mark.parametrize(
    ("markup", "seen"),
    [
        ("a < b and c > d", "a < b and c > d"),  # re-review F014 should-fix 1: no tag starts at '< '
        ("<3 hearts>", "<3 hearts>"),
        ("<b>x</b> &amp; <!-- c --><i>y</i>", "x & y"),
        ("<style>p{}</style>z", "z"),
        ('<img alt="a<b>c">d', "d"),
    ],
)
def test_the_module_oracle_strips_only_what_html_reads_as_tags(markup: str, seen: str) -> None:
    assert html_clean.visible_text(markup) == seen == visible_text(markup)


@pytest.mark.parametrize(
    "markup",
    [
        "plain text",
        "<strong>Mg</strong> and <em>x</em>, H<sub>2</sub>O, x<sup>2</sup><br>next",
        "<p>a</p><ul><li>one</li></ul><ol><li>two</li></ol><span>s</span><b>b</b><i>i</i>",
        "Find the error: He <u>go</u> to school.",  # underline carries meaning (content review F014)
        '<table><tr><th colspan="2">h</th></tr><tr><td rowspan="2">1</td><td>2</td></tr></table>',
        "<tex>\\frac{1}{2}</tex> and <tex display>x^{2}</tex>",
        '<img src="data:image/png;base64,iVBORw0KGgo=" alt="graph">',
        f'<svg width="10" viewBox="0 0 10 10" {SVG}><line x1="0" y1="0" x2="5" y2="5" stroke="#0F172A"/></svg>',
        f'<svg {SVG}><text x="1" y="2" font-family="Outfit,sans-serif">A</text></svg>',
        '<mathml><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math></mathml>',
        "<svg/>after",  # a self-closing svg at HTML level stays empty; the text stays outside it
    ],
)
def test_allowed_html_is_kept_exactly(markup: str) -> None:
    result = clean_html(markup)
    assert result.html == markup
    assert result.removed == []


# --- a '<' that starts no tag is the source's less-than sign (review F014 blocker 1) ------------------------------


@pytest.mark.parametrize(
    ("markup", "cleaned"),
    [
        ("a<b, so the answer is 3", "a&lt;b, so the answer is 3"),
        ("If 0<x<1 and y = 2, find <strong>y</strong>", "If 0&lt;x&lt;1 and y = 2, find <strong>y</strong>"),
        ("p <q", "p &lt;q"),
        ("x <= y and 0 < 1", "x &lt;= y and 0 &lt; 1"),
        ("a </ b", "a &lt;/ b"),
    ],
)
def test_a_stray_less_than_is_kept_as_text(markup: str, cleaned: str) -> None:
    result = clean_html(markup)
    assert result.html == cleaned
    assert result.ok
    assert html_lib.unescape(re.sub(r"</?strong>", "", result.html)) == re.sub(r"</?strong>", "", markup)


def test_text_that_looks_like_a_tag_with_attributes_is_lossy() -> None:
    result = clean_html("if a<b and b>c then")  # html.parser: <b> with attributes "and", "b"
    assert not result.ok
    assert "<b and>" in result.lossy


# --- removals: harmless ones are reported, lossy ones flagged ------------------------------------------------------


@pytest.mark.parametrize(
    ("markup", "cleaned", "removed"),
    [
        ("a<script>alert(1)</script>b", "ab", "<script> and its content"),
        ("a<style>p{color:red}</style>b", "ab", "<style> and its content"),
        ('<b onclick="steal()">x</b>', "<b>x</b>", "<b onclick>"),
        ('<span class="c" id="i" lang="bn">x</span>', "<span>x</span>", "<span class>"),
        ('<div style="margin:5px 0 4px;">a</div><div>b</div>', "<p>a</p><p>b</p>", "<div> → <p>"),
        ('<figure class="image"></figure>', "<p></p>", "<figure> → <p>"),
        (f'<svg style="vertical-align:middle;" {SVG}></svg>', f"<svg {SVG}></svg>", "<svg style>"),
        ("a<!-- note -->b", "ab", "<!-- comment -->"),
        ("<thead><tr><td>1</td></tr></thead>", "<tr><td>1</td></tr>", "<thead>"),
        ("<p>open paragraph", "<p>open paragraph</p>", None),  # HTML closes <p> itself
        ("<div><div>a</div>b</div>", "<p></p><p>a</p>b", "<div> → <p>"),  # never <p> inside <p>
        ("end <embed> more text", "end  more text", "<embed> and its content"),  # void: the text after stays
        ('<input type="checkbox">', "", "<input> and its content"),
        ('<!DOCTYPE html><?xml version="1.0"?>x', "x", "<!declaration>"),  # complete special forms are fine
        ("<ul><li>i<li>ii</ul>", "<ul><li>i</li><li>ii</li></ul>", None),  # HTML ends the open <li>
        ("<table><tr><td>a<td>b<tr><td>c</table>", "<table><tr><td>a</td><td>b</td></tr><tr><td>c</td></tr></table>",
         None),
        ("<ul><li>a<ul><li>b</ul></ul>", "<ul><li>a<ul><li>b</li></ul></li></ul>", None),  # a nested list stays nested
        ('<img src="data:image/png;base64,AAAA" alt="a<b">', '<img src="data:image/png;base64,AAAA" alt="a&lt;b">',
         None),  # a '<' inside a quoted attribute is no tag
        ("\u0995<\u0996 \u0996>\u0997", "\u0995&lt;\u0996 \u0996&gt;\u0997", None),  # Bangla: no tag
    ],
)  # fmt: skip
def test_harmless_removals_are_reported_only(markup: str, cleaned: str, removed: str | None) -> None:
    result = clean_html(markup)
    assert result.html == cleaned
    assert result.ok, result.lossy
    if removed:
        assert removed in result.removed
    assert visible_text(result.html) == visible_text(markup)


@pytest.mark.parametrize(
    ("markup", "lossy"),
    [
        ('<span style="text-decoration:underline">go</span>', "<span style>"),
        ('<font color="red">kept</font>', "<font> (formatting lost)"),
        ('<a href="https://x.example">link text</a>', "<a> (formatting lost)"),
        ("<h2>Heading</h2>", "<h2> (formatting lost)"),
        ("<form>Question text</form>", "<form> (formatting lost)"),
        ("<x-word>y</x-word>", "unknown element <x-word>"),
        ('<object data="x">fallback text</object> rest', "text inside <object> dropped"),
        ("<noscript>Bangla text</noscript>", "text inside <noscript> dropped"),
        ("before <iframe> never closed", "<iframe> never closed (the rest of the field would be dropped)"),
        ("<b>unclosed bold", "<b> never closed"),
        ("<b><i>x</b>y</i>", "<i> closed by </b> (mis-nested)"),
        ('<img src="https://x.example/a.png">', "<img src>"),
        ('<img src="javascript:alert(1)">', "<img src>"),
        ('<img src="data:image/svg+xml;base64,PHN2Zz4=">', "<img src>"),
        ('<img width="১২">', "<img width>"),  # ASCII digits only
        ('<td colspan="x">1</td>', "<td colspan>"),
        ("<tex>x<b>y</b></tex>", "<b> (formatting lost)"),  # LaTeX is text only
        ("<mi>x</mi> outside maths", "<mi> (formatting lost)"),  # MathML only inside <mathml>
        ('<p dir="rtl">x</p>', "<p dir>"),
        ('<input value="answer">', "text inside <input> dropped"),  # a browser shows the value
        # a '<' with a '>' after it that is no well-formed tag would show as literal markup (re-review F014 #1)
        ("text<o:p></o:p>", "malformed or prefixed tag (it would show as text)"),
        ('see <img src="data:image/png;base64,AAAA"alt="graph">', "malformed or prefixed tag (it would show as text)"),
        ("<a href=page?x=1>link</a>", "malformed or prefixed tag (it would show as text)"),
        ("<br / >x", "malformed or prefixed tag (it would show as text)"),
        ("<span title=`x`>y</span>", "malformed or prefixed tag (it would show as text)"),
        ("<svg:rect/>", "malformed or prefixed tag (it would show as text)"),
        ("<m:math><m:mi>x</m:mi></m:math>", "malformed or prefixed tag (it would show as text)"),
        # an unfinished <! or <? would swallow the rest of the field (re-review F014 #2)
        (" x <! y and more words", "malformed or prefixed tag (it would show as text)"),
        (" a <!-- open comment and more words", "malformed or prefixed tag (it would show as text)"),
        ("a<?b c", "malformed or prefixed tag (it would show as text)"),
    ],
)
def test_lossy_removals_are_flagged(markup: str, lossy: str) -> None:
    result = clean_html(markup)
    assert not result.ok
    assert lossy in result.lossy, result.lossy


# --- inline SVG ---------------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("svg", "cleaned", "lossy"),
    [
        # html.parser lowercases attribute names; SVG needs them back in camel case
        (
            f'<svg viewBox="0 0 9 9" {SVG}><marker id="ah" markerWidth="5" refX="4" orient="auto"/></svg>',
            f'<svg viewBox="0 0 9 9" {SVG}><marker id="ah" markerWidth="5" refX="4" orient="auto"/></svg>',
            None,
        ),
        ('<svg><line marker-end="url(#ah_A)"/></svg>', '<svg><line marker-end="url(#ah_A)"/></svg>', None),
        ('<svg><g transform="scale(2) rotate(4)"/></svg>', '<svg><g transform="scale(2) rotate(4)"/></svg>', None),
        ('<svg onload="x()"><circle r="1"/></svg>', '<svg><circle r="1"/></svg>', None),
        ("<svg><script>alert(1)</script></svg>", "<svg></svg>", None),
        ('<svg><line marker-end="url(https://x.example/a)"/></svg>', "<svg><line/></svg>", "<line marker-end>"),
        ('<svg><a href="javascript:x"><text>t</text></a></svg>', "<svg><text>t</text></svg>", "<a> (formatting lost)"),
        ('<svg xmlns="http://evil.example"></svg>', "<svg></svg>", "<svg xmlns>"),
        ("<svg><foreignObject><b>x</b></foreignObject></svg>", "<svg></svg>", "text inside <foreignobject> dropped"),
        ('<svg><rect fill="url(#g)" width="expression(x)"/></svg>', "<svg><rect/></svg>", "<rect fill>"),
        ('<svg><line style="stroke:#000"/></svg>', "<svg><line/></svg>", "<line style>"),  # the line would vanish
        ('<svg><rect fill="rgb(255,0,0)"/></svg>', "<svg><rect/></svg>", "<rect fill>"),
        ('<svg><use href="#a"/></svg>', "<svg></svg>", "unknown element <use>"),
        ("<svg><line/> tail never closed", "<svg><line/> tail never closed</svg>", "<svg> never closed"),
        ("<svg><p>x</p></svg>", "<svg>x</svg>", "text outside <text> in an <svg> (it would not be drawn)"),
        ("<svg><text><![CDATA[A]]></text></svg>", "<svg><text></text></svg>", "<![CDATA[…]]> (its text is not kept)"),
    ],
)  # fmt: skip
def test_inline_svg_keeps_shapes_and_drops_anything_active(svg: str, cleaned: str, lossy: str | None) -> None:
    result = clean_html(svg)
    assert result.html == cleaned
    if lossy is None:
        assert result.ok, result.lossy
    else:
        assert lossy in result.lossy, result.lossy


def test_mathml_inside_mathml_keeps_maths_and_drops_anything_active() -> None:
    markup = '<mathml><math><mi onclick="x()">x</mi><script>y</script><mo stretchy="false">+</mo></math></mathml>'
    result = clean_html(markup)
    assert result.html == '<mathml><math><mi>x</mi><mo stretchy="false">+</mo></math></mathml>'
    assert result.ok


def test_mathml_with_a_bare_less_than_operator_stays_maths() -> None:
    markup = "<mathml><math><mi>a</mi><mo><</mo><mi>b</mi></math></mathml>"  # the source's own quirk (D-019)
    result = clean_html(markup)
    assert result.html == "<mathml><math><mi>a</mi><mo>&lt;</mo><mi>b</mi></math></mathml>"
    assert result.ok


# --- escaping and structure ---------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("markup", "cleaned"),
    [
        ("&lt;script&gt;alert(1)&lt;/script&gt;", "&lt;script&gt;alert(1)&lt;/script&gt;"),  # text stays text
        ("0 &lt; x &amp;&amp; y &gt; 1", "0 &lt; x &amp;&amp; y &gt; 1"),
        ("it&#x27;s &quot;so&quot;", 'it\'s "so"'),  # same characters, minimal escaping
        ('<img alt="a&quot; onerror=&quot;x">', '<img alt="a&quot; onerror=&quot;x">'),  # a value stays a value
        ("a</b>b</p>", "ab"),  # stray end tags dropped (nothing was open)
        ("<B>Upper</B>", "<b>Upper</b>"),
    ],
)
def test_text_and_structure_are_safe(markup: str, cleaned: str) -> None:
    assert clean_html(markup).html == cleaned


@pytest.mark.parametrize(
    "markup",
    [
        "<div>পদার্থবিজ্ঞান <strong>Mg</strong></div><figure></figure>",
        "<font>x</font> &lt;y&gt; <script>z</script>",
        f"<p>see <svg {SVG}><text>A</text></svg> and <tex>x</tex></p>",
        "<b>unclosed <i>nested",
    ],
)
def test_cleaning_keeps_the_text_and_is_idempotent(markup: str) -> None:
    once = clean_html(markup).html
    assert visible_text(once) == visible_text(markup)
    assert clean_html(once).html == once
