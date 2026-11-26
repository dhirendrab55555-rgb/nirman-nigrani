"""Jan Soochna Portal -- https://jansoochna.rajasthan.gov.in/

Suo-motu disclosures under RTI Sec 4(2). The PWD section may expose works per area.
The portal is believed to load its data tables client-side (unverified: unreachable during the pilot).
This module therefore (1) probes the public landing page and logs whether data is in the
server HTML, and (2) parses any table it is given (e.g. a public report page or an
export the owner downloaded). It never logs in and never submits captcha-protected forms.
"""
from __future__ import annotations

from ..normalise import Work, classify_category, parse_amount, parse_date
from ..polite_http import PoliteSession
from .tables import find_tables, get, get_links, table_rows

HOME = "https://jansoochna.rajasthan.gov.in/"
SOURCE = "jansoochna"


def probe(sess: PoliteSession) -> dict:
    r = sess.get(HOME, allow_captcha_page=True)
    has_tables = bool(find_tables(r.text, ("work",)))
    note = "server HTML has work tables" if has_tables else "needs_js: data loaded client-side; Playwright required"
    sess.log.add(r.url, r.status_code, 0, note)
    return {"url": r.url, "status": r.status_code, "has_tables": has_tables}


def parse_works_table(html: str, page_url: str, *, district: str | None = None) -> list[Work]:
    out = []
    for t in find_tables(html, ("work",)):
        for rec in table_rows(t, page_url):
            title = get(rec, "name of work", "work name", "work")
            if not title:
                continue
            dist = get(rec, "district")
            if district and dist and district.lower() not in dist.lower():
                continue
            links = get_links(rec, "name of work", "work")
            out.append(Work(
                source=SOURCE,
                source_url=links[0] if links else page_url,
                title=title,
                district=dist,
                place_name=get(rec, "gram panchayat", "village", "town", "block"),
                estimated_value=parse_amount(get(rec, "sanction", "estimated", "amount")),
                stipulated_end_date=parse_date(get(rec, "completion", "end date")),
                category=classify_category(title),
            ))
    return out
