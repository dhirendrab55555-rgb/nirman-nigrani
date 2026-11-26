"""Red-flag rule engine (spec F5). Rules first; the AI layer only explains flags.

Every flag has: code, severity (low / medium / high), reason_en, reason_hi, and every reason
ends with the disclaimer. Reasons never name a person or firm and never accuse anyone.

Input works are dicts with the `work` table columns (see normalise.Work / schema.sql).
Dates are ISO strings (YYYY-MM-DD). Contractors are dicts keyed by contractor id.

Flags (spec F5):
  DELAYED              today > stipulated_end_date and status not Completed (Cancelled excluded)
  RETENDER_RISK_COST   title contains "risk and cost" or "remaining work"
  REPEAT_CONTRACTOR    same contractor won > N works in the same division within 12 months (N=5 default)
  SINGLE_BID           only one bid received (from comparison chart)
  COST_ESCALATION      revised_value > original value by > 20 %
  DEBARRED_CONTRACTOR  contractor appears on a debarment / blacklist
  SPLIT_WORK           several works with near-identical titles in the same place, each just below an
                       approval threshold (thresholds MUST be configured from the PWD delegation-of-
                       powers order; with no thresholds configured the rule is inactive)
  NO_DATA              awarded, past stipulated date, and no completion information at all
"""
from __future__ import annotations

import hashlib
from collections import defaultdict
from dataclasses import asdict, dataclass, field
from datetime import date, datetime, timedelta, timezone

from rapidfuzz import fuzz

DISCLAIMER_EN = "This is an indicator, not proof of wrongdoing."
DISCLAIMER_HI = "यह सिर्फ एक संकेत है, गलती का सबूत नहीं।"
DISCLAIMER_HI_LATIN = "Yeh sirf ek sanket hai, galti ka saboot nahi."

ALL_CODES = (
    "DELAYED", "RETENDER_RISK_COST", "REPEAT_CONTRACTOR", "SINGLE_BID",
    "COST_ESCALATION", "DEBARRED_CONTRACTOR", "SPLIT_WORK", "NO_DATA",
)

SEVERITY = {
    "DELAYED": "medium",
    "RETENDER_RISK_COST": "medium",
    "REPEAT_CONTRACTOR": "low",
    "SINGLE_BID": "medium",
    "COST_ESCALATION": "medium",
    "DEBARRED_CONTRACTOR": "high",
    "SPLIT_WORK": "medium",
    "NO_DATA": "low",
}


@dataclass
class FlagConfig:
    repeat_n: int = 5                    # REPEAT_CONTRACTOR: more than N wins ...
    repeat_window_days: int = 365        # ... within this window, same division
    escalation_pct: float = 20.0         # COST_ESCALATION threshold, percent
    delayed_high_after_days: int = 180   # DELAYED becomes high severity after this many days
    split_thresholds: list[float] = field(default_factory=list)  # Rs; from delegation-of-powers order
    split_margin_pct: float = 10.0       # "just below": within this % under a threshold
    split_min_works: int = 3             # "several"
    split_title_similarity: int = 90     # rapidfuzz token_sort_ratio, 0-100
    split_window_days: int = 365


@dataclass
class Flag:
    work_id: str | None
    contractor_id: str | None
    code: str
    severity: str
    reason_en: str
    reason_hi: str
    computed_at: str

    @property
    def id(self) -> str:
        return "f_" + hashlib.sha1(f"{self.code}|{self.work_id}|{self.contractor_id}".encode()).hexdigest()[:16]

    def to_dict(self) -> dict:
        d = asdict(self)
        d["id"] = self.id
        return d


# ------------------------------------------------------------------ helpers

def _d(s) -> date | None:
    if not s:
        return None
    if isinstance(s, date) and not isinstance(s, datetime):
        return s
    if isinstance(s, datetime):
        return s.date()
    try:
        return date.fromisoformat(str(s)[:10])
    except ValueError:
        return None


def _rs(v: float) -> str:
    """Indian grouping: 1234567.0 -> 12,34,567"""
    n = int(round(v))
    s = str(abs(n))
    if len(s) > 3:
        head, tail = s[:-3], s[-3:]
        groups = []
        while len(head) > 2:
            groups.insert(0, head[-2:])
            head = head[:-2]
        if head:
            groups.insert(0, head)
        s = ",".join(groups + [tail])
    return ("-" if n < 0 else "") + s


def _mk(code: str, work: dict | None, contractor_id: str | None, en: str, hi: str, now: str, severity: str | None = None) -> Flag:
    return Flag(
        work_id=work.get("id") if work else None,
        contractor_id=contractor_id if contractor_id else (work.get("contractor_id") if work else None),
        code=code,
        severity=severity or SEVERITY[code],
        reason_en=f"{en} {DISCLAIMER_EN}",
        reason_hi=f"{hi} {DISCLAIMER_HI}",
        computed_at=now,
    )


def _status(w: dict) -> str:
    return (w.get("status") or "").strip().lower()


def _is_awarded(w: dict) -> bool:
    return bool(w.get("contractor_id")) or bool(w.get("award_date")) or _status(w) in {"awarded", "in progress"}


# ------------------------------------------------------------------ per-work rules

def rule_delayed(w: dict, today: date, cfg: FlagConfig, now: str) -> Flag | None:
    end = _d(w.get("stipulated_end_date"))
    st = _status(w)
    if not end or today <= end or st in {"completed", "cancelled"}:
        return None
    days = (today - end).days
    sev = "high" if days > cfg.delayed_high_after_days else "medium"
    return _mk("DELAYED", w, None,
               f"The stipulated completion date ({end.isoformat()}) passed {days} days ago and the work is not shown as completed.",
               f"काम पूरा होने की निर्धारित तारीख ({end.isoformat()}) को {days} दिन बीत चुके हैं और काम पूरा दर्ज नहीं है।",
               now, sev)


def rule_retender_risk_cost(w: dict, cfg: FlagConfig, now: str) -> Flag | None:
    t = (w.get("title") or "").lower()
    if "risk and cost" in t or "risk & cost" in t or "remaining work" in t:
        return _mk("RETENDER_RISK_COST", w, None,
                   "The tender title mentions 'risk and cost' or 'remaining work', which usually means an earlier contractor did not finish this work.",
                   "टेंडर के शीर्षक में 'रिस्क एंड कॉस्ट' या 'शेष कार्य' लिखा है, जिसका आम तौर पर अर्थ है कि पिछले ठेकेदार ने यह काम पूरा नहीं किया।",
                   now)
    return None


def rule_single_bid(w: dict, cfg: FlagConfig, now: str) -> Flag | None:
    n = w.get("num_bids")
    try:
        n = int(n) if n is not None else None
    except (TypeError, ValueError):
        n = None
    if n == 1:
        return _mk("SINGLE_BID", w, None,
                   "Only one bid was received for this tender, so there was no price competition.",
                   "इस टेंडर में केवल एक ही बोली आई, इसलिए कीमत पर कोई प्रतिस्पर्धा नहीं हुई।",
                   now)
    return None


def rule_cost_escalation(w: dict, cfg: FlagConfig, now: str) -> Flag | None:
    rev = w.get("revised_value")
    orig = w.get("awarded_value") or w.get("estimated_value")
    if rev is None or not orig or float(orig) <= 0:
        return None
    pct = (float(rev) - float(orig)) / float(orig) * 100.0
    if pct > cfg.escalation_pct:
        sev = "high" if pct > 2 * cfg.escalation_pct else "medium"
        return _mk("COST_ESCALATION", w, None,
                   f"The revised value (Rs {_rs(float(rev))}) is {pct:.0f}% higher than the original value (Rs {_rs(float(orig))}).",
                   f"संशोधित राशि (₹ {_rs(float(rev))}) मूल राशि (₹ {_rs(float(orig))}) से {pct:.0f}% अधिक है।",
                   now, sev)
    return None


def rule_debarred(w: dict, contractors: dict, cfg: FlagConfig, now: str) -> Flag | None:
    cid = w.get("contractor_id")
    c = contractors.get(cid) if cid else None
    if c and c.get("debarred"):
        return _mk("DEBARRED_CONTRACTOR", w, cid,
                   "The contractor firm for this work appears on a public debarment / blacklist (see source link).",
                   "इस काम की ठेकेदार फर्म एक सार्वजनिक प्रतिबंध (डिबारमेंट / ब्लैकलिस्ट) सूची में दर्ज है (स्रोत लिंक देखें)।",
                   now)
    return None


def rule_no_data(w: dict, today: date, cfg: FlagConfig, now: str) -> Flag | None:
    end = _d(w.get("stipulated_end_date"))
    if not end or today <= end or not _is_awarded(w):
        return None
    if w.get("actual_end_date") or _status(w) in {"completed", "cancelled", "in progress"}:
        return None
    return _mk("NO_DATA", w, None,
               "The work was awarded and its stipulated completion date has passed, but no completion information is published.",
               "यह काम आवंटित हुआ था और इसकी निर्धारित समाप्ति तिथि निकल चुकी है, पर पूरा होने की कोई जानकारी प्रकाशित नहीं है।",
               now)


# ------------------------------------------------------------------ cross-work rules

def rule_repeat_contractor(works: list[dict], cfg: FlagConfig, now: str) -> list[Flag]:
    groups: dict[tuple, list[tuple[date, dict]]] = defaultdict(list)
    for w in works:
        cid, div = w.get("contractor_id"), w.get("division_id") or w.get("division_name")
        when = _d(w.get("award_date")) or _d(w.get("nit_date"))
        if cid and div and when:
            groups[(cid, div)].append((when, w))
    out: list[Flag] = []
    window = timedelta(days=cfg.repeat_window_days)
    for (cid, _div), items in groups.items():
        items.sort(key=lambda x: x[0])
        flagged: set = set()
        j = 0
        for i in range(len(items)):
            while items[i][0] - items[j][0] > window:
                j += 1
            count = i - j + 1
            if count > cfg.repeat_n:
                for _, w in items[j:i + 1]:
                    flagged.add(w.get("id"))
        best_count = max((sum(1 for d2, _ in items if 0 <= (d1 - d2).days <= cfg.repeat_window_days) for d1, _ in items), default=0)
        for _, w in items:
            if w.get("id") in flagged:
                out.append(_mk("REPEAT_CONTRACTOR", w, cid,
                               f"The same contractor firm won {best_count} works in this division within 12 months (more than {cfg.repeat_n}).",
                               f"इसी ठेकेदार फर्म ने 12 महीनों में इसी डिवीजन के {best_count} काम जीते ({cfg.repeat_n} से अधिक)।",
                               now))
    return out


def rule_split_work(works: list[dict], cfg: FlagConfig, now: str) -> list[Flag]:
    if not cfg.split_thresholds:
        return []
    margin = cfg.split_margin_pct / 100.0

    def just_below(v) -> float | None:
        if v is None:
            return None
        v = float(v)
        for t in sorted(cfg.split_thresholds):
            if t * (1 - margin) <= v < t:
                return t
        return None

    by_place: dict = defaultdict(list)
    for w in works:
        place = w.get("place_id") or w.get("place_lgd_code") or w.get("place_name")
        val = w.get("estimated_value") if w.get("estimated_value") is not None else w.get("awarded_value")
        th = just_below(val)
        if place and th:
            by_place[(place, th)].append(w)
    out: list[Flag] = []
    window = cfg.split_window_days
    for (_place, th), items in by_place.items():
        if len(items) < cfg.split_min_works:
            continue
        # cluster by title similarity (and date proximity when dates exist)
        used: set = set()
        for i, a in enumerate(items):
            if a.get("id") in used:
                continue
            cluster = [a]
            for b in items[i + 1:]:
                if b.get("id") in used:
                    continue
                sim = fuzz.token_sort_ratio(a.get("title") or "", b.get("title") or "")
                da, db = _d(a.get("nit_date")), _d(b.get("nit_date"))
                close = (da is None or db is None) or abs((da - db).days) <= window
                if sim >= cfg.split_title_similarity and close:
                    cluster.append(b)
            if len(cluster) >= cfg.split_min_works:
                for w in cluster:
                    used.add(w.get("id"))
                    out.append(_mk("SPLIT_WORK", w, None,
                                   f"{len(cluster)} works with nearly the same title in the same place each have a value just below the Rs {_rs(th)} approval limit; the work may have been split.",
                                   f"एक ही स्थान पर लगभग एक जैसे शीर्षक वाले {len(cluster)} काम, प्रत्येक की राशि ₹ {_rs(th)} की स्वीकृति सीमा से थोड़ी कम है; हो सकता है काम को टुकड़ों में बाँटा गया हो।",
                                   now))
    return out


# ------------------------------------------------------------------ engine

def compute_flags(works: list[dict], contractors: dict | None = None, *, today: date | None = None,
                  cfg: FlagConfig | None = None) -> list[Flag]:
    """Recompute all flags from scratch (called on every refresh)."""
    contractors = contractors or {}
    today = today or date.today()
    cfg = cfg or FlagConfig()
    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    flags: list[Flag] = []
    for w in works:
        for f in (
            rule_delayed(w, today, cfg, now),
            rule_retender_risk_cost(w, cfg, now),
            rule_single_bid(w, cfg, now),
            rule_cost_escalation(w, cfg, now),
            rule_debarred(w, contractors, cfg, now),
            rule_no_data(w, today, cfg, now),
        ):
            if f:
                flags.append(f)
    flags += rule_repeat_contractor(works, cfg, now)
    flags += rule_split_work(works, cfg, now)
    # de-duplicate by id
    seen, out = set(), []
    for f in flags:
        if f.id not in seen:
            seen.add(f.id)
            out.append(f)
    return out
