# FitTrack AI — Demo Readiness (validated findings, 2026-08-01)

This supersedes the earlier "should work" phrasing in this file with actual
measured results from the validation & hardening pass. Full detail:
`docs/REPORT_v2.txt`. Raw numbers: `docs/decisions.md`.

## What is genuinely validated (measurement-backed)

- **Backend API + data model** — 37 integration tests pass (auth, macros,
  workouts, form, overview, dailyLog, foods, manualMacro). Workout date anchoring
  (`toUtcDay`) verified live.
- **Manual macro tracking** — search mode (bundled offline food DB, grams dialog,
  save) and describe mode (LLM breakdown with Agree/Recalculate) verified
  end-to-end on the emulator.
- **Rule-engine logic** — 15 unit tests on synthetic good/bad sequences. The
  rules run on-device and behave as specified *for synthetic input*.
- **Real Groq vision eval runs** — the harness now produces per-macro mean/median
  error and signed bias on 18 real photos. **This is a negative result (below).**

## What is NOT validated / failed measurement

1. **Photo macro accuracy is poor.** Groq `qwen/qwen3.6-27b` on 18 real meal
   photos: mean calorie error **95.8%**, median 40.6%, signed bias **+88%
   (overestimates)**. FAIL against a 30% gate. Portion-size estimation is the
   dominant error; dishes are usually identified correctly. Do **not** demo photo
   macros as accurate.

2. **Local Ollama is unusable for synchronous flows on this machine.**
   - `llama3.1:latest` (app default): cold start > 15 min, never completed.
   - `qwen3:4b` (smallest viable): manual-macro describe = **16.9 min/call**;
     overview ≈ 3–4 min; form note ≈ 1–1.5 min.
   - Node `fetch` times out at 300 s, so the app errors before Ollama responds.
   - Recommendation: hosted LLM default for describe/overview/form; local
     Ollama opt-in (see `docs/decisions.md`).

3. **Real-camera pose accuracy is unvalidated.** Only synthetic/simulate
   sequences have been tested. Thresholds are kinesiology heuristics. Requires a
   physical phone (runbook: `docs/physical_device_testing.md`).

## What was already claimed as working but was measured as NOT working

- REPORT.txt's "vision eval … 26.4% mean error" — that number came from the mock
  provider and is meaningless as an accuracy claim.
- "E2E … live form session with real Ollama coaching" — coaching did generate
  with real Ollama in phase 1/4 (verified at the time), but the same flow now
  exceeds the 300 s fetch timeout and errors in practice.

## Demo guidance (honest)

Safe to demo: workout logging, manual macro search mode (offline, instant),
rule-engine simulate mode (explain it is synthetic), dashboard/overview UI shell,
auth.

Do not demo as working without a hosted LLM: describe mode, overview generation,
form coaching (will hang/error with local Ollama on this machine).

Do not demo as accurate: photo-based macro estimation.

## Where the logic lives

- Rule engine: `frontend/lib/services/pose/rule_engine.dart` (+ 15 unit tests)
- Vision provider: `backend/src/services/vision/index.js`
- LLM client: `backend/src/services/llm/client.js`
- Eval harness: `backend/scripts/evalVision.js`, `scripts/benchmarkLlms.js`
- Ground truth: `backend/scripts/vision_ground_truth_real.json` + `ground_truth_photos/`
- Physical-device protocol: `docs/physical_device_testing.md`
