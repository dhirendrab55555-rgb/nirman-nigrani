"""Load a pipeline output folder into Supabase (service-role key from env only).

    SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... python -m scraper.load_supabase data_out/run

Order: divisions -> contractors -> works -> flags (replaced for the loaded works) -> source_log -> refresh_meta.
Place ids are resolved from place.lgd_code (load LGD places into `place` first; see docs/runbook.md).
"""
from __future__ import annotations

import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

import requests

from .export import supabase_upsert

WORK_TABLE_COLS = {
    "id", "source", "source_url", "extra_source_urls", "tender_id", "nit_ref", "title", "description", "department",
    "division_id", "org_chain", "place_id", "place_confidence", "category", "estimated_value", "awarded_value",
    "revised_value", "nit_date", "bid_open_date", "award_date", "stipulated_end_date", "actual_end_date", "status",
    "contractor_id", "num_bids", "last_seen_at",
}


def _hdr(prefer: str = "return=representation") -> dict:
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    return {"apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json", "Prefer": prefer}


def _url(path: str) -> str:
    return f"{os.environ['SUPABASE_URL']}/rest/v1/{path}"


def main(out_dir: str) -> None:
    d = Path(out_dir)
    works = json.loads((d / "works.json").read_text(encoding="utf-8"))
    contractors = json.loads((d / "contractors.json").read_text(encoding="utf-8"))
    flags = json.loads((d / "flags.json").read_text(encoding="utf-8"))
    log = json.loads((d / "source_log.json").read_text(encoding="utf-8"))

    # divisions
    names = sorted({w["division_name"] for w in works if w.get("division_name")})
    div_ids: dict[str, int] = {}
    if names:
        r = requests.post(_url("division?on_conflict=name"), headers=_hdr("resolution=merge-duplicates,return=representation"),
                          data=json.dumps([{"name": n} for n in names]), timeout=60)
        r.raise_for_status()
        div_ids = {row["name"]: row["id"] for row in r.json()}

    # places by LGD code
    codes = sorted({w["place_lgd_code"] for w in works if w.get("place_lgd_code")})
    place_ids: dict[str, int] = {}
    for i in range(0, len(codes), 200):
        chunk = ",".join(codes[i:i + 200])
        r = requests.get(_url(f"place?select=id,lgd_code&lgd_code=in.({chunk})"), headers=_hdr(), timeout=60)
        r.raise_for_status()
        place_ids.update({row["lgd_code"]: row["id"] for row in r.json()})

    supabase_upsert("contractor", [{k: c.get(k) for k in ("id", "normalised_name", "display_name", "registration_no", "class",
                                                            "debarred", "debar_source_url", "source_url")} for c in contractors
                                   if c.get("source_url")])
    rows = []
    for w in works:
        w = dict(w)
        w["division_id"] = div_ids.get(w.get("division_name"))
        w["place_id"] = place_ids.get(w.get("place_lgd_code"))
        rows.append({k: v for k, v in w.items() if k in WORK_TABLE_COLS})
    supabase_upsert("work", rows)

    ids = [w["id"] for w in works]
    for i in range(0, len(ids), 200):
        requests.delete(_url(f"flag?work_id=in.({','.join(ids[i:i + 200])})"), headers=_hdr("return=minimal"), timeout=60).raise_for_status()
    supabase_upsert("flag", [{k: f[k] for k in ("id", "work_id", "contractor_id", "code", "severity", "reason_en", "reason_hi", "computed_at")}
                             for f in flags])
    requests.post(_url("source_log"), headers=_hdr("return=minimal"),
                  data=json.dumps([{k: e[k] for k in ("url", "fetched_at", "http_status", "records_found", "notes")} for e in log]),
                  timeout=60).raise_for_status()
    supabase_upsert("refresh_meta", [{"key": "last_refresh", "value": datetime.now(timezone.utc).date().isoformat()}], on_conflict="key")
    print(f"loaded {len(rows)} works, {len(contractors)} contractors, {len(flags)} flags")


if __name__ == "__main__":
    main(sys.argv[1])
