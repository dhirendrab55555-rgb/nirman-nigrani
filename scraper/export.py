"""Write cleaned outputs (JSON + CSV + Parquet) and optionally upsert into Supabase.

Supabase credentials come ONLY from env vars:
  SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY   (GitHub / Kaggle secrets; never committed)
"""
from __future__ import annotations

import json
import os
from pathlib import Path

import pandas as pd
import requests

WORK_COLUMNS = [
    "id", "source", "source_url", "tender_id", "nit_ref", "title", "description", "department", "division_name",
    "org_chain", "district", "place_name", "place_lgd_code", "place_confidence", "category", "estimated_value",
    "awarded_value", "revised_value", "nit_date", "bid_open_date", "award_date", "stipulated_end_date",
    "actual_end_date", "status", "contractor_name", "contractor_id", "num_bids", "last_seen_at",
]


def write_outputs(out_dir: Path, *, works: list[dict], contractors: list[dict], flags: list[dict], extra: dict | None = None) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = {}
    for name, rows in (("works", works), ("contractors", contractors), ("flags", flags), *((extra or {}).items())):
        jp = out_dir / f"{name}.json"
        jp.write_text(json.dumps(rows, indent=2, ensure_ascii=False, default=str), encoding="utf-8")
        df = pd.DataFrame(rows)
        if name == "works" and not df.empty:
            df = df[[c for c in WORK_COLUMNS if c in df.columns] + [c for c in df.columns if c not in WORK_COLUMNS]]
        df.to_csv(out_dir / f"{name}.csv", index=False)
        try:
            if not df.empty:
                df.astype({c: "string" for c in df.columns if df[c].dtype == object}).to_parquet(out_dir / f"{name}.parquet", index=False)
        except Exception:  # pyarrow missing on some runners: JSON/CSV are canonical
            pass
        paths[name] = str(jp)
    return paths


def app_bundle(works: list[dict], contractors: list[dict], flags: list[dict], *, district: str, generated_at: str) -> dict:
    """Compact JSON the Flutter app can cache offline for one district."""
    return {"schema": 1, "district": district, "generated_at": generated_at,
            "works": works, "contractors": contractors, "flags": flags}


def supabase_upsert(table: str, rows: list[dict], *, on_conflict: str = "id", chunk: int = 500) -> int:
    url = os.environ.get("SUPABASE_URL")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    if not url or not key:
        raise RuntimeError("SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY not set (keep them in secrets, never in git)")
    headers = {"apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json",
               "Prefer": "resolution=merge-duplicates,return=minimal"}
    n = 0
    for i in range(0, len(rows), chunk):
        part = rows[i:i + chunk]
        r = requests.post(f"{url}/rest/v1/{table}?on_conflict={on_conflict}", headers=headers,
                          data=json.dumps(part, default=str), timeout=60)
        r.raise_for_status()
        n += len(part)
    return n
