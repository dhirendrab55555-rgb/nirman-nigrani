# Kaggle notebooks

- `weekly_refresh.ipynb` — clones this repo, runs `python -m scraper.pipeline`, shows `summary.json` and `source_log`, optionally loads Supabase using Kaggle Secrets.
- `dataset-metadata.json` — template for publishing `/kaggle/working/out` as a versioned public dataset:
  `kaggle datasets version -p out -m "weekly refresh"` (needs the owner's `kaggle.json`, kept in Kaggle/GitHub secrets, never in git).

Schedule: Kaggle > Notebook > Settings > Schedule > weekly (off-peak, e.g. Sunday 03:00 IST).
Network caveat: see docs/runbook.md ("Indian egress").
