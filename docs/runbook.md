# Runbook

## 0. Secrets (never in git)
| Secret | Where it lives | Used by |
|---|---|---|
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` | GitHub Actions secrets, Kaggle Secrets | `scraper.load_supabase`, weekly refresh |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` (public, read-only via RLS) | GitHub Actions **variables** | app build `--dart-define` |
| `GEMINI_API_KEY` | `supabase secrets set GEMINI_API_KEY=...` only | edge functions `rti_draft`, `explain_flags` |
| `kaggle.json` | Kaggle account / GitHub secret `KAGGLE_KEY` | dataset publishing |
| Android keystore + passwords (P7) | owner's safe storage + GitHub secrets | signed release |

`.gitignore` blocks `.env*`, `*.jks`, `*.keystore`, `key.properties`, `kaggle.json`, service-account files.
CI also fails if an APK contains a Google API-key-looking string or `service_role`.

## 1. Push the repo (when GitHub is ready)
```bash
cd nirman-nigrani
git remote add origin https://github.com/<owner>/nirman-nigrani.git
git push -u origin main
```
CI (`.github/workflows/ci.yml`) then runs ruff + pytest, Deno checks/tests, flutter analyze + test, and builds
release APKs (split per ABI) as the `nirman-nigrani-apk-<sha>` artifact. Tag `v0.1.0` to build from a tag.

## 2. Supabase
1. Create a project (owner's Google account). Copy URL + anon key + service-role key.
2. SQL editor → paste `backend/supabase/schema.sql` → run. (Idempotent; re-run after changes.)
3. Load LGD places: download the Rajasthan district / sub-district / village + urban local body lists from
   lgdirectory.gov.in → "Download Directory" (captcha, done by a person), then import into `district`,
   `subdistrict`, `place` (Table editor → Import CSV). Use the same CSV for `--places` in the pipeline.
4. Edge functions:
   ```bash
   supabase link --project-ref <ref>
   supabase secrets set GEMINI_API_KEY=<AI Studio key> GEMINI_MODEL=gemini-2.5-flash
   supabase functions deploy rti_draft explain_flags
   ```
   Model names are configurable because Gemini model ids change; check AI Studio for the current Flash / Pro ids.
5. P4 acceptance: `SUPABASE_URL=... SUPABASE_ANON_KEY=... python backend/tools/spotcheck_drafts.py data_out/run/works.json`
   (20 drafts; fails if any number in a draft is absent from its input).

## 3. Data refresh
```bash
pip install -r scraper/requirements.txt
python -m scraper.pipeline --district Kota --places lgd_places.csv --out data_out/run \
    [--contractor-pdf <jankalyanfile PDF url>]
python -m scraper.load_supabase data_out/run        # needs SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY
```
Check `data_out/run/summary.json` and `source_log.csv`. Every row with `records_found = 0` is an alert
(source moved, blocked, or genuinely empty).

### Indian egress (important)
On 2026-11-26 every `*.rajasthan.gov.in` host reset connections from the (non-Indian) build sandbox and from a
cloud browser, before any HTTP response. Run the scraper from an Indian IP:
- the owner's own PC (simplest; schedule with Windows Task Scheduler / cron), or
- a small VM in an Indian region registered as a **self-hosted GitHub runner**; set repo variable
  `SCRAPER_RUNNER` to its label so `weekly-refresh.yml` uses it.
Kaggle notebooks are on non-Indian cloud IPs; try once — if `source_log` shows `unreachable_host`, use the above.
Do **not** use proxies to disguise traffic or to defeat blocks; the rules are: public pages only, 1 request / 2 s
per host, honest User-Agent, robots.txt honoured, no captcha / login pages.

### Captcha-gated eProc pages
Results of Tenders, Archive, Active-tender search and Tenders-by-Location ask for a captcha. The scraper never
solves them. Options: (a) a person saves result pages from a browser and runs
`eproc.parse_results_page(html, url)` on them (keep the URL as source), (b) rely on SPPP work orders /
comparison charts for contractors and bid counts, (c) file an RTI for what is missing.
eProc stops taking new tenders after 30-09-2026 and is due to close 31-03-2027: capture its archive before then.

### Division → district table
`scraper/data/division_district.csv` — add verified rows (`division_pattern,district`) when a PWD division's
name does not contain its district name. Matching falls back to finding an LGD district name in the chain.

### SPLIT_WORK thresholds
Inactive until set. Put the PWD delegation-of-financial-powers limits (Rs) into `FlagConfig.split_thresholds`
(e.g. via the pipeline) after verifying them from the official order.

## 4. App build
See `app/README.md`. Debug-signed release APKs come from CI. For P7: generate a keystore
(`keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`), keep it and
its passwords safe, add them as GitHub secrets, and wire `key.properties` in `android/app/build.gradle.kts`.

## 5. Moderation (P6, later)
Citizen reports land as `pending`; owner approves in Supabase (or a future admin screen). Only `approved` rows are
public. Blur faces / number plates before approval.
