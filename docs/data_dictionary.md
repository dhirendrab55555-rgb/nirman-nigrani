# Data dictionary (spec Section 7)

All tables live in Supabase Postgres (`backend/supabase/schema.sql`). Every `work` and `contractor`
row carries a `source_url` (NOT NULL). Nothing is ever inferred without a source; unknown = NULL.

## Places (from LGD, lgdirectory.gov.in)

| Table | Column | Type | Meaning |
|---|---|---|---|
| district | id | bigserial | internal id |
| | lgd_code | text, unique | LGD district code |
| | name_en / name_hi | text | English / Hindi name (current LGD list; Rajasthan districts were reorganised recently) |
| subdistrict | district_id | fk district | parent |
| | lgd_code, name_en, name_hi | text | LGD sub-district |
| | type | tehsil / block / subdivision | |
| place | subdistrict_id | fk subdistrict | parent |
| | lgd_code, name_en, name_hi | text | LGD village / town / GP |
| | type | town / gp / village / ward / other | |
| division | name | text, unique | PWD division as written in the eProc organisation chain, e.g. `EE PWD DN. KATHUMAR` |
| | circle, zone | text | SE circle / ACE zone when known |
| | district_id | fk district | from `scraper/data/division_district.csv` or district name found in the chain |

## work

| Column | Type | Source / rule |
|---|---|---|
| id | text | `w_` + sha1(tender_id, else source+title+ref)[:16] — stable across refreshes |
| source | text | eproc / shpp / sppp / jansoochna / pwd_pdf / manual_saved_page |
| source_url | text NOT NULL | page the record was read from (tender link when available) |
| extra_source_urls | text[] | list page, SPPP work order, comparison chart used to enrich the row |
| tender_id | text | eProc Tender ID (`2026_PWD_123456_1`) or SHPP/SPPP UBN |
| nit_ref | text | NIT reference number |
| title | text | tender title as published |
| department | text | e.g. PWD, CE Public Works Department |
| division_id | fk division | from organisation chain |
| org_chain | text | full chain, e.g. `PWD - CE AND AS||ACE-KOTA||SE-KOTA||EE ...` |
| place_id | fk place | fuzzy match of title words to LGD names (rapidfuzz) |
| place_confidence | real 0–1 | match score × length factor; shown in the app |
| category | text | road / building / school / hospital / electrical / other (keyword rules in `normalise.py`) |
| estimated_value | numeric | tender / sanctioned value (Rs) |
| awarded_value | numeric | SPPP work order / AOC amount |
| revised_value | numeric | revised estimate when published |
| nit_date, bid_open_date, award_date | date | from list / result pages |
| stipulated_end_date, actual_end_date | date | from work order / completion info |
| status | text | Tendered / Awarded / In progress / Completed / Cancelled / Re-tendered |
| contractor_id | fk contractor | via `match_contractor.py` |
| num_bids | int | from SPPP comparison chart (SINGLE_BID) |
| last_seen_at | timestamptz | last refresh that saw the record |

## contractor

| Column | Meaning |
|---|---|
| id | `c_` + sha1(normalised_name)[:16] |
| normalised_name | lower-case, "M/s", punctuation and Pvt/Ltd removed |
| display_name | firm name as published |
| registration_no, class | from PWD registered-contractor PDF |
| district_id | firm's district when published |
| debarred, debar_source_url | from SPPP debarment list / eProc debarment list |
| source_url | where the firm was found |

**Never stored:** proprietor mobile numbers, home addresses, PAN/Aadhaar (spec 10). `pwd_pdfs.py` drops those columns at parse time.

## flag (recomputed from scratch on every refresh by `scraper/flags.py`)

| code | rule | severity |
|---|---|---|
| DELAYED | today > stipulated_end_date and status not Completed (Cancelled excluded) | medium; high after 180 days |
| RETENDER_RISK_COST | title contains "risk and cost" / "risk & cost" / "remaining work" | medium |
| REPEAT_CONTRACTOR | same contractor won > N works (default 5) in the same division within 365 days | low |
| SINGLE_BID | num_bids == 1 | medium |
| COST_ESCALATION | revised_value > (awarded_value or estimated_value) by > 20 % | medium; high above 40 % |
| DEBARRED_CONTRACTOR | contractor.debarred | high |
| SPLIT_WORK | ≥ 3 works, same place, title similarity ≥ 90, each within 10 % below a configured approval threshold | medium (inactive until thresholds are configured) |
| NO_DATA | awarded, past stipulated date, status still "Awarded" and no actual_end_date | low |

`reason_en` / `reason_hi` always end with the disclaimer ("This is an indicator, not proof of wrongdoing." /
"यह सिर्फ एक संकेत है, गलती का सबूत नहीं।") and never name a person or firm. All thresholds live in `FlagConfig`.

## citizen_report (P6)
`work_id, photo_url, lat, lng, taken_at, comment (≤500), category (poor_quality / work_stopped / not_started / other), status (pending / approved / rejected), consent, device_hash`. Only `approved` rows are publicly readable (RLS).

## rti_draft
Local only (Hive box `rtis` on the phone): `id, work_id, language, questions[], text, status (Drafted / Filed / Reply received / First appeal / Second appeal), filed_on, reply_due (= filed + 30 d), appeal_due`. `rti_draft_backup` exists only for users who opt in.

## source_log
`url, fetched_at, http_status, records_found, notes` — one row per request, including robots.txt checks, blocks (`unreachable_host`, `captcha-gated`, `login page`, `needs_js`). Zero counts are the refresh alert signal.

## ai_audit_log
`function, model, prompt, input_hash (sha256), output, created_at` — spec 8.3 audit trail for every Gemini call.

## Pipeline output files (`python -m scraper.pipeline --out DIR`)
`works.{json,csv,parquet}` (district-filtered), `all_works_parsed.*`, `contractors.*`, `flags.*`, `debarred.*`,
`source_log.{json,csv}`, `summary.json`, `app_bundle.json` (offline bundle format the app also accepts).
