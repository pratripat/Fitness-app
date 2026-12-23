# FitTrack AI — Project Context

**Purpose of this file:** this is the single source of truth for the project's
current state. Any agent picking up work on this repo should read this file
FIRST, before reading any individual pass report. At the end of every work
session, update the relevant sections below to reflect what changed — this file
should always describe the CURRENT state, not the history of how it got there
(detailed history lives in `docs/REPORT_v*.txt`, this file is the summary).

Last updated: 2026-08-02, end of Pass 5 (confidence calibration check) + start of
Pass 6 setup (physical device pose validation, blocked on backend connectivity).

---

## 1. What this project is

A mobile fitness app (Flutter, Android-first) unifying three features around one
data model: photo-based macro tracking, workout logging, and live AI-assisted
lift-form correction via on-device pose estimation. Being built as a real
startup attempt, with a resume-project fallback framing if scope needs to
shrink. Built primarily via AI coding agents, directed through written prompts
(see `docs/prompts/` if prompts are archived there, or ask Pratyush).

## 2. Current tech stack (as of last update)

- **Frontend:** Flutter, `frontend/` — Android-first, MediaPipe/MLKit pose
  detection on-device, flutter_tts for voice cues.
- **Backend:** Node/Express + MongoDB (Mongoose), `backend/` — JWT auth, BullMQ
  (Redis) for async photo/overview jobs.
- **LLM providers (provider-agnostic via config, see `backend/.env.example`):**
  - **Text (default): Groq**, `llama-3.3-70b-versatile`. Fast (<1-2s for
    overview/coaching/describe flows).
  - **Vision (default): Gemini**, `gemini-3.1-flash-lite`. ~2.7s/photo, best
    accuracy/latency/quota tradeoff found so far (see Section 4).
  - **Local Ollama:** supported but OPT-IN ONLY (`LLM_PROVIDER=ollama`), NOT the
    default. Proven unusably slow on Pratyush's dev machine (CPU-only, RAM
    constrained — describe-mode took 17-20 min). Keep this code path alive for
    future privacy-focused deployment on better hardware, but never default to
    it again without re-benchmarking on real target hardware.
  - `mock` provider exists for tests/demos, no network calls.
- **Run script:** `./run.sh` at repo root — installs/starts Mongo, Redis,
  backend, and launches Flutter. Ollama setup is gated behind `--with-ollama`
  (default off).

## 3. Feature status (honest, as of last update)

| Feature | Status | Confidence |
|---|---|---|
| Auth, backend CRUD (workouts, macros, daily log) | Done, tested | High — 41 backend tests passing |
| Manual macro entry (search DB + describe-via-LLM) | Done, tested | High |
| Photo-based macro estimation (AI vision) | Done, but LOW ACCURACY | Low — see Section 4 |
| Confidence/uncertainty flagging on macro estimates | Done, calibration-checked | Medium-high — see Section 4 |
| Workout logging (CRUD, sets/reps/weight/rest) | Done, tested | High |
| AI daily/weekly overview (macro+workout+form) | Done, tested with real Groq | High for generation; downstream of macro/form data quality |
| Live pose-based form correction (6 lifts) | Built, tested only in emulator/synthetic mode | **UNVALIDATED on real camera — this is the current blocking priority** |

## 4. Known issues / active problems (update this section most often)

- **Photo macro estimation accuracy still fails the 30% mean-error gate.**
  Current best (Gemini, after portion-reference prompt improvements): ~53-55%
  mean calorie error (single-run noise observed, has ranged 53-55% across runs).
  Groq is worse (~81-98%, high run-to-run variance). Root cause: models
  systematically overestimate portion size on ambiguous dishes (whole-dish-vs-
  serving cases like pizza are the worst offenders, 5-7x over even after fixes).
  **Mitigated but not solved** by a confidence signal (`confidence.level`) that
  reliably flags these bad cases as `uncertain_portion` (verified: 0 cases of
  "confident but badly wrong" across 36 photo-runs, Pass 5) plus a
  confirm/correct UX step in the app. Current honest framing: "AI estimate,
  please confirm" — NOT "accurate macro tracking." Do not oversell this in any
  demo, pitch, or resume description.
  - Eval set is only 18 photos (Wikimedia stock photos of various dishes) — small
    and not fully representative of real usage (users photographing their own
    plated home meals). A larger, more representative eval set (≥50 photos,
    ideally real user-plated meals) is flagged as future work.
- **Live pose form correction has NEVER been tested on a real camera/real reps.**
  This is the single largest unvalidated claim in the whole product and the
  one most central to differentiation. A physical device (Xiaomi Mi 13) is now
  connected via adb/USB for the first time as of this update. Validation pass
  has NOT yet completed — see Section 6, blocked on a backend connectivity bug.
- **`./run.sh` backend reliability bug, currently being debugged (NEW, unresolved
  as of this update):** `./run.sh` reports the backend as healthy at startup,
  but shortly afterward it becomes unreachable (`curl http://127.0.0.1:4000`
  fails / connection refused) and login from the phone app fails. Root cause
  not yet found — needs investigation of whether the backend process is
  crashing after startup, whether `run.sh` is backgrounding/orphaning it
  incorrectly, or something else. Check `data/backend.log` first. **This blocks
  all further physical-device testing until fixed** — fix this before
  attempting the pose-validation protocol.
- Groq free-tier text limit (~12,000 TPM on this account) caps describe-mode
  throughput at ~2-3 calls/min — a real constraint to account for once beyond
  solo testing; relevant to eventual unit-economics questions.
- Gemini free tier: `gemini-2.5-flash`/`gemini-2.5-flash-lite` are NOT available
  to new accounts (404). `gemini-3.5-flash` exists but capped at 20 req/day free
  — too restrictive for default use. `gemini-3.1-flash-lite` is the current
  stable, viable free-tier default — re-check availability if it ever breaks,
  Google's free-tier model lineup has already shifted once during this project.

## 5. Key architectural/product decisions (see `docs/decisions.md` for full detail)

- One `DailyLog` per user per day aggregates references to macro entries,
  workout sessions, and form sessions — this is what makes the unified AI
  overview a single query instead of three separate lookups.
- User-corrected values always override AI-estimated values once edited.
- LLM/vision provider selection is config-driven (env vars), never hardcoded —
  this is what made the Groq-everywhere switch and the Gemini vision addition
  low-effort. Keep new provider integrations following this pattern.
- Confidence signal is a small enum (`confident`/`uncertain_portion`/
  `uncertain_dish`) with an optional reason string — deliberately NOT a numeric
  confidence score (LLM-generated numeric confidence tends to be poorly
  calibrated/falsely precise).
- Decided against a rule-based override list for dish-category confidence
  (e.g., forcing pizza/cake to always be `uncertain_portion`) because the
  model's own self-reported confidence was already well-calibrated on the
  18-photo eval — don't re-add this complexity unless a future larger eval
  shows the self-reported signal degrading.

## 6. What's in progress / next up right now

**Currently blocked:** physical-device pose validation (Pass 6) cannot proceed
until the `./run.sh` backend-reachability bug (Section 4) is fixed. This is the
immediate next task for any agent picking this up.

**After that's fixed**, the next task is running the full real-camera pose
validation protocol across all 6 exercises (squat, deadlift, bench press,
overhead press, barbell row, bicep curl) — good/bad/mixed rep sets per exercise,
measuring rep-count accuracy, false positive/negative rates on form faults, and
tuning rule-engine thresholds (`frontend/lib/services/pose/rule_engine.dart`)
based on real observations only (not speculative changes).

**Longer-term priorities after pose validation, in order:**
1. Larger/more representative vision eval set (≥50 photos, real plated meals)
2. Unit economics — actual per-user API cost estimate given Groq/Gemini pricing
   and expected usage patterns
3. Real user testing (3-5 people outside the dev, using it for a real week) —
   this is what distinguishes a startup-level validation from a solo-tested demo
4. Privacy/data-handling policy for health data (photo/video storage and
   retention) before any testing involving people outside Pratyush

## 7. Instructions for any agent working on this repo

- Read this file first, then the most recent `docs/REPORT_v*.txt` for full
  detail on the latest pass if needed.
- At the end of your work session, **update this file** — specifically:
  Section 3 (feature status) if a feature's state changed, Section 4 (known
  issues) to add new problems found or remove resolved ones, Section 5 if you
  made a new architectural decision, Section 6 to reflect the new current
  priority.
- Do not let this file grow unbounded — it should stay a current-state summary,
  not a changelog. Prune outdated caveats once they're resolved; the historical
  detail belongs in the dated REPORT files, not here.
- Be honest here above all else — this file exists specifically so Pratyush (or
  a future agent) can regain full context fast without re-reading every report,
  so overselling a feature's status here is worse than in a one-off report,
  since it will mislead every future session that trusts this file.
