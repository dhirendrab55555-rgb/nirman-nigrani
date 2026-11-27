"""Tests for normalisation, parsers, matching and the polite HTTP client.
HTML fixtures under tests/fixtures are SYNTHETIC and only mimic each portal's table layout."""
from pathlib import Path

import pytest
import requests

from scraper import normalise as n
from scraper.match_contractor import ContractorRegistry
from scraper.match_place import Place, candidate_tokens, district_for_chain, match_place
from scraper.polite_http import FetchBlocked, PoliteSession, looks_like_captcha
from scraper.source_log import SourceLog
from scraper.sources import eproc, pwd_pdfs, shpp, sppp

FX = Path(__file__).parent / "fixtures"


# ---------------------------------------------------------------- normalise

@pytest.mark.parametrize("raw,expected", [
    ("M/s. Sharma Constructions Pvt. Ltd.", "sharma constructions"),
    ("M/S SHARMA CONSTRUCTIONS PVT LTD", "sharma constructions"),
    ("Sharma & Sons", "sharma and sons"),
    ("  m/s  Ram  Builders, ", "ram builders"),
    (None, None),
])
def test_normalise_firm(raw, expected):
    assert n.normalise_firm(raw) == expected


@pytest.mark.parametrize("raw,expected", [
    ("12-Nov-2026 05:00 PM", "2026-11-12"), ("12-11-2026", "2026-11-12"), ("12/11/2026", "2026-11-12"),
    ("2026-11-12", "2026-11-12"), ("-", None), ("garbage", None), (None, None),
])
def test_parse_date(raw, expected):
    assert n.parse_date(raw) == expected


@pytest.mark.parametrize("raw,expected", [
    ("12,34,567.00", 1234567.0), ("Rs. 45.5 Lakh", 4550000.0), ("1.2 Cr", 12000000.0), ("₹ 3,00,000", 300000.0),
    ("NA", None), (None, None),
])
def test_parse_amount(raw, expected):
    assert n.parse_amount(raw) == pytest.approx(expected) if expected else n.parse_amount(raw) is None


def test_classify_and_risk_cost():
    assert n.classify_category("Construction of One Class Room in Govt. Sr. Sec. School") == "school"
    assert n.classify_category("Strengthening of BT road km 0/0 to 5/0") == "road"
    assert n.classify_category("Supply of something") == "other"
    assert n.is_risk_cost_title("Remaining work at Risk and Cost")


def test_division_from_chain():
    chain = "PWD - CE AND AS||ACE-KOTA||SE-KOTA||EE-PWD DN. SANGOD"
    assert n.division_from_chain(chain) == "EE-PWD DN. SANGOD"


# ---------------------------------------------------------------- eproc

def test_eproc_title_cell():
    p = eproc.parse_title_cell("[Construction of CC Road] [NIT-05/2026-27] [2026_PWD_512345_1]")
    assert p == {"title": "Construction of CC Road", "nit_ref": "NIT-05/2026-27", "tender_id": "2026_PWD_512345_1"}


def test_eproc_org_list_and_tender_list():
    html = (FX / "eproc_org_list.html").read_text(encoding="utf-8")
    orgs = eproc.parse_org_list(html)
    pwd = [o for o in orgs if o["organisation"] == "PWD - CE AND AS"][0]
    assert pwd["count"] == 3 and pwd["url"].startswith("https://eproc.rajasthan.gov.in/nicgep/app?component=")

    html = (FX / "eproc_tender_list.html").read_text(encoding="utf-8")
    url = "https://eproc.rajasthan.gov.in/nicgep/app?page=X"
    works = eproc.parse_tender_list(html, url)
    assert len(works) == 3
    kota = eproc.parse_tender_list(html, url, district_filter="KOTA")
    assert len(kota) == 2
    w = kota[0]
    assert w.tender_id == "2026_PWD_000001_1" and w.nit_date == "2026-11-12" and w.source_url
    assert w.division_name.startswith("EE")
    assert eproc.next_page_url(html, url) is not None


# ---------------------------------------------------------------- shpp / sppp / pdf

def test_shpp_html_and_markdown():
    html = (FX / "shpp_latest.html").read_text(encoding="utf-8")
    ws = shpp.parse_latest_bids(html, district=None)
    assert [x.tender_id for x in ws] == ["PWD2627WSOB00001"]  # non-PWD row dropped
    md = "|S.No |Title |Department |UBN |Location |Category |Publish Date |Submission End Date |Published At |\n" \
         "| --- | --- | --- | --- | --- | --- | --- | --- | --- |\n" \
         "|1 |Painting work Kota |CE Public Works Department |PWD2627WSOB1 |\\- |\\- |10-10-2026 |21-10-2026 |SPPP |\n" \
         "|2 |Food |Women Dept |G/1 |\\- |Goods |10-10-2026 |16-10-2026 |SHPP |\n"
    ws = shpp.parse_markdown_snapshot(md)
    assert len(ws) == 1 and ws[0].nit_date == "2026-10-10" and ws[0].division_name is None


def test_sppp_parsers():
    html = (FX / "sppp_tables.html").read_text(encoding="utf-8")
    deb = sppp.parse_debarred(html)
    assert deb and deb[0]["firm_norm"] == "example infra" and "mobile" not in deb[0]
    wo = sppp.parse_work_orders(html, sppp.WORK_ORDERS)
    assert any(r["contractor_norm"] == "example infra" and r["awarded_value"] == 1250000.0 for r in wo)


def test_pwd_pdf_table_parser_drops_personal_columns():
    tables = [[["S.No", "Name of Firm", "Proprietor", "Mobile No", "Address", "Registration No", "Class", "District"],
               ["1", "M/s Example Infra", "X", "9999999999", "Somewhere", "A-123", "AA", "Kota"]]]
    rows = pwd_pdfs.parse_contractor_tables(tables, "https://example.invalid/list.pdf")
    assert rows == [{"display_name": "M/s Example Infra", "normalised_name": "example infra", "registration_no": "A-123",
                     "class": "AA", "district": "Kota", "source_url": "https://example.invalid/list.pdf"}]


# ---------------------------------------------------------------- matching

PLACES = [
    Place("1001", "Teekri", None, "village", "Kathumar", "Alwar"),
    Place("2001", "Sangod", "सांगोद", "town", "Sangod", "Kota"),
    Place("2002", "Kanwas", None, "town", "Kanwas", "Kota"),
]


def test_place_match_from_title():
    m = match_place("Construction of One Class Room Govt. Sr. Sec. School Teekri Block-Kathumar", PLACES)
    assert m and m.place.lgd_code == "1001" and 0 < m.confidence <= 1
    m = match_place("CC road in Sangodd town", PLACES, district="Kota")  # typo tolerated
    assert m and m.place.name_en == "Sangod"
    assert match_place("Repair of office building", PLACES) is None
    assert "Teekri" in candidate_tokens("School Teekri Block-Kathumar")


def test_district_for_chain():
    assert district_for_chain("PWD - CE AND AS||ACE-KOTA||SE-KOTA||EE DN SANGOD", ["Kota", "Alwar"]) == ("Kota", 0.9)
    assert district_for_chain("EE PWD DN. KATHUMAR", ["Kota", "Alwar"], {"KATHUMAR": "Alwar"}) == ("Alwar", 1.0)
    assert district_for_chain(None, ["Kota"]) == (None, 0.0)


def test_contractor_registry():
    reg = ContractorRegistry([{"display_name": "M/s Example Infra Pvt Ltd", "registration_no": "A-1", "class": "AA"}])
    c, score = reg.resolve("EXAMPLE INFRA PRIVATE LIMITED")
    assert score == 1.0 and c.registration_no == "A-1"
    c2, s2 = reg.resolve("Example Infraa")
    assert c2.id == c.id and s2 >= 0.92
    c3, s3 = reg.resolve("Totally Different Co")
    assert s3 == 0.0 and c3.id != c.id
    assert reg.mark_debarred([{"firm": "M/S EXAMPLE INFRA", "source_url": "u"}]) == 1 and c.debarred


# ---------------------------------------------------------------- polite http

class FakeResp:
    def __init__(self, status=200, text="", url="https://x.test/"):
        self.status_code, self.text, self.url, self.content = status, text, url, text.encode()


def test_rate_limit_robots_captcha_login(monkeypatch):
    calls, sleeps = [], []
    pages = {
        "https://x.test/robots.txt": FakeResp(200, "User-agent: *\nDisallow: /private\n"),
        "https://x.test/a": FakeResp(200, "<table></table>"),
        "https://x.test/b": FakeResp(200, "<input name='captchaText'> Enter Captcha"),
        "https://x.test/c": FakeResp(200, "<input type=\"password\">"),
    }

    def fake_request(method, url, **kw):
        calls.append(url)
        return pages[url]

    monkeypatch.setattr("time.sleep", lambda s: sleeps.append(s))
    log = SourceLog()
    s = PoliteSession(log=log)
    monkeypatch.setattr(s.session, "request", fake_request)
    monkeypatch.setattr(s.session, "get", lambda url, **kw: fake_request("GET", url))
    assert s.get("https://x.test/a").status_code == 200
    with pytest.raises(FetchBlocked) as e:
        s.get("https://x.test/private/z")
    assert e.value.reason == "robots_disallow_or_unreachable"
    with pytest.raises(FetchBlocked) as e:
        s.get("https://x.test/b")
    assert e.value.reason == "captcha_required"
    with pytest.raises(FetchBlocked) as e:
        s.get("https://x.test/c")
    assert e.value.reason == "login_required"
    assert sleeps and all(x <= 2.0 for x in sleeps)  # waited between same-host hits
    assert any("captcha" in en.notes for en in log.entries)


def test_unreachable_host_logged(monkeypatch):
    log = SourceLog()
    s = PoliteSession(log=log)

    def boom(*a, **k):
        raise requests.ConnectionError("reset")

    monkeypatch.setattr(s.session, "get", boom)
    monkeypatch.setattr(s.session, "request", boom)
    monkeypatch.setattr("time.sleep", lambda s: None)
    with pytest.raises(FetchBlocked):
        s.get("https://y.test/page")
    assert "robots.txt unreachable" in log.entries[0].notes


def test_min_interval_cannot_be_lowered():
    with pytest.raises(ValueError):
        PoliteSession(log=SourceLog(), min_interval_s=0.5)


def test_captcha_detector():
    assert looks_like_captcha("Provide Captcha and click on Search")
    assert not looks_like_captcha("<table><tr><td>ok</td></tr></table>")


def test_proxy_rotates_only_for_rajasthan_hosts(monkeypatch):
    log = SourceLog()
    s = PoliteSession(log=log, proxies=["http://p1:1", "http://p2:2"])
    seen = []

    class R:
        status_code = 404
        text = ""
        url = ""

    def req(method, url, **kw):
        seen.append((url, kw.get("proxies"), kw.get("verify")))
        if kw.get("proxies", {}).get("https") == "http://p1:1":
            raise requests.ConnectionError("dead")
        return R()

    monkeypatch.setattr(s.session, "request", req)
    monkeypatch.setattr("time.sleep", lambda s: None)
    s.get("https://eproc.rajasthan.gov.in/x")
    assert seen[0][1]["https"] == "http://p1:1" and seen[1][1]["https"] == "http://p2:2"
    assert all(v is True for _, _, v in seen)
    seen.clear()
    s.get("https://example.org/y")
    assert all(p is None for _, p, _ in seen)
