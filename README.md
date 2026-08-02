# FitTrack AI

A full-stack fitness app that logs meals from photos, tracks workouts, coaches your
lift form in real time with on-device pose estimation, and ties it all together
with an AI-powered daily/weekly overview.

## Quick start

On a fresh machine, one command installs every dependency (Node, MongoDB, Redis,
Flutter, Android SDK), starts the infra + backend, and runs the app:

```bash
./run.sh            # full stack
./run.sh --backend-only    # infra + API only, no Flutter
./run.sh --skip-android    # use an existing Android SDK
```

Ollama is **optional** (not installed/started by default) — the LLM defaults to
hosted Groq, which needs `GROQ_API_KEY` in `backend/.env` (copy
`backend/.env.example`).

Full build report: `docs/REPORT.txt`.

## Stack

- **Mobile**: Flutter (Android-first). MediaPipe Pose (via `google_mlkit_pose_detection`)
  runs entirely on-device; `flutter_tts` gives live voice cues.
- **Backend**: Node.js + Express + MongoDB (Mongoose). JWT auth.
- **Queues**: Redis + BullMQ (`fittrack-photo`, `fittrack-overview` workers).
- **AI**: provider-agnostic LLM/vision layer.
  - Vision (meal photos): **Gemini `gemini-3.1-flash-lite`** (default) or **Groq**
    (`qwen/qwen3.6-27b`); `mock` for tests. On the 18-photo real eval Gemini still
    beats Groq (mean calorie error 53% vs 81% after v4's portion-reference
    prompting) but both fail the 30% accuracy gate — so the app surfaces model
    uncertainty (`uncertain_portion`/`uncertain_dish`) and one-tap serving-size
    correction on the confirm screen. See `docs/REPORT_v4.txt`.
  - Text LLM (describe/overviews/form coaching): **Groq by default**
    (`llama-3.3-70b-versatile`), measured sub-2s per flow. Any other
    OpenAI-compatible endpoint works via `LLM_BASE_URL`/`LLM_API_KEY`/`LLM_MODEL`.
    Local Ollama remains supported behind `LLM_PROVIDER=ollama` but is **opt-in**:
    measured latency on a CPU-only laptop is unusable for synchronous flows
    (16.9 min for a describe call on the smallest viable model;
    `docs/decisions.md`).

## Features

1. **Macro tracking** — photograph a meal → vision LLM estimates items + macros →
   editable confirmation screen → saved to your daily log. Goals screen + daily totals.
   Also fully manual entry with three modes:
   - **Photo** — AI estimates macros from the picture (as above).
   - **Search** — pick foods + portion sizes from a bundled offline food database
     (~90 common foods incl. roti, dal, paneer, chawal); no AI or network needed.
   - **Describe** — type how a meal was cooked (e.g. "150g paneer tikka + 1 roti")
     → the LLM returns a per-ingredient breakdown with the math shown → **Agree**
     or **Recalculate with explanation**.
2. **Workout logging** — CRUD for sessions with sets/reps/weight. Workouts anchor to
   the UTC calendar day so late-evening logs land on the right date.
3. **AI form coach** — 6 exercises (squat, deadlift, bench press, overhead press,
   barbell row, bicep curl). Live pose analysis + rep counting + deviation detection
   + quality rating + voice + LLM coaching notes.
4. **AI overview** — unified daily/weekly insights across macros + workouts + form.

## Repo layout

```
backend/   Express + MongoDB + BullMQ API, workers, tests, eval scripts
frontend/  Flutter app (lib/, test/)
docs/      schema.md, decisions.md, demo_readiness.md, RUNNING.md, REPORT.txt
run.sh     one-shot setup + run script
```

See `docs/RUNNING.md` for the manual run path, `docs/schema.md` for the data model,
`docs/decisions.md` for AI provider choices, and `docs/REPORT.txt` for the full
phase-by-phase build report.

## Tests & eval

```
cd backend && npm test              # 39 API tests (mock LLM/vision)
cd frontend && flutter test         # 20 widget + rule-engine tests
cd backend && VISION_PROVIDER=mock node scripts/evalVision.js   # vision accuracy harness
```

## Status

Phase 0–7 of the plan are implemented: scaffold → pose spike → macro tracking →
workout logging → form correction → unified overview → tests/eval → manual macro
tracking & fixes. See `docs/demo_readiness.md` for what is end-to-end vs stubbed.
