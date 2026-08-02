# FitTrack AI — Design Decisions

## Vision provider: Gemini Flash (default), Groq as an alternative

Meal-photo macro estimation needs a vision LLM that returns **structured JSON**.
Two hosted free-tier options were evaluated:

- **Gemini Flash** (`gemini-2.0-flash`) — the most generous free tier for vision
  among hosted providers, and it supports a native JSON response mode
  (`responseMimeType: "application/json"`), which makes parsing reliable.
- **Groq** — free tier, OpenAI-compatible chat API with vision-capable models
  (currently `qwen/qwen3.6-27b`), but vision is a newer/less generous part of
  the offering.

Chosen: **Gemini Flash as the default**. Groq is fully supported — swap
`VISION_PROVIDER=groq` (and set `GROQ_API_KEY`); no code changes. A `mock`
provider returns a canned meal so tests and demos run with no API key.

Accuracy is measured by the eval harness (`backend/scripts/evalVision.js`) against
a ground-truth set (`backend/scripts/vision_ground_truth_real.json`, 18 real
photos). **Measured 2026-08-01 (Groq `qwen/qwen3.6-27b`): mean calorie error
95.8%, median 40.6%, signed bias +88% (systematic overestimate). FAIL vs 30%
gate.** Gemini has NOT been measured (no API key available at validation time).
See `docs/REPORT_v2.txt` for the full breakdown.

### Groq vision model changes (validation pass, 2026-08-01)

- Groq decommissioned all Llama 3.2 vision previews (`llama-3.2-90b-vision-preview`
  and friends). The default Groq vision model is now **`qwen/qwen3.6-27b`**.
- `qwen/qwen3.6-27b` reasons by default; its `<think>` blocks consume the token
  budget and break JSON output. The client now sends `reasoning_effort: "none"`
  and `max_tokens: 2048`.
- Groq free-tier TPM limit (8 000/min on this account) means batch evals must
  pace requests; the eval harness retries on 429.

## Text LLM: hosted first for synchronous flows, local Ollama as opt-in

Original decision: local Ollama `llama3.1:latest` by default for privacy, with any
OpenAI-compatible endpoint swappable via config. That decision was **revised
after latency measurement** (validation pass, 2026-08-01) because the local-first
default makes three synchronous flows unusable:

Measured on the dev machine (15.6 GB RAM, **no GPU**, CPU-only inference):

| Flow | Model | Measured latency |
|------|-------|------------------|
| Manual-macro describe (max_tokens=1400) | qwen3:4b | **16.9 min cold** (1016.9 s), 1400 out tokens; generation 1.95–4.8 tok/s |
| Daily overview (combined) | qwen3:4b | ≈ 3–4 min/call |
| Form-coaching note (max_tokens=200) | qwen3:4b | ≈ 1–1.5 min/call |
| Any flow | llama3.1:latest (default) | **cold start > 15 min, never completed** (8B model exceeds free RAM → swap) |

Two independent failures with the old default:
1. Latency is unusable for a synchronous request/response UX (16.9 min for the
   worst flow, even on the smallest viable model).
2. Node's `fetch` has a hard 300 s headers timeout; slow local generations exceed
   it, so the app **errors** before Ollama finishes.

### New default (per flow)

- **Manual-macro describe** and **AI overview**: default to a **hosted**
  OpenAI-compatible endpoint (e.g., Groq text models, 100–500 tok/s), with local
  Ollama as an opt-in config for privacy-sensitive deployments on adequate
  hardware (GPU, ≥16 GB RAM).
- **Form-coaching notes**: same — hosted by default. Small output, but still
  1–1.5 min locally vs ~1 s hosted.
- Local Ollama remains fully supported (swap `LLM_BASE_URL`/`LLM_MODEL`); it is
  now opt-in rather than the default for latency-critical flows.

## Data model: one unified daily log

Instead of three disconnected collections, every macro/workout/form write upserts
a per-day `DailyLog` that references that day's entries. A daily or weekly AI
overview is therefore a single aggregation query over one document per day.
Rationale and schema: `docs/schema.md`.

## Rule-engine thresholds (pose)

All thresholds in `frontend/lib/services/pose/rule_engine.dart` are
kinesiology-reference heuristics, **unit-tested only against synthetic
sequences** as of 2026-08-01. Real-camera validation is not yet done (no physical
device); the runbook is `docs/physical_device_testing.md`. Threshold
before/after values from real-capture tuning will be recorded here.

Current thresholds:

| Exercise | Posture deviation | Trigger | Rep-end deviation | Trigger |
|----------|-------------------|---------|-------------------|---------|
| squat | knees_too_far_forward | shinLean > 50° | not_deep_enough | minKnee > 115° |
| squat | torso_lean_forward | torsoLean > 55° | | |
| deadlift | lower_back_rounding | backAngleFromH < 25° & knee > 140° | | |
| deadlift | hips_rise_fast | torsoLean > 70° & knee < 150° | | |
| bench_press | wrist_drift | wristDrift > 0.15 | partial_range_of_motion | minElbow > 120° |
| overhead_press | back_arch | torsoLean > 15° | incomplete_lockout | maxElbow < 165° |
| barbell_row | torso_drift_upright | backAngleFromH > 75° | short_range_curl | minElbow > 100° |
| bicep_curl | swinging | wristDrift > 0.12 | incomplete_flexion | minElbow > 60° |
| bicep_curl | elbow_flare | shoulderElevation > 25° | | |

## Queue names

BullMQ queue names must not contain `:` — they are `fittrack-photo` and
`fittrack-overview`.
