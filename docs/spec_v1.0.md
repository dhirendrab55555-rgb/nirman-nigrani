<!-- Page 1 -->

# Rajasthan Nirman Nigrani: PWD Works Transparency and RTI Assistant

### Product and Technical Specification for the Build Agent

### Prepared for Dhirendra Bagri (Owner)

### 26 November 2026, v1.0

## Contents

**0. How to use this document (for the build agent) 2**
**1. Problem and users 2**
1.1 Problem..................................................... .2
1.2 Users...................................................... .2
1.3 Language.................................................... .2
**2. Scope 2**
2.1 In scope (v1).................................................. .2
2.2 Later (v2+)................................................... .3
2.3 Out of scope.................................................. .3
**3. Data sources (all public) 3**
3.1 Linking a tender to a place.......................................... .3
3.2 Linking a tender to a contractor....................................... .4
**4. Core features (functional requirements) 4** F1. Location browse................................................ .4 F2. Works list................................................... .4 F3. Work detail................................................... .4 F4. Contractor profile............................................... .4 F5. Red-flag engine (rules first, AI second)................................... .4 F6. RTI draft generator.............................................. .4 F7. Citizen ground report............................................. .5 F8. Search and export............................................... .5
**5. Non-functional requirements 5**
**6. Architecture 5**
6.1 Recommended stack.............................................. .6
**7. Data model 6**
**8. AI prompts (Gemini) 7**
8.1 RTI draft (system prompt).......................................... .7
8.2 Flag explanation................................................ .7
8.3 Safety rules for AI output........................................... .7
**9. App screens 7**
**10. Legal and ethical guardrails**
**11. Build phases and acceptance criteria**

<!-- Page 2 -->

|12. What you need from the owner (ask only for these)|8|
|---|---|
|13. Risks and mitigations|9|
|14. Repository layout|9|
|15. Definition of done (v1)|10|

## 0. How to use this document (for the build agent)

You are building a complete product from this spec. Read it fully before writing code. Work in the phases of Section 11, ship each phase in a working state, and stop to ask the owner only for the items listed in Section 12 (“What you need from the owner”). Do not invent data. Every work, contractor, and amount shown in the app must trace back to a public source URL stored with the record.

**One-line goal:** A mobile app (Android APK) for every district, tehsil, and town of Rajasthan that shows which public works (PWD first) are running, who the contractor is, what that contractor’s track record is, which works look delayed or suspicious, and drafts a ready-to-file RTI application or complaint in one tap.

## 1. Problem and users

### 1.1 Problem

Rajasthan PWD runs thousands of works (roads, school rooms, hospitals, government buildings). The tender data is public but scattered across several portals, in formats a normal citizen cannot read. Citizens cannot easily answer:

- What work is happening on my road or in my town?
- Who is the contractor, what is the sanctioned amount, and when should it finish?
- Has this contractor delayed or abandoned works before, or been debarred?
- If the work looks poor or delayed, how do I ask the government officially?
### 1.2 Users

#### User Need

Citizen (primary) Look up works near them in Hindi, see red flags, file an RTI or complaint RTI activist / journalist Search by contractor, export data, bulk RTI drafts Student / researcher Dataset of works and contractors for analysis Owner (admin) Monitor data pipeline, moderate citizen reports

### 1.3 Language

The UI must be bilingual: Hindi (default) and English, with a toggle. RTI drafts must be generated in Hindi or English, as the user chooses.

## 2. Scope

### 2.1 In scope (v1)

1.Public Works Department (PWD) Rajasthan works: all districts.
2.Location hierarchy: District, then Tehsil or Block, then Town or Gram Panchayat.
3.Works list, work detail, contractor profile, red flags.
4.RTI draft generator (AI-assisted), with filing instructions.
5.Citizen ground report: photo plus comment on a work (moderated).
6.Weekly automatic data refresh.

<!-- Page 3 -->

### 2.2 Later (v2+)

- Other departments: PHED, Panchayati Raj, Urban Local Bodies, PMGSY roads (omms.nic.in).
- Map view with geotagged works.
- Push alerts: “new work sanctioned in your town”.
- Complaint routing to Rajasthan Sampark (sampark.rajasthan.gov.in).
### 2.3 Out of scope

- Filing RTI automatically on the user’s behalf (the user files it themselves on the official portal; the app only drafts and guides).
- Any data that is not public. No scraping behind logins, no bypassing captchas.
## 3. Data sources (all public)

Verify each source at build time. Portals change; log every URL used.

|# Source|URL|What it gives|Notes|
|---|---|---|---|
|1 eProcurement Rajasthan|eproc.rajasthan.gov.in|Tender title, Tender ID, NIT ref, organisation chain (e.g. “PWD -|Stays open until 31-03-2027 only for tenders published|
|(NIC)||CE AND AS > ACE-KOTA > SE > EE”), dates, value; “Results of Tenders”, “Tenders in Archive”, “Tenders by Location”, debarment list|up to 30-09-2026. Archive is the richest history source.|
|2 SHPP|shpp.rajasthan.gov.in|All new state tenders from|Tender table, find by|
|(Single Holistic Procurement Portal)||01-10-2026 (mandatory)|tender code. Some pages need SSO login; use only public pages.|
|3 SPPP (State|sppp.rajasthan.gov.in|NIB, bid, work orders,|Work Order and|
|Public||comparison charts, blacklisted /|Comparison Charts give|
|Procurement Portal)||debarred firms, cancelled bids|the winning contractor and amount.|
|4 Jan Soochna|jansoochna.rajasthan.gov.in|Suo-motu disclosures under RTI|Check the PWD section;|
|Portal||Sec 4(2), department and scheme data, ward / panchayat level info|may expose works data per area.|
|5 PWD|jankalyanfile .rajasthan.gov.in|e.g. “List of A Class Registered|PDFs; parse tables with|
|Rajasthan disclosures|(PDF orders)|Contractors” (registration no., firm, proprietor, district, class)|pdfplumber / camelot.|
|6 Rajasthan|rti.rajasthan.gov.in|Where the citizen files the RTI|Link out only. Do not|
|RTI Portal||(SSO ID or mobile login), Rs 10 fee online|automate filing.|
|7 Location|lgdirectory.gov.in (LGD) or|Official district / sub-district /|Use to normalise place|
|master|Census codes|village / town list and codes|names. Rajasthan’s district|

count changed in recent reorganisations; take the current list from LGD.

### 3.1 Linking a tender to a place

The organisation chain gives the PWD division (e.g. “EE PWD DN. KATHUMAR”, “SE-ELECT-KOTA”). Map divisions to districts with a lookup table. Then extract town / village names from the tender title (e.g. “Construction of One Class Room ... Govt. Sr. Sec. School Teekri Block-Kathumar”) using fuzzy matching against the LGD place list. Store a confidence score.

<!-- Page 4 -->

### 3.2 Linking a tender to a contractor

Contractor names come from tender results / work orders / comparison charts (L1 bidder). Normalise firm names (strip “M/s”, punctuation, case) and match to the PWD registered-contractor list. Keep a contractor_id per normalised firm.

## 4. Core features (functional requirements)

### F1. Location browse

- Select District, then Tehsil or Block, then Town or Gram Panchayat (searchable dropdowns, Hindi and English names).
- Also: “Near me” using phone GPS (v2 if geodata is weak).
### F2. Works list

For a selected area, list works with: title, department division, sanctioned or tender value, contractor (if awarded), status (Tendered / Awarded / In progress / Completed / Cancelled / Re-tendered), start and stipulated end date, red-flag badges. Filters: status, year, value range, flagged only. Sort: newest, value, most delayed.

### F3. Work detail

All fields of the work, source links (tap to open the original portal page), timeline (NIT date, bid opening, award, stipulated completion), contractor card, red flags with plain-language reasons, citizen ground reports, and two buttons: **Draft RTI** and **Report a problem**.

### F4. Contractor profile

Firm name, registration class and number, district, all works found (count, total value), on-time vs delayed, cancelled or “risk and cost” re-tenders (a title containing “Risk and Cost” or “Remaining work” signals the previous contractor failed), debarment / blacklist status from eProc and SPPP.

### F5. Red-flag engine (rules first, AI second)

Each flag has an id, severity (low / medium / high), and a plain-language explanation in Hindi and English.

#### Flag Rule

DELAYED Today > stipulated completion date and status not Completed RETENDER_RISK_COST Title contains “risk and cost” or “remaining work” REPEAT_CONTRACTOR Same contractor won > N works in same division in 12 months (N configurable, default 5) SINGLE_BID Only one bid received (from comparison chart) COST_ESCALATION Revised value > original by > 20% DEBARRED_CONTRACTOR Contractor appears on a debarment / blacklist SPLIT_WORK Several works with near-identical titles in the same place, each just below an approval threshold NO_DATA Awarded but no completion info after stipulated date

The AI layer (Gemini) only explains flags in plain language and summarises; it never creates a flag without a rule behind it. Every flag must state: “This is an indicator, not proof of wrongdoing.”

### F6. RTI draft generator

Input: a work (or contractor), the user’s chosen questions (checkboxes), language. Suggested question bank for a PWD work: 1. Certified copy of the work order and agreement (with BOQ). 2. Administrative and technical sanction,

<!-- Page 5 -->

with sanctioned amount. 3. Measurement Book (MB) entries and running bills paid till date. 4. Quality control / material test reports. 5. Name and designation of the JEN / AEN / XEN supervising the work. 6. Completion certificate, or reasons for delay and any extension granted. 7. Penalty or liquidated damages imposed for delay. 8. Inspection notes and site photographs.

Output: a properly formatted RTI application under Section 6(1) of the RTI Act, 2005, addressed to the Public Information Officer (PIO) of the concerned division (e.g. “Executive Engineer, PWD Division ___, cum PIO”), with: subject, applicant details placeholders (name, address, BPL status), the questions numbered, the period of information, a statement that fee of Rs 10 is paid, date and place. Downloadable as PDF and shareable (WhatsApp).

Filing guide screen (static, verify at build time):

- Online: rti.rajasthan.gov.in, log in with Rajasthan SSO ID or mobile number, pick the department, paste the text, pay Rs 10 online. BPL applicants pay nothing with BPL proof.
- Offline: speed post to the PIO with Rs 10 by DD / banker’s cheque / cash receipt (IPO is not a prescribed mode in Rajasthan).
- The PIO must reply within 30 days. First appeal to the First Appellate Officer within 30 days of no / unsatisfactory reply (free). Second appeal to Rajasthan State Information Commission, Jaipur, within 90 days.
- Only Indian citizens can file. The applicant must give a name and an address for reply; no reason needs to be given (Sec 6(2)).
Track RTIs the user drafted: status (Drafted / Filed / Reply received / First appeal / Second appeal), with reminders at day 30 and the appeal deadline.

### F7. Citizen ground report

Photo (camera only, keep EXIF GPS and time), short comment, category (poor quality / work stopped / not started

/ other). Stored with the work. Moderated before public display (owner approves). Faces and vehicle number plates should be blurred before display (on-device ML Kit face detection, or server-side).

### F8. Search and export

Global search by work title, Tender ID, contractor, town. CSV export of the current list (for activists and researchers).

## 5. Non-functional requirements

- Works on low-end Android (Android 8+, 2 GB RAM) and slow 3G. Cache the user’s district data offline.
- App size under 25 MB.
- Every record shows “Source” and “Last updated”.
- Respect source portals: rate-limit scraping (max 1 request / 2 s per host), identify with a clear User-Agent, run off-peak, honour robots.txt, no captcha bypass, no login-only pages.
- Privacy: no account needed to browse. RTI applicant details stay on the device unless the user opts in to backup.
- Disclaimer on every flag screen.
## 6. Architecture

+---------------------------+ | Kaggle Notebooks | (scheduled weekly) | scrapers + PDF parsers | |-> cleaned Parquet/JSON | +-------------+-------------+ | v +---------------------------+ | Kaggle Dataset (public) | versioned raw + clean data +-------------+-------------+ | sync job (GitHub Action or Kaggle API)

<!-- Page 6 -->

v +---------------------------+

|| Firebase|/ Supabase|| Firestore|or Postgres|
|---|---|---|---|
|| works, | flags,|contractors, reports|| + Storage ||for photos|

+-------------+-------------+ | +------------------+-------------------+ | | v v +---------------+ +--------------------+ | Flutter app | <--Cloud Function| Gemini API | | (Android APK) | (RTI draft, | (AI Studio key) | +---------------+ summaries) +--------------------+

### 6.1 Recommended stack

|Layer|Choice|Why|
|---|---|---|
|Scraping and ETL|Python 3.11 on Kaggle notebooks: requests, BeautifulSoup, Playwright (only if a page needs JS), pdfplumber / camelot, pandas, rapidfuzz|Owner already has Kaggle; free compute; notebooks can be scheduled and their output saved as a Dataset|
|Data store|Supabase (Postgres) free tier, or|Simple REST access from Flutter;|
||Firebase Firestore|Postgres preferred for joins and analytics|
|Backend logic|Supabase Edge Functions or Firebase Cloud Functions|Holds the Gemini API key server-side (never ship the key in the APK)|
|AI|Gemini API via Google AI Studio key (e.g. a Flash model for cost, Pro for complex drafts)|Owner has Gemini access. NOTE: the consumer Gemini Pro subscription is separate from API access; an AI Studio API key is required|
|App|Flutter (Dart), Riverpod for state, go_router, dio, hive (offline cache),|One codebase, small APK, good Hindi rendering|

flutter_localizations (hi, en), pdf + printing packages, share_plus, image_picker, geolocator CI GitHub Actions: lint, tests, flutter APK artifact on every tag build apk--release

## 7. Data model

district(id, lgd_code, name_en, name_hi) subdistrict(id, district_id, lgd_code, name_en, name_hi, type)--tehsil/block place(id, subdistrict_id, lgd_code, name_en, name_hi, type)--town/GP/village division(id, name, circle, zone, district_id)--e.g. EE PWD DN. KATHUMAR

work( id, source, source_url, tender_id, nit_ref, title, description, department, division_id, place_id, place_confidence, category,--road/building/school/hospital/electrical/other estimated_value, awarded_value, revised_value, nit_date, bid_open_date, award_date, stipulated_end_date, actual_end_date, status, contractor_id, num_bids, last_seen_at, created_at

<!-- Page 7 -->

)

contractor( id, normalised_name, display_name, registration_no, class, district_id, debarred bool, debar_source_url )

flag(id, work_id, contractor_id, code, severity, reason_en, reason_hi, computed_at)

citizen_report(id, work_id, photo_url, lat, lng, taken_at, comment, category, status, created_at)--status: pending/approved/rejected

rti_draft(local only by default: id, work_id, language, questions[], text, status, filed_on, reply_due, appeal_due)

#### source_log(id, url, fetched_at, http_status, records_found, notes)

Every work and contractor row must carry source_url.

## 8. AI prompts (Gemini)

### 8.1 RTI draft (system prompt)

“You draft RTI applications under the Right to Information Act, 2005, for Rajasthan. Use only the facts provided in WORK_JSON. Do not invent names, amounts, or dates. Address the application to the Public Information Officer of the division given. Number each question. Keep a formal, polite tone. Write in {LANGUAGE}. Leave placeholders [Applicant Name], [Address], [Mobile/Email] for the applicant. Do not ask the reason for information. Mention the Rs 10 fee or BPL exemption as the applicant selects. Output plain text only.”

### 8.2 Flag explanation

“Explain each flag in FLAGS_JSON to a common citizen in two short sentences in {LANGUAGE}. Always end with: ‘Yeh sirf ek sanket hai, galti ka saboot nahi.’ / ‘This is an indicator, not proof of wrongdoing.’ Never accuse any named person.”

### 8.3 Safety rules for AI output

- Never call a person or firm corrupt or guilty.
- Never generate content from data not in the input JSON.
- Log prompt, input hash, and output for audit.
## 9. App screens

1. **Onboarding**: language choice, one-screen explainer, disclaimer.
2. **Home**: pick district / tehsil / town (remember last choice), counts (works, flagged, delayed), recent works.
3. **Works list**: cards with status chip and flag badges, filters.
4. **Work detail**: facts, timeline, contractor card, flags, ground reports, Draft RTI, Report a problem, Open source.
5. **Contractor profile**: stats, works list, debarment status.
6. **RTI builder**: question checkboxes, language, preview, edit, PDF / share, “How to file” guide.
7. **My RTIs**: tracker with due dates and reminders.
8. **Report a problem**: camera, category, comment, submit.
9. **Search**.
10. **About and sources**: data sources, last refresh, disclaimer, contact.
11. **Admin (owner only, web or hidden screen)**: moderate reports, pipeline health.

<!-- Page 8 -->

## 10. Legal and ethical guardrails

- Use only public data and cite the source for each record.
- Flags are indicators, never accusations; show the disclaimer everywhere.
- Do not publish personal mobile numbers or home addresses of contractors’ proprietors even if they appear in a public PDF; show firm name, class, district only.
- Moderate citizen photos; blur faces and number plates.
- Comply with the Digital Personal Data Protection Act, 2023: minimal data, consent for uploads, a deletion option.
- Play Store: provide a privacy policy URL and a data-safety form.
## 11. Build phases and acceptance criteria

|Phase|Deliverable|Done when|
|---|---|---|
|P0 Setup|GitHub repo, folder layout (/scraper, /backend, /app, /docs),|flutter build on an empty app|
||CI||
|P1 Data pilot (Kota district)|Scraper for eProc (active + results + archive), SHPP public table, SPPP work orders and debarment list; PWD contractor PDF parser; place matching|At least 200 Kota-district PWD works loaded with source URLs; > 80% matched to a place; contractor matched where awarded|
|P2 Flags|Rule engine + tests|Each flag rule has unit tests; flags recomputed on refresh|
|P3 App MVP|Screens 1 to 6, 9, 10 with Kota data; Hindi + English|APK installs on Android 8+, works offline for cached district, RTI PDF generated correctly|
|P4 AI|Gemini RTI draft + flag explanation through a server function|No API key in APK; output never contains facts absent from input (spot-check 20 drafts)|
|P5 Statewide|All districts, weekly schedule, source_log monitoring|All districts browseable; weekly refresh runs 3 times without manual|
|||fix|
|P6 Citizen reports|Screen 8, moderation, blurring|A report goes from submit to approved and visible|
|P7 Release|Signed release APK, Play Store|Owner installs and approves|

#### apk succeeds in CI

listing (optional)

## 12. What you need from the owner (ask only for these)

Ask the owner for each item when the phase needs it, not all at once.

# Item Needed in How the owner gets it

1 GitHub account and a new P0 github.com repo (or permission to create one) 2 Kaggle username + Kaggle P1 Kaggle > Settings > API API token (kaggle.json) for > Create New Token scheduled notebooks and datasets Supabase or Firebase P1 supabase.com or con- project (owner’s Google sole.firebase.google.com account) and its URL / keys

<!-- Page 9 -->

|#|Item|Needed in|How the owner gets it|
|---|---|---|---|
|4|Gemini API key from|P4|aistudio.google.com > Get|
||Google AI Studio (not the consumer subscription)||API key|
|5|Pilot area confirmation|P1|Owner’s local knowledge|

(default: Kota district) and 3 to 5 known works to test against 6 App name, logo (optional), P3 Owner decides primary language default 7 Android keystore for P7 Generated with keytool signing (agent can generate; owner must keep the file and passwords safe) 8 Google Play Developer P7 play.google.com/console account (one-time USD 25 fee) only if publishing to Play Store

|9|Privacy policy host and|P7|Any static page (GitHub|
|---|---|---|---|
||contact email||Pages)|
|10|Moderation decision: who|P6|Owner|

#### approves citizen reports

Secrets rule: keep all keys in environment variables / secret managers (GitHub Secrets, Kaggle Secrets, Su- pabase/Firebase config). Never commit keys. Never put the Gemini key in the APK.

## 13. Risks and mitigations

#### Risk Mitigation

Portal structure changes (eProc to SHPP migration in Modular scrapers per source, source_log alerts when 2026-27) record counts drop to zero Captchas / blocking Do not bypass; slow down; fall back to archived data and RTI for missing info Place matching errors Show confidence; let users “suggest correct location” Wrong flags harming reputations Rules-based, disclaimers, no personal accusations, correction request button AI hallucination in RTI Strict prompt, input-only facts, user edits before sharing Kaggle limits Keep jobs small and incremental (only new / changed tenders)

## 14. Repository layout

/scraper python: sources/eproc.py, shpp.py, sppp.py, jansoochna.py, pwd_pdfs.py, normalise.py, match_place.py, match_contractor.py, flags.py, export.py /notebooks kaggle notebooks that call /scraper /backend supabase/ or firebase/: schema.sql, functions/rti_draft, functions/explain_flags /app flutter project: lib/features/{home, works, work_detail, contractor, rti, reports, search} /docs this spec, data dictionary, runbook

<!-- Page 10 -->

## 15. Definition of done (v1)

A citizen in any Rajasthan district opens the APK, picks their town in Hindi, sees PWD works with contractors and sources, understands any red flag in plain words, and in under two minutes gets a correct RTI application PDF plus clear steps to file it on rti.rajasthan.gov.in.
