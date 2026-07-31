# FitTrack AI

A full-stack fitness app that logs meals from photos, tracks workouts, coaches your
lift form in real time with on-device pose estimation, and ties it all together
with a local-LLM-powered daily/weekly overview.

## Stack

- **Mobile**: Flutter (Android-first). MediaPipe Pose (via `google_mlkit_pose_detection`)
  runs entirely on-device; `flutter_tts` gives live voice cues.
- **Backend**: Node.js + Express + MongoDB (Mongoose). JWT auth.
- **Queues**: Redis + BullMQ (`fittrack-photo`, `fittrack-overview` workers).
- **AI**: provider-agnostic LLM/vision layer.
  - Vision (meal photos): **Gemini Flash** (default) or **Groq**; `mock` for tests.
  - Text LLM (overviews + form coaching): **Ollama `llama3.1:latest`** locally via the
    OpenAI-compatible API; any OpenAI-compatible endpoint (LM Studio, Groq chat, …)
    works by swapping `LLM_BASE_URL`/`LLM_API_KEY`/`LLM_MODEL`.

## Features

1. **Macro tracking** — photograph a meal → vision LLM estimates items + macros →
   editable confirmation screen → saved to your daily log. Goals screen + daily totals.
2. **Workout logging** — CRUD for sessions with sets/reps/weight.
3. **AI form coach** — 6 exercises (squat, deadlift, bench press, overhead press,
   barbell row, bicep curl). Live pose analysis + rep counting + deviation detection
   + quality rating + voice + LLM coaching notes.
4. **AI overview** — unified daily/weekly insights across macros + workouts + form.

## Repo layout

```
backend/   Express + MongoDB + BullMQ API, workers, tests
frontend/  Flutter app (lib/, test/)
docs/      schema.md, decisions.md, demo_readiness.md, RUNNING.md
```

See `docs/RUNNING.md` to run the whole stack, `docs/schema.md` for the data model,
and `docs/decisions.md` for AI provider choices.

## Tests & eval

```
cd backend && npm test              # 29 API tests (mock LLM/vision)
cd frontend && flutter test         # 19 widget + rule-engine tests
cd backend && VISION_PROVIDER=mock node scripts/evalVision.js   # vision accuracy harness
```

## Status

Phase 0–6 of the plan are implemented: scaffold → pose spike → macro tracking →
workout logging → form correction → unified overview → tests/eval. See
`docs/demo_readiness.md` for what is end-to-end vs stubbed.
