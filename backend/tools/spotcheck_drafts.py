"""P4 acceptance helper: call the deployed rti_draft function for 20 real works and check that
no number in any draft is absent from its input (spec 11, P4).

    SUPABASE_URL=... SUPABASE_ANON_KEY=... python backend/tools/spotcheck_drafts.py scraper/out/kota/works.json

Keys come from env vars only. Prints a pass/fail table; exit code 1 if any draft fails.
"""
import json
import os
import random
import re
import sys

import requests

QUESTIONS_EN = [
    "Certified copy of the work order and agreement (with BOQ).",
    "Administrative and technical sanction, with sanctioned amount.",
    "Completion certificate, or reasons for delay and any extension granted.",
]
ALLOWED = {"2005", "10", "30", "90"}


def nums(s):
    return set(re.findall(r"\d+(?:\.\d+)?", s.replace(",", "")))


def main(path, n=20):
    url, key = os.environ["SUPABASE_URL"], os.environ["SUPABASE_ANON_KEY"]
    works = json.load(open(path, encoding="utf-8"))
    random.seed(1)
    sample = random.sample(works, min(n, len(works)))
    bad = 0
    for w in sample:
        lang = random.choice(["hi", "en"])
        body = {"work": w, "questions": QUESTIONS_EN, "language": lang, "fee_mode": "fee"}
        r = requests.post(f"{url}/functions/v1/rti_draft", json=body, timeout=90,
                          headers={"Authorization": f"Bearer {key}", "apikey": key})
        text = (r.json() or {}).get("text") or ""
        extra = {x for x in nums(text) - nums(json.dumps(body)) - ALLOWED if not (len(x) <= 2 and int(float(x)) <= 20)}
        ok = r.status_code == 200 and not extra
        bad += not ok
        print(f"{'PASS' if ok else 'FAIL'}  {w.get('tender_id') or w['id']:<28} {lang}  http={r.status_code} extra={sorted(extra)}")
    print(f"{len(sample) - bad}/{len(sample)} drafts passed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main(sys.argv[1])
