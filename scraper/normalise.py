"""Normalisation helpers: firm names, dates, money, categories, status, divisions.

Everything here is deterministic and data-free: no value is ever invented. A field
that cannot be parsed becomes None, never a guess.
"""
from __future__ import annotations

import hashlib
import re
import unicodedata
from dataclasses import asdict, dataclass, field
from datetime import date, datetime

# ---------------------------------------------------------------- work record

WORK_STATUSES = ("Tendered", "Awarded", "In progress", "Completed", "Cancelled", "Re-tendered")
CATEGORIES = ("road", "building", "school", "hospital", "electrical", "other")


@dataclass
class Work:
    """Mirror of the `work` table (spec Section 7)."""

    source: str
    source_url: str
    title: str
    tender_id: str | None = None
    nit_ref: str | None = None
    description: str | None = None
    department: str | None = "PWD"
    division_name: str | None = None  # raw organisation chain tail, resolved to division_id on load
    org_chain: str | None = None
    district: str | None = None
    place_name: str | None = None
    place_lgd_code: str | None = None
    place_confidence: float | None = None
    category: str | None = None
    estimated_value: float | None = None
    awarded_value: float | None = None
    revised_value: float | None = None
    nit_date: str | None = None
    bid_open_date: str | None = None
    award_date: str | None = None
    stipulated_end_date: str | None = None
    actual_end_date: str | None = None
    status: str | None = None
    contractor_name: str | None = None
    contractor_id: str | None = None
    num_bids: int | None = None
    last_seen_at: str | None = None
    extra_source_urls: list[str] = field(default_factory=list)

    @property
    def id(self) -> str:
        key = self.tender_id or f"{self.source}|{self.title}|{self.nit_ref}"
        return "w_" + hashlib.sha1(key.encode("utf-8")).hexdigest()[:16]

    def to_dict(self) -> dict:
        d = asdict(self)
        d["id"] = self.id
        return d


# ---------------------------------------------------------------- text

_WS = re.compile(r"\s+")


def clean_text(s: str | None) -> str | None:
    if s is None:
        return None
    s = unicodedata.normalize("NFC", str(s)).replace("\xa0", " ")
    s = _WS.sub(" ", s).strip()
    return s or None


_FIRM_PREFIX = re.compile(r"^(m\s*/\s*s\.?|m/s|messrs\.?|ms\.?)\s+", re.I)
_FIRM_SUFFIXES = (
    "private limited",
    "pvt ltd",
    "pvt. ltd.",
    "pvt limited",
    "limited",
    "ltd",
    "llp",
)


def normalise_firm(name: str | None) -> str | None:
    """Strip "M/s", punctuation and case so variants of one firm collide (spec 3.2)."""
    if not name:
        return None
    s = clean_text(name) or ""
    s = _FIRM_PREFIX.sub("", s)
    s = s.lower()
    s = s.replace("&", " and ")
    s = re.sub(r"[^\w\s]", " ", s)  # punctuation (keeps Devanagari letters: \w is unicode)
    s = _WS.sub(" ", s).strip()
    for suf in ("private limited", "pvt ltd", "pvt limited", "limited", "ltd", "llp"):
        if s.endswith(" " + suf):
            s = s[: -len(suf) - 1].strip()
            break
    return s or None


def contractor_id_for(normalised_name: str) -> str:
    return "c_" + hashlib.sha1(normalised_name.encode("utf-8")).hexdigest()[:16]


# ---------------------------------------------------------------- dates

_DATE_FORMATS = (
    "%d-%b-%Y %I:%M %p",
    "%d-%b-%Y %H:%M",
    "%d-%b-%Y",
    "%d-%m-%Y %H:%M",
    "%d-%m-%Y",
    "%d/%m/%Y %H:%M",
    "%d/%m/%Y",
    "%d.%m.%Y",
    "%Y-%m-%d",
    "%Y-%m-%dT%H:%M:%S",
)


def parse_date(s: str | None) -> str | None:
    """Return ISO date (YYYY-MM-DD) or None. Indian day-first formats."""
    s = clean_text(s)
    if not s or s in {"-", "NA", "N/A"}:
        return None
    for fmt in _DATE_FORMATS:
        try:
            return datetime.strptime(s, fmt).date().isoformat()
        except ValueError:
            continue
    m = re.search(r"(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})", s)
    if m:
        try:
            return date(int(m.group(3)), int(m.group(2)), int(m.group(1))).isoformat()
        except ValueError:
            return None
    return None


# ---------------------------------------------------------------- money

_LAKH = 1e5
_CRORE = 1e7


def parse_amount(s: str | None) -> float | None:
    """Parse Indian money strings: '12,34,567.00', 'Rs. 45.6 Lakh', '1.2 Cr', '₹ 3,00,000'."""
    s = clean_text(s)
    if not s:
        return None
    low = s.lower()
    m = re.search(r"(\d[\d,]*\.?\d*)", low)
    if not m:
        return None
    try:
        val = float(m.group(1).replace(",", ""))
    except ValueError:
        return None
    tail = low[m.end():]
    if re.match(r"\s*(lakhs?|lacs?|lac\b|l\b)", tail):
        val *= _LAKH
    elif re.match(r"\s*(crores?|cr\b|cr\.)", tail):
        val *= _CRORE
    return val


# ---------------------------------------------------------------- category / status

_CATEGORY_RULES = (
    ("hospital", ("hospital", "chc", "phc", "dispensary", "medical", "चिकित्सालय", "अस्पताल")),
    ("school", ("school", "class room", "classroom", "college", "vidyalaya", "विद्यालय", "कक्षा")),
    ("electrical", ("electric", "elect.", "elect ", "wiring", "lift", "solar", "dg set", "विद्युत")),
    ("road", ("road", "bridge", "culvert", "bypass", "highway", "cc road", "bt road", "sadak", "सड़क", "सडक", "पुलिया", "mdr", "odr", "sh-", "nh-")),
    ("building", ("building", "bhawan", "office", "quarter", "qtr", "residence", "boundary wall", "भवन", "construction of")),
)


def classify_category(title: str | None) -> str:
    t = (title or "").lower()
    for cat, words in _CATEGORY_RULES:
        if any(w in t for w in words):
            return cat
    return "other"


def derive_status(*, cancelled: bool = False, retender: bool = False, awarded: bool = False,
                  completed: bool = False, started: bool = False) -> str:
    if cancelled:
        return "Cancelled"
    if completed:
        return "Completed"
    if started:
        return "In progress"
    if awarded:
        return "Awarded"
    if retender:
        return "Re-tendered"
    return "Tendered"


RISK_COST_PATTERNS = (
    "risk and cost", "risk & cost", "remaining work", "balance work", "left over work", "leftover work",
)


def is_risk_cost_title(title: str | None) -> bool:
    t = (title or "").lower()
    return any(p in t for p in ("risk and cost", "risk & cost", "remaining work"))


# ---------------------------------------------------------------- organisation chain

def split_org_chain(chain: str | None) -> list[str]:
    """'PWD - CE AND AS||ACE-KOTA||SE-KOTA||EE-PWD DN. SANGOD' -> parts."""
    if not chain:
        return []
    parts = re.split(r"\|\||>|\|", chain)
    return [p.strip() for p in parts if p and p.strip()]


def division_from_chain(chain: str | None) -> str | None:
    parts = split_org_chain(chain)
    for p in reversed(parts):
        if re.search(r"\b(EE|XEN|EXECUTIVE ENGINEER|DN\.?|DIV(ISION)?)\b", p, re.I):
            return p
    return parts[-1] if parts else None
