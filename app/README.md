# Rajasthan Nirman Nigrani — Flutter app

Hindi-first (English toggle) Android app: location browse, works list, work detail, contractor
profile, red flags with disclaimer, RTI builder (F6 question bank, PDF, share, filing guide),
My RTIs tracker, search with CSV export, About & sources.

Build (data source and contact are passed at build time; no secrets in the APK):

```bash
flutter pub get
flutter build apk --release --split-per-abi \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<public anon key> \
  --dart-define=CONTACT_EMAIL=<owner contact>
# or, without Supabase, a static bundle host:
#   --dart-define=BUNDLE_BASE_URL=https://<host>/bundles   (expects index.json + <District>.json)
```

The Gemini key is never given to the app; AI buttons call Supabase edge functions.
Tests: `flutter test` (16 tests). Lints: `flutter analyze`.
Note: Flutter >= 3.47 ships Material as `package:material_ui`; this project targets Flutter 3.50.
