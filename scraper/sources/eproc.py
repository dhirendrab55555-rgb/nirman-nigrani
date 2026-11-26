"""eProcurement Rajasthan (NIC GePNIC) -- https://eproc.rajasthan.gov.in/nicgep/app

Public, captcha-free entry point (verified 2026-11 via an indexed copy of the page):
  FrontEndTendersByOrganisation  -> organisation list with tender counts (no captcha)
  click the count for "PWD - CE AND AS" -> tender list (paged, "Next >" link)

Captcha-gated (NEVER bypassed, we skip and log): Active Tenders search, Advanced Search,
Results of Tenders, Tenders in Archive, Tenders by Location. Data from those must come
from the owner downloading results manually, from SPPP work orders, or from RTI.

The site is reported to stop accepting new tenders after 30-09-2026 (SHPP takes over)
and to stay open until 31-03-2027; run the archive capture before then.
"""
from __future__ import annotations

import re
from datetime import datetime, timezone

from ..normalise import Work, classify_category, clean_text, derive_status, division_from_chain, is_risk_cost_title, parse_date
from ..polite_http import FetchBlocked, PoliteSession, looks_like_captcha
from .tables import find_tables, get, get_links, table_rows

BASE = "https://eproc.rajasthan.gov.in/nicgep/app"
ORG_PAGE = BASE + "?page=FrontEndTendersByOrganisation&service=page"
PWD_ORG_NAME = "PWD - CE AND AS"
SOURCE = "eproc"

_TENDER_ID = re.compile(r"\b(20\d{2}_[A-Z0-9]+_\d+_\d+)\b")
_BRACKETS = re.compile(r"\[([^\[\]]+)\]")


def parse_title_cell(text: str) -> dict:
    """GePNIC title cell: "[Title] [Ref No][2026_PWD_512345_1]" -> parts."""
    text = clean_text(text) or ""
    parts = _BRACKETS.findall(text)
    tender_id = None
    m = _TENDER_ID.search(text)
    if m:
        tender_id = m.group(1)
    title, ref = None, None
    rest = [p for p in parts if p.strip() != tender_id]
    if rest:
        title = clean_text(rest[0])
        if len(rest) > 1:
            ref = clean_text(rest[1])
    if title is None:
        title = clean_text(_BRACKETS.sub("", text)) or text
    return {"title": title, "nit_ref": ref, "tender_id": tender_id}


def parse_org_list(html: str, base_url: str = ORG_PAGE) -> list[dict]:
    """Organisation name -> tender count + DirectLink url."""
    out = []
    for t in find_tables(html, ("organisation name", "tender count")):
        for rec in table_rows(t, base_url):
            name = get(rec, "organisation name")
            cnt = get(rec, "tender count")
            links = get_links(rec, "tender count")
            if name:
                out.append({"organisation": name, "count": int(cnt) if cnt and cnt.isdigit() else None,
                            "url": links[0] if links else None})
    return out


def parse_tender_list(html: str, page_url: str, *, district_filter: str | None = None) -> list[Work]:
    """Parse a GePNIC tender list table into Work records."""
    works: list[Work] = []
    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    for t in find_tables(html, ("title", "organisation chain")):
        for rec in table_rows(t, page_url):
            cell = get(rec, "title and ref", "title")
            if not cell:
                continue
            parts = parse_title_cell(cell)
            chain = get(rec, "organisation chain")
            if district_filter and district_filter.lower() not in f"{chain} {parts['title']}".lower():
                continue
            links = get_links(rec, "title and ref", "title")
            title = parts["title"]
            w = Work(
                source=SOURCE,
                source_url=links[0] if links else page_url,
                title=title,
                tender_id=parts["tender_id"],
                nit_ref=parts["nit_ref"],
                org_chain=chain,
                division_name=division_from_chain(chain),
                nit_date=parse_date(get(rec, "published date", "e published")),
                bid_open_date=parse_date(get(rec, "opening date")),
                category=classify_category(title),
                status=derive_status(retender=is_risk_cost_title(title)),
                last_seen_at=now,
            )
            if links and page_url not in w.extra_source_urls:
                w.extra_source_urls.append(page_url)
            works.append(w)
    return works


def next_page_url(html: str, page_url: str) -> str | None:
    from urllib.parse import urljoin

    from bs4 import BeautifulSoup

    soup = BeautifulSoup(html, "lxml")
    a = soup.find("a", id=re.compile("linkFwd", re.I)) or soup.find("a", string=re.compile(r"Next\s*>", re.I))
    return urljoin(page_url, a["href"]) if a and a.get("href") else None


def fetch_pwd_tenders(sess: PoliteSession, *, district: str | None = "KOTA", max_pages: int = 30) -> list[Work]:
    """Crawl the captcha-free 'Tenders by Organisation' path for PWD."""
    r = sess.get(ORG_PAGE, allow_captcha_page=True)  # page carries an (unused) search captcha; we only read the list
    orgs = parse_org_list(r.text, r.url)
    sess.log.set_records(ORG_PAGE, len(orgs))
    pwd = next((o for o in orgs if o["organisation"].strip().upper() == PWD_ORG_NAME), None)
    if not pwd or not pwd["url"]:
        sess.log.add(ORG_PAGE, r.status_code, 0, f"'{PWD_ORG_NAME}' not found on organisation list")
        return []
    url, works, seen = pwd["url"], [], set()
    for _ in range(max_pages):
        if not url or url in seen:
            break
        seen.add(url)
        try:
            # GePNIC pages embed a search form with a captcha field; we never fill it.
            # We only read the public list rendered below it. A page with no list is logged as gated.
            page = sess.get(url, allow_captcha_page=True)
        except FetchBlocked:
            break
        batch = parse_tender_list(page.text, page.url, district_filter=district)
        all_rows = parse_tender_list(page.text, page.url)
        if not all_rows and looks_like_captcha(page.text):
            sess.log.add(url, page.status_code, 0, "captcha-gated: list not shown without captcha; skipped")
            break
        sess.log.set_records(url, len(batch))
        works.extend(batch)
        url = next_page_url(page.text, page.url)
    return works


CAPTCHA_GATED = {
    "active_tenders": BASE + "?page=FrontEndLatestActiveTenders&service=page",
    "results_of_tenders": BASE + "?page=ResultOfTenders&service=page",
    "archive": BASE + "?page=FrontEndTendersInArchive&service=page",
    "by_location": BASE + "?page=FrontEndTendersByLocation&service=page",
    "advanced_search": BASE + "?page=FrontEndAdvancedSearch&service=page",
}


def parse_results_page(html: str, page_url: str) -> list[dict]:
    """Parser for a 'Results of Tenders' / AOC page that the OWNER saved manually from a browser
    (the live page is captcha-gated). Returns tender_id, stage, contractor, contract value."""
    out = []
    for t in find_tables(html, ("tender id",)):
        for rec in table_rows(t, page_url):
            tid = get(rec, "tender id")
            if not tid:
                continue
            out.append({
                "tender_id": tid,
                "title": get(rec, "title", "work description"),
                "stage": get(rec, "stage", "status"),
                "contractor": get(rec, "bidder name", "contractor", "firm", "awarded to"),
                "awarded_value": get(rec, "contract value", "awarded value", "value"),
                "num_bids": get(rec, "no of bids", "bids received", "number of bids"),
                "award_date": get(rec, "aoc date", "award date", "date of contract"),
                "source_url": page_url,
            })
    return out
