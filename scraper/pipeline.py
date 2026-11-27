"""End-to-end pilot / weekly refresh.

    python -m scraper.pipeline --district Kota --out scraper/out/kota \
        [--places path/to/lgd_places.csv] [--contractor-pdf URL ...] [--snapshot shpp=path.md ...]

Steps: fetch (polite) -> normalise -> place match -> contractor match -> flags -> export.
Every fetch, success or failure, goes to source_log. Nothing is invented: a source that
cannot be reached contributes zero rows and a log line explaining why.
"""
from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

from . import export
from . import flags as flagmod
from .match_contractor import ContractorRegistry
from .match_place import district_for_chain, load_district_names, load_division_map, load_places, match_place
from .polite_http import FetchBlocked, PoliteSession
from .source_log import SourceLog
from .sources import eproc, jansoochna, pwd_pdfs, shpp, sppp


def run(district: str, out_dir: Path, places_csv: Path | None = None, contractor_pdfs: list[str] | None = None,
        snapshots: dict[str, Path] | None = None, live: bool = True, proxies: list[str] | None = None) -> dict:
    log = SourceLog()
    sess = PoliteSession(log=log, proxies=list(proxies or []))
    works, debarred, work_orders, charts, registered = [], [], [], [], []
    blocked: list[dict] = []

    def attempt(name, fn):
        try:
            return fn()
        except FetchBlocked as e:
            blocked.append({"source": name, "url": e.url, "reason": e.reason})
            return []

    if live:
        works += attempt("eproc", lambda: eproc.fetch_pwd_tenders(sess, district=None if district.upper() == "ALL" else district.upper()))
        works += attempt("shpp", lambda: shpp.fetch_latest(sess, district=district))
        debarred = attempt("sppp_debarred", lambda: sppp.fetch_debarred(sess))
        work_orders = attempt("sppp_work_orders", lambda: sppp.fetch_work_orders(sess))
        charts = attempt("sppp_comparison", lambda: sppp.fetch_comparison_charts(sess))
        attempt("jansoochna", lambda: [jansoochna.probe(sess)])
        for url in contractor_pdfs or []:
            registered += attempt("pwd_pdfs", lambda u=url: pwd_pdfs.fetch_contractor_pdf(sess, u))

    # Indexed / manually saved copies of PUBLIC pages (used when the runner cannot reach the host).
    for name, path in (snapshots or {}).items():
        text = Path(path).read_text(encoding="utf-8")
        if name == "shpp":
            rows = shpp.parse_markdown_snapshot(text, district=None)
            for w in rows:
                w.extra_source_urls.append(f"snapshot:{Path(path).name}")
            log.add(shpp.HOME, None, len(rows), f"from saved copy {Path(path).name} (host unreachable live)")
            works += rows
        elif name == "eproc_results":
            log.add(eproc.BASE, None, 0, f"results page saved by owner: {Path(path).name}")

    # --- place + division matching
    places = load_places(places_csv) if places_csv and places_csv.exists() else []
    # Candidate districts: from the place list, else all 41 Rajasthan districts. Using only the
    # target district made zone names like "ACE - KOTA" (which covers Bundi/Baran/Jhalawar too)
    # assign every zone tender to Kota.
    districts = sorted({p.district for p in places if p.district}) or load_district_names() or [district]
    div_map = load_division_map()
    for w in works:
        if not w.district:
            d, _conf = district_for_chain(f"{w.org_chain or ''} {w.division_name or ''}", districts, div_map)
            w.district = d
        if places:
            m = match_place(w.title, places, district=w.district)
            if m:
                w.place_name, w.place_lgd_code, w.place_confidence = m.place.name_en, m.place.lgd_code, m.confidence

    # --- contractors
    reg = ContractorRegistry(registered)
    for wo in work_orders:
        reg.resolve(wo.get("contractor"), wo.get("source_url"))
    reg.mark_debarred(debarred)
    wo_by_ref = {wo["nib_ref"]: wo for wo in work_orders if wo.get("nib_ref")}
    ch_by_ref = {c["nib_ref"]: c for c in charts if c.get("nib_ref")}
    for w in works:
        wo = wo_by_ref.get(w.nit_ref or "") or wo_by_ref.get(w.tender_id or "")
        if wo:
            c, _ = reg.resolve(wo["contractor"], wo["source_url"])
            if c:
                w.contractor_id, w.contractor_name = c.id, c.display_name
            w.awarded_value = w.awarded_value or wo.get("awarded_value")
            w.award_date = w.award_date or wo.get("award_date")
            w.extra_source_urls.append(wo["source_url"])
            if w.status in (None, "Tendered"):
                w.status = "Awarded"
        ch = ch_by_ref.get(w.nit_ref or "") or ch_by_ref.get(w.tender_id or "")
        if ch and ch.get("num_bids") is not None:
            w.num_bids = ch["num_bids"]
            w.extra_source_urls.append(ch["source_url"])

    # Kota-only filter for the pilot output
    # district="ALL" keeps every work that resolved to a district.
    if district.upper() == "ALL":
        in_district = [w for w in works if w.district]
    else:
        in_district = [w for w in works if (w.district or "").lower() == district.lower()
                       or (not w.district and district.lower() in (w.title or "").lower())]

    work_dicts = [w.to_dict() for w in in_district]
    contractors = [c.to_dict() for c in reg.all()]
    cmap = {c["id"]: c for c in contractors}
    flag_dicts = [f.to_dict() for f in flagmod.compute_flags(work_dicts, cmap)]

    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    summary = {
        "district": district,
        "run_at": now,
        "works_total_parsed": len(works),
        "works_in_district": len(work_dicts),
        "works_with_source_url": sum(1 for w in work_dicts if w.get("source_url")),
        "works_place_matched": sum(1 for w in work_dicts if w.get("place_lgd_code")),
        "works_awarded": sum(1 for w in work_dicts if w.get("contractor_id")),
        "contractors": len(contractors),
        "debarred_rows": len(debarred),
        "flags": len(flag_dicts),
        "blocked": blocked,
        "place_list_loaded": len(places),
    }
    export.write_outputs(out_dir, works=work_dicts, contractors=contractors, flags=flag_dicts,
                         extra={"all_works_parsed": [w.to_dict() for w in works], "debarred": debarred})
    (out_dir / "app_bundle.json").write_text(json.dumps(export.app_bundle(work_dicts, contractors, flag_dicts,
                                             district=district, generated_at=now), ensure_ascii=False, default=str), encoding="utf-8")
    log.write(out_dir)
    (out_dir / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False), encoding="utf-8")
    return summary


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--district", default="Kota")
    ap.add_argument("--out", default="scraper/out/kota")
    ap.add_argument("--places", default=None)
    ap.add_argument("--contractor-pdf", action="append", default=[])
    ap.add_argument("--snapshot", action="append", default=[], help="name=path, e.g. shpp=shpp_home.md")
    ap.add_argument("--no-live", action="store_true")
    ap.add_argument("--proxies-file", default=None, help="one proxy URL per line; used only for *.rajasthan.gov.in public GETs")
    a = ap.parse_args()
    snaps = dict(s.split("=", 1) for s in a.snapshot)
    s = run(a.district, Path(a.out), Path(a.places) if a.places else None, a.contractor_pdf,
            {k: Path(v) for k, v in snaps.items()}, live=not a.no_live,
            proxies=[l.strip() for l in open(a.proxies_file) if l.strip() and not l.startswith('#')] if a.proxies_file else None)
    print(json.dumps(s, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
