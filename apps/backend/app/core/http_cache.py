"""HTTP caching helpers shared by the routes that send an ETag (bundles, the university guide)."""


def matches(if_none_match: str | None, etag: str) -> bool:
    """RFC 9110 weak comparison: any listed tag (with or without `W/`) equal to ours, or `*`."""
    if not if_none_match:
        return False
    tags = (t.strip() for t in if_none_match.split(","))
    return any(tag == "*" or tag.removeprefix("W/") == etag for tag in tags)
