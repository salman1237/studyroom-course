import html
import re
import unicodedata


def stem_key(text: str) -> str:
    """The letters and digits of a text, to find the same question again. Only for comparing (Rule A1)."""
    plain = html.unescape(re.sub(r"<[^>]+>", "", text))
    return re.sub(r"[\W_]+", "", unicodedata.normalize("NFKC", plain).casefold())
