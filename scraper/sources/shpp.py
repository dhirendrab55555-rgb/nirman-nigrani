"""SHPP -- Single Holistic Procurement Portal, https://shpp.rajasthan.gov.in/

All new state tenders from 01-10-2026. The home page shows a public "Latest Bids" table
(S.No, Title, Department, UBN, Location, Category, Publish Date, Submission End Date,
Published At). Some pages need SSO login: those are detected and skipped.
If the table turns out to be rendered client-side, the HTML fetch returns no rows and the run
logs `needs_js` (then use Playwright, on public pages only). Unverified live: host unreachable in the pilot.
"""
from __future__ import annotations

from datetime import datetime, timezone

from ..normalise import Work, classify_category, derive_status, is_risk_cost_title, parse_date
from ..polite_http import PoliteSession
from .tables import find_tables, get, get_links, markdown_tables, table_rows

HOME = "https://shpp.rajasthan.gov.in/"
SOURCE = "shpp"
PWD_MARKERS = ("public works department", "pwd")


def _is_pwd(dept: str | None, ubn: str | None) -> bool:
    d = (dept or "").lower()
    return any(m in d for m in PWD_MARKERS) or (ubn or "").upper().startswith("PWD")


def _rows_to_works(rows: list[dict], page_url: str, *, district: str | None, pwd_only: bool) -> list[Work]:
    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    out = []
    for rec in rows:
        title = get(rec, "title")
        if not title:
            continue
        dept = get(rec, "department")
        ubn = get(rec, "ubn")
        loc = get(rec, "location")
        if pwd_only and not _is_pwd(dept, ubn):
            continue
        if district and district.lower() not in f"{title} {loc or ''}".lower():
            continue
        cancelled = title.lower().startswith("cancellation of")
        links = get_links(rec, "title")
        out.append(Work(
            source=SOURCE,
            source_url=links[0] if links else page_url,
            title=title,
            tender_id=ubn if ubn and ubn != "-" else None,
            department=dept,
            division_name=loc if loc and loc != "-" else None,
            nit_date=parse_date(get(rec, "publish date")),
            category=classify_category(title),
            status=derive_status(cancelled=cancelled, retender=is_risk_cost_title(title)),
            last_seen_at=now,
            extra_source_urls=[page_url] if links else [],
        ))
    return out


def parse_latest_bids(html: str, page_url: str = HOME, *, district: str | None = None, pwd_only: bool = True) -> list[Work]:
    rows = []
    for t in find_tables(html, ("title", "department", "ubn")):
        rows.extend(table_rows(t, page_url))
    return _rows_to_works(rows, page_url, district=district, pwd_only=pwd_only)


def parse_markdown_snapshot(md: str, page_url: str = HOME, *, district: str | None = None, pwd_only: bool = True) -> list[Work]:
    """Same, for an indexed markdown copy of the public page (used when the host is unreachable
    from the runner). Records keep the original page URL as source_url."""
    rows = []
    for t in markdown_tables(md):
        if t and any("ubn" in k for k in t[0]):
            rows.extend(t)
    return _rows_to_works(rows, page_url, district=district, pwd_only=pwd_only)


def fetch_latest(sess: PoliteSession, *, district: str | None = "Kota") -> list[Work]:
    r = sess.get(HOME, allow_captcha_page=True)
    works = parse_latest_bids(r.text, r.url, district=district)
    all_rows = parse_latest_bids(r.text, r.url, district=None, pwd_only=False)
    if not all_rows:
        sess.log.add(r.url, r.status_code, 0, "needs_js: Latest Bids table not in server HTML")
    sess.log.set_records(HOME, len(works))
    return works
