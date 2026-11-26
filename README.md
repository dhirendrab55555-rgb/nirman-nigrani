# Rajasthan Nirman Nigrani — PWD works transparency + RTI assistant

Android app (Hindi default, English toggle) that shows which PWD works are running in a district / tehsil / town,
who the contractor is, rule-based red flags (indicators, never accusations), and drafts a ready-to-file RTI
application with filing steps. Spec: [`docs/spec_v1.0.pdf`](docs/spec_v1.0.pdf).

| Folder | What |
|---|---|
| `scraper/` | Python 3.11 pipeline: `sources/{eproc,shpp,sppp,jansoochna,pwd_pdfs}.py`, `normalise.py`, `match_place.py`, `match_contractor.py`, `flags.py`, `export.py`, `source_log.py`, `pipeline.py`, `load_supabase.py`, tests |
| `notebooks/` | Kaggle notebook that runs the pipeline weekly + dataset metadata |
| `backend/supabase/` | `schema.sql` (spec 7 + RLS + app views), edge functions `rti_draft`, `explain_flags` (Gemini, spec 8 prompts, server-side key), safety checks |
| `app/` | Flutter app: Riverpod, go_router, dio, Hive, localisation, pdf/printing, share_plus |
| `docs/` | spec, data dictionary, runbook, pilot report |
| `pilot/` | outputs + source logs of the 2026-11-26 pilot runs |
| `.github/workflows/` | `ci.yml` (lint, tests, APK artifact), `weekly-refresh.yml` |

## Status (2026-11-26)
- P0 ✅ layout, CI. P2 ✅ flag engine + 50+ rule tests. P3/P4 code ✅ (screens 1–7, 9, 10; edge functions).
- P1 ⚠️ scrapers written and tested on fixtures; **live Kota pilot loaded 0 works** because `*.rajasthan.gov.in`
  refuses non-Indian IPs — see `docs/pilot_report_2026-11-26.md`. Re-run from an Indian network.
- APK: built by CI (`flutter build apk --release --split-per-abi`); could not be built in the (arm64) build sandbox.

## Quick start
```bash
pip install -r scraper/requirements-dev.txt && pytest -q          # scraper + flags
cd backend/supabase/functions && deno test --allow-env _shared/   # edge function safety tests
cd app && flutter pub get && flutter analyze && flutter test       # app
```

## Rules this project keeps
Public pages only · max 1 request / 2 s per host · clear User-Agent · robots.txt honoured · no captcha bypass,
no login pages · every record has a source URL · no personal phone numbers / addresses of proprietors ·
every flag says "This is an indicator, not proof of wrongdoing." · Gemini key only on the server.
