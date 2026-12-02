#!/usr/bin/env python3
"""Scrub the frozen team presentation HTML. Idempotent.

  python3 script/scrub_team_presentation.py [path-to-index.html]

Default path: priv/static/team-presentation/index.html (from the repo root).

Removes LiveView debug comments and location attributes, the environment
badge, the reconnect flash, in-page links into the stopped board (the deck
title stays on this page), and the public-presentation header label.

Re-run this after replacing index.html from a new snapshot.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

VOID = {
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta",
    "param", "source", "track", "wbr",
}


def end_of_tag(html: str, start: int) -> int:
    """Index just after the '>' of the tag that starts at start."""
    i = start + 1
    quote = None
    while i < len(html):
        c = html[i]
        if quote:
            if c == quote:
                quote = None
        elif c in "\"'":
            quote = c
        elif c == ">":
            return i + 1
        i += 1
    return len(html)


def element_span(html: str, start: int) -> tuple[int, int]:
    """(start, end) of the element whose opening '<' is at start."""
    m = re.match(r"<(/)?([A-Za-z][A-Za-z0-9:-]*)", html[start:])
    if not m or m.group(1):
        raise ValueError(f"not an opening tag at {start}")
    name = m.group(2)
    open_end = end_of_tag(html, start)
    if html[open_end - 2] == "/" or name.lower() in VOID:
        return start, open_end

    low = name.lower()
    i = open_end
    depth = 1
    while i < len(html):
        if html.startswith("<!--", i):
            j = html.find("-->", i + 4)
            i = len(html) if j < 0 else j + 3
            continue
        if html[i] != "<":
            i += 1
            continue
        m = re.match(r"<(/)?([A-Za-z][A-Za-z0-9:-]*)", html[i:])
        if not m:
            i += 1
            continue
        if m.group(2).lower() != low:
            i += 1
            continue
        if m.group(1):
            i = end_of_tag(html, i)
            depth -= 1
            if depth == 0:
                return start, i
        else:
            nxt = end_of_tag(html, i)
            if html[nxt - 2] == "/" or low in VOID:
                i = nxt
            else:
                depth += 1
                i = nxt
    return start, len(html)


def remove_element_by_id(html: str, element_id: str) -> str:
    needle = f'id="{element_id}"'
    while True:
        at = html.find(needle)
        if at < 0:
            return html
        start = html.rfind("<", 0, at)
        if start < 0:
            raise ValueError(f"no tag start for #{element_id}")
        _, end = element_span(html, start)
        html = html[:start] + html[end:]


def remove_anchors(html: str, href_re: str) -> str:
    pattern = re.compile(
        r'<a\b(?=[^>]*\bhref="' + href_re + r'")[^>]*>.*?</a>',
        re.I | re.S,
    )
    return pattern.sub("", html)


def remove_empty_lis(html: str) -> str:
    def empty(m: re.Match[str]) -> str:
        inner = re.sub(r"<!--.*?-->", "", m.group(1), flags=re.S)
        return "" if inner.strip() == "" else m.group(0)

    return re.sub(r"<li\b[^>]*>(.*?)</li>", empty, html, flags=re.S)


def scrub(html: str) -> str:
    html = remove_element_by_id(html, "flash-group")
    html = remove_element_by_id(html, "team-env-badge")
    html = remove_element_by_id(html, "team-menu-env-badge")
    html = remove_element_by_id(html, "board-badge")
    html = re.sub(
        r'<a\b[^>]*>\s*Public presentation\s*</a>',
        "",
        html,
        flags=re.S,
    )
    # Stopped-board links. The deck title stays on this page.
    html = re.sub(
        r'(<a\b[^>]*\bhref=)"/"([^>]*>)',
        r'\1"/admin/team/presentation"\2',
        html,
    )
    html = remove_anchors(html, r'/team[^"]*')
    html = remove_empty_lis(html)
    html = re.sub(r"<!--\s*@caller.*?-->", "", html, flags=re.S)
    html = re.sub(r'\s*data-phx-loc="[^"]*"', "", html)
    html = re.sub(r"\n{3,}", "\n\n", html)
    return html


def main() -> int:
    if len(sys.argv) > 2:
        print(
            "usage: python3 script/scrub_team_presentation.py [index.html]",
            file=sys.stderr,
        )
        return 2
    default = "priv/static/team-presentation/index.html"
    path = Path(sys.argv[1] if len(sys.argv) == 2 else default)
    original = path.read_text()
    cleaned = scrub(original)
    path.write_text(cleaned)
    print(f"wrote {path} ({len(original)} -> {len(cleaned)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
