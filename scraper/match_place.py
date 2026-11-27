"""Link a tender to a place (spec 3.1).

1. Division -> district via scraper/data/division_district.csv (owner-maintained overrides)
   and, failing that, by finding an LGD district / sub-district name inside the org chain.
2. Town / village from the tender title by fuzzy matching (rapidfuzz) against the LGD place
   list for that district. A confidence score (0-1) is stored with every match.

Place list format (LGD "Download Directory" CSV export, columns may vary; aliases handled):
  lgd_code, name_en, name_hi, type (town/GP/village), subdistrict, subdistrict_lgd_code, district, district_lgd_code
"""
from __future__ import annotations

import csv
import re
from dataclasses import dataclass
from pathlib import Path

from rapidfuzz import fuzz, process

from .normalise import clean_text, split_org_chain

DATA_DIR = Path(__file__).parent / "data"

_STOP = {
    "construction", "of", "the", "and", "in", "at", "to", "for", "work", "works", "road", "govt", "government",
    "sr", "sec", "school", "class", "room", "one", "two", "three", "block", "district", "tehsil", "dist",
    "repair", "maintenance", "building", "boundary", "wall", "new", "with", "from", "via", "km", "under",
    "pwd", "dn", "division", "sub", "providing", "laying", "strengthening", "widening", "upgradation",
    "renovation", "special", "senior", "secondary", "primary", "upper", "hospital", "chc", "phc", "office",
    "residential", "quarter", "type", "near", "village", "gram", "panchayat", "town", "city", "remaining",
    "risk", "cost", "balance", "ward", "no", "nh", "sh", "mdr", "odr", "bt", "cc", "part", "section",
}


@dataclass
class Place:
    lgd_code: str
    name_en: str
    name_hi: str | None
    type: str | None
    subdistrict: str | None
    district: str | None


@dataclass
class PlaceMatch:
    place: Place
    confidence: float
    matched_text: str


def _col(row: dict, *names: str) -> str | None:
    low = {k.strip().lower(): v for k, v in row.items() if k}
    for n in names:
        if n in low and low[n]:
            return clean_text(low[n])
    return None


def load_places(path: Path) -> list[Place]:
    out = []
    with open(path, encoding="utf-8-sig") as fh:
        for row in csv.DictReader(fh):
            name = _col(row, "name_en", "village name (in english)", "village name", "local body name (in english)", "name")
            code = _col(row, "lgd_code", "village code", "local body code", "code")
            if not name or not code:
                continue
            out.append(Place(
                lgd_code=code,
                name_en=name,
                name_hi=_col(row, "name_hi", "village name (in local)", "local body name (in local)"),
                type=_col(row, "type", "local body type name"),
                subdistrict=_col(row, "subdistrict", "sub-district name (in english)", "subdistrict name", "block"),
                district=_col(row, "district", "district name (in english)", "district name"),
            ))
    return out


def load_division_map(path: Path = DATA_DIR / "division_district.csv") -> dict[str, str]:
    m: dict[str, str] = {}
    if not path.exists():
        return m
    with open(path, encoding="utf-8") as fh:
        for row in csv.DictReader(line for line in fh if not line.startswith("#")):
            if row.get("division_pattern") and row.get("district"):
                m[row["division_pattern"].strip().upper()] = row["district"].strip()
    return m


def load_district_names(path: Path = DATA_DIR / "rajasthan_districts.csv") -> list[str]:
    if not path.exists():
        return []
    rows = [l for l in path.read_text(encoding="utf-8").splitlines() if l and not l.startswith("#")]
    return [r.split(",")[0].strip() for r in rows[1:] if r.strip()]


def district_for_chain(chain: str | None, districts: list[str], division_map: dict[str, str] | None = None) -> tuple[str | None, float]:
    """Return (district, confidence). Exact table hit = 1.0; name found in chain = 0.9."""
    if not chain:
        return None, 0.0
    up = chain.upper()
    for pat, dist in (division_map or {}).items():
        if pat in up:
            return dist, 1.0
    parts = split_org_chain(chain)
    for p in reversed(parts):  # most specific first (EE division before ACE zone)
        for d in sorted(districts, key=len, reverse=True):
            if re.search(r"\b" + re.escape(d.upper()) + r"\b", p.upper()):
                return d, 0.9
    return None, 0.0


def candidate_tokens(title: str) -> list[str]:
    """Words / bigrams from a title that could be a place name."""
    t = re.sub(r"[^\w\s\-]", " ", title)
    t = t.replace("-", " ")
    words = [w for w in t.split() if len(w) > 2 and w.lower() not in _STOP and not w.isdigit()]
    cands = list(words)
    cands += [f"{a} {b}" for a, b in zip(words, words[1:])]
    return cands


def match_place(title: str, places: list[Place], *, district: str | None = None, min_score: int = 88) -> PlaceMatch | None:
    pool = [p for p in places if not district or (p.district or "").lower() == district.lower()] or places
    if not pool:
        return None
    names = [p.name_en for p in pool]
    best: PlaceMatch | None = None
    for cand in candidate_tokens(title):
        hit = process.extractOne(cand, names, scorer=fuzz.ratio, score_cutoff=min_score)
        if hit:
            _, score, idx = hit
            # longer exact-ish matches are more trustworthy than 3-letter ones
            conf = (score / 100.0) * min(1.0, 0.6 + 0.08 * len(cand))
            if best is None or conf > best.confidence:
                best = PlaceMatch(place=pool[idx], confidence=round(conf, 3), matched_text=cand)
    return best
