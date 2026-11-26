"""SPPP -- State Public Procurement Portal, https://sppp.rajasthan.gov.in/

Public pages used:
  workordersearch.php          Work orders: winning firm + amount  (contractor link, spec 3.2)
  comparisonchartsearch.php    Comparison charts: number of bids, L1 firm (SINGLE_BID flag)
  debarment_list_public.php    Blacklisted / debarred firms (DEBARRED_CONTRACTOR flag)
  cancelled.php                Cancelled bids
Search forms are plain HTML forms. If a form requires a captcha we stop and log it.
"""
from __future__ import annotations

from ..normalise import clean_text, normalise_firm, parse_amount, parse_date
from ..polite_http import PoliteSession, looks_like_captcha
from .tables import find_tables, get, get_links, table_rows

BASE = "https://sppp.rajasthan.gov.in/"
WORK_ORDERS = BASE + "workordersearch.php"
COMPARISON = BASE + "comparisonchartsearch.php"
DEBARRED = BASE + "debarment_list_public.php"
CANCELLED = BASE + "cancelled.php"


def parse_work_orders(html: str, page_url: str) -> list[dict]:
    out = []
    for t in find_tables(html, ("work order",)) + find_tables(html, ("bidder",)):
        for rec in table_rows(t, page_url):
            firm = get(rec, "bidder name", "firm name", "contractor", "successful bidder", "name of bidder")
            title = get(rec, "subject", "title", "description", "name of work")
            if not (firm or title):
                continue
            links = get_links(rec, "work order", "view", "download", "document")
            out.append({
                "title": title,
                "nib_ref": get(rec, "nib", "ubn", "bid no", "bid id", "reference"),
                "procuring_entity": get(rec, "procuring entity", "department", "pe name"),
                "contractor": clean_text(firm),
                "contractor_norm": normalise_firm(firm),
                "awarded_value": parse_amount(get(rec, "amount", "value", "contract")),
                "award_date": parse_date(get(rec, "work order date", "order date", "date")),
                "source_url": links[0] if links else page_url,
            })
    return _dedupe(out)


def parse_comparison_charts(html: str, page_url: str) -> list[dict]:
    out = []
    for t in find_tables(html, ("bid",)):
        for rec in table_rows(t, page_url):
            title = get(rec, "subject", "title", "description", "name of work")
            n = get(rec, "no of bid", "number of bid", "bids received", "participated")
            if not title:
                continue
            try:
                num_bids = int(n) if n is not None and str(n).strip().isdigit() else None
            except ValueError:
                num_bids = None
            links = get_links(rec, "view", "chart", "download", "document")
            out.append({
                "title": title,
                "nib_ref": get(rec, "nib", "ubn", "bid no", "bid id", "reference"),
                "num_bids": num_bids,
                "l1_firm": get(rec, "l1", "lowest"),
                "l1_amount": parse_amount(get(rec, "l1 amount", "quoted", "amount")),
                "source_url": links[0] if links else page_url,
            })
    return _dedupe(out)


def parse_debarred(html: str, page_url: str = DEBARRED) -> list[dict]:
    """Firm name + debarring entity + period. Personal phone/address columns are dropped (spec 10)."""
    out = []
    for t in find_tables(html, ("firm",)) + find_tables(html, ("bidder",)):
        for rec in table_rows(t, page_url):
            firm = get(rec, "firm name", "name of firm", "bidder name", "name of bidder", "firm")
            if not firm:
                continue
            out.append({
                "firm": clean_text(firm),
                "firm_norm": normalise_firm(firm),
                "debarred_by": get(rec, "procuring entity", "department", "debarred by", "organisation"),
                "from_date": parse_date(get(rec, "from", "start", "debarment date")),
                "to_date": parse_date(get(rec, "to date", "upto", "till", "end")),
                "reason": get(rec, "reason", "remarks"),
                "source_url": page_url,
            })
    return _dedupe(out)


def _dedupe(rows: list[dict]) -> list[dict]:
    seen, out = set(), []
    for r in rows:
        k = tuple(sorted((k, str(v)) for k, v in r.items()))
        if k not in seen:
            seen.add(k)
            out.append(r)
    return out


def _fetch(sess: PoliteSession, url: str, parser):
    r = sess.get(url, allow_captcha_page=True)
    rows = parser(r.text, r.url)
    if not rows and looks_like_captcha(r.text):
        sess.log.add(url, r.status_code, 0, "captcha-gated search; skipped (never bypassed)")
        return []
    if not rows:
        sess.log.add(url, r.status_code, 0, "no rows in server HTML (form POST / JS needed)")
    sess.log.set_records(url, len(rows))
    return rows


def fetch_debarred(sess: PoliteSession) -> list[dict]:
    return _fetch(sess, DEBARRED, parse_debarred)


def fetch_work_orders(sess: PoliteSession) -> list[dict]:
    return _fetch(sess, WORK_ORDERS, parse_work_orders)


def fetch_comparison_charts(sess: PoliteSession) -> list[dict]:
    return _fetch(sess, COMPARISON, parse_comparison_charts)
