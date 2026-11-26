# P1 pilot report — Kota district, 26 Nov 2026

## Result in one line
**0 Kota-district PWD works loaded.** No portal under `*.rajasthan.gov.in` was reachable from the build
sandbox, so the P1 acceptance target (≥ 200 Kota works with source URLs, > 80 % place-matched) is **not met yet**.
No data was invented; the code is ready and the run must be repeated from a network with Indian egress.

## What was tried

| Source | Live fetch from sandbox (Python `requests`) | Real browser (Hark browser agent) | Indexed copy (search-engine cache) |
|---|---|---|---|
| eProc `eproc.rajasthan.gov.in` | TLS handshake reset (`SSLError`) | `ERR_CONNECTION_CLOSED` | Loaded (copy dated 18-Nov-2026): "Tenders by Organisation" list is public without captcha; "PWD - CE AND AS" showed **672** tenders. Its drill-down links are session-bound, so they cannot be read from a cached copy. Active Tenders / Advanced Search / Results / Archive need a **captcha** → skipped by design. |
| SHPP `shpp.rajasthan.gov.in` | connection refused via proxy | `ERR_EMPTY_RESPONSE` | Loaded (page "Status as on 11/10/2026"): public "Latest Bids" table, 14 PWD rows parsed (all Jaipur: Gandhi Nagar quarters painting / waterproofing), **0 Kota**. |
| SPPP `sppp.rajasthan.gov.in` (work orders, comparison charts, debarment list) | connection refused | `ERR_EMPTY_RESPONSE` | Home page only; the search / debarment pages could not be extracted. |
| Jan Soochna | connection refused | not tried | not tried |
| PWD PDFs (jankalyanfile) | connection refused | not tried | not tried |
| LGD `lgdirectory.gov.in` | **Reachable** (HTTP 200). Bulk "Download Directory" needs a captcha → not automated. No public JSON API found. | — | — |
| Control: `www.rajasthan.gov.in` | — | `ERR_EMPTY_RESPONSE` | — |

Conclusion: a network-level block of the whole `rajasthan.gov.in` domain for non-Indian IPs (connection reset /
empty response before any HTTP status). Not a captcha, login or JS problem for those hosts.

## Counts
- Live run (`pilot/live_run_2026-11-26/`): 0 works, 0 contractors, 0 debarred rows, 10 source_log rows (all
  `robots.txt unreachable -> treated as disallow` / skipped).
- Snapshot run (`pilot/snapshot_run_2026-11-26/`, parser check on the indexed SHPP copy in
  `pilot/snapshots/`): 14 PWD works parsed statewide, 14/14 with source URL, **0 in Kota**, 0 flags.

## Which portals need what
| Portal | Captcha | Login | JS | Notes |
|---|---|---|---|---|
| eProc Tenders by Organisation | no (list shown; search box has a captcha we never use) | no | no | best captcha-free path; session links |
| eProc Active / Results / Archive / By Location | **yes** | no | no | skipped; owner can save result pages by hand → `eproc.parse_results_page` |
| SHPP Latest Bids | no | some pages SSO | likely partly | home table is in server HTML (per indexed copy) |
| SPPP searches | unknown (unreachable) | no | form POST | parsers ready |
| Jan Soochna | unknown | no | unknown (unreachable; module probes for it) | if tables are client-side, use Playwright on public pages only |
| LGD downloads | **yes** | no | no | owner downloads Rajasthan village / town CSV once by hand |

## To finish P1
1. Run `python -m scraper.pipeline --district Kota --places <LGD csv>` from an Indian connection
   (owner PC, or a VM in an Indian cloud region as a self-hosted GitHub runner). Kaggle runs on non-Indian
   cloud IPs and will very likely hit the same block — test once, then fall back.
2. Download the LGD Rajasthan village + town lists (captcha, by hand) and pass them with `--places`.
3. Give 3–5 known Kota works to test place / contractor matching (spec 12, item 5).
