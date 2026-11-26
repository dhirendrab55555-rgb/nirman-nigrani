"""Generic HTML / markdown table helpers shared by the source parsers."""
from __future__ import annotations

import re
from urllib.parse import urljoin

from bs4 import BeautifulSoup

from ..normalise import clean_text


def _header_key(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", (text or "").lower()).strip()


def find_tables(html: str, must_have: tuple[str, ...]) -> list:
    """Return <table> elements whose header row contains all `must_have` fragments."""
    soup = BeautifulSoup(html, "lxml")
    out = []
    for t in soup.find_all("table"):
        rows = t.find_all("tr")
        if not rows:
            continue
        for r in rows[:3]:
            heads = " | ".join(_header_key(c.get_text(" ")) for c in r.find_all(["th", "td"]))
            if all(m in heads for m in must_have):
                out.append(t)
                break
    return out


def table_rows(table, base_url: str = "") -> list[dict]:
    """Rows of a table as dicts keyed by normalised header; each value is
    {"text": str, "links": [abs urls]}. The header row is the first row with >1 cell
    whose text is mostly non-numeric."""
    rows = table.find_all("tr")
    header = None
    out = []
    for r in rows:
        cells = r.find_all(["th", "td"], recursive=False) or r.find_all(["th", "td"])
        if not cells:
            continue
        if header is None:
            texts = [_header_key(c.get_text(" ")) for c in cells]
            if len(texts) > 1 and sum(t.replace(" ", "").isdigit() for t in texts) == 0:
                header = texts
            continue
        if len(cells) != len(header):
            continue
        rec = {}
        for h, c in zip(header, cells):
            links = [urljoin(base_url, a["href"]) for a in c.find_all("a", href=True)]
            rec[h] = {"text": clean_text(c.get_text(" ")) or "", "links": links}
        out.append(rec)
    return out


def get(rec: dict, *fragments: str) -> str | None:
    """First cell whose header contains any of the fragments."""
    for frag in fragments:
        for k, v in rec.items():
            if frag in k:
                return v["text"] or None
    return None


def get_links(rec: dict, *fragments: str) -> list[str]:
    for frag in fragments:
        for k, v in rec.items():
            if frag in k:
                return v["links"]
    return []


def markdown_tables(md: str) -> list[list[dict]]:
    """Parse pipe tables from a markdown snapshot (used for indexed copies of public pages)."""
    tables, cur, header = [], [], None
    for line in md.splitlines():
        line = line.strip()
        if not line.startswith("|"):
            if header and cur:
                tables.append(cur)
            cur, header = [], None
            continue
        cells = [c.strip() for c in line.strip("|").split("|")]
        if header is None:
            header = [_header_key(c) for c in cells]
            continue
        if all(re.fullmatch(r"-{3,}", c or "---") for c in cells):
            continue
        if len(cells) != len(header):
            continue
        cur.append({h: {"text": clean_text(re.sub(r"\\(.)", r"\1", c)) or "", "links": re.findall(r"\((https?://[^)\s]+)", c)} for h, c in zip(header, cells)})
    if header and cur:
        tables.append(cur)
    return tables
