# FitTrack AI — Design Decisions

## Vision provider: Gemini (default), Groq as an alternative

Meal-photo macro estimation needs a vision LLM that returns **structured JSON**.
Two hosted free-tier options were evaluated head-to-head on the same 18-photo
ground-truth set (2026-08-02):

| Metric (18 real photos) | Groq `qwen/qwen3.6-27b` | Gemini `gemini-3.1-flash-lite` |
|-------------------------|-------------------------|-------------------------------|
| Mean calorie error | 81.4% | **53.3%** |
| Median calorie error | 40.6% | **29.7%** |
| Signed calorie bias | +72% (over) | **+43%** (over) |
| Mean protein / carbs / fat error | 60.0% / 139.2% / 99.7% | **50.8% / 60.4% / 72.9%** |
| Item-count exact match | 11/18 | 9/18 |
| Latency per photo | ~36 s | **~2.7 s** |
| Accuracy gate (≤30%) | FAIL | FAIL |

Numbers are after the Pass-4 portion-reference prompt (v3 baselines: mean calorie
error 95.8% / 73.0%, bias +88% / +65.5% — see `docs/REPORT_v3.txt`).

Chosen: **Gemini as the default** — it beat Groq on every macro metric, is ~13x
faster, and supports native JSON mode. **But the accuracy problem is NOT fixed by
model choice or by prompting**: both still fail the 30% gate and both
systematically overestimate portions (+43% / +72% bias). Since Pass 4 the app
therefore (a) prompts the model for reference scales and a
`confidence: { level, reason }` signal and (b) surfaces it: uncertain estimates
are flagged on the confirm screen and corrected with one-tap serving-size scaling
(0.5x–2x). Users must confirm/correct AI estimates before saving.

### Gemini model availability (2026-08-02, new-user free account)
- `gemini-2.5-flash` / `gemini-2.5-flash-lite`: **404 "no longer available to new
  users"** — do not use as defaults.
- `gemini-3.5-flash`: works but free tier is capped at **20 requests/day** — too
  restrictive for an app default (kept as a config option for paid tiers).
- `gemini-3.1-flash-lite`: stable GA, generous free tier (survived a full 18-case
  eval + more with no 429), ~2.7 s/photo → **the default**.
- Groq vision (`qwen/qwen3.6-27b`) remains supported via `VISION_PROVIDER=groq`;
  it sends `reasoning_effort: "none"` + `max_tokens: 2048` (thinking mode breaks
  JSON output).
- A `mock` provider returns a canned meal so tests and demos run with no API key.
- Details in `docs/REPORT_v3.txt` and `docs/REPORT_v4.txt`.

## Text LLM: Groq by default, local Ollama as explicit opt-in

Original decision: local Ollama `llama3.1:latest` by default for privacy, with any
OpenAI-compatible endpoint swappable via config. That decision was **revised
after latency measurement** (validation pass, 2026-08-01) because the local-first
default makes three synchronous flows unusable:

Measured on the dev machine (15.6 GB RAM, **no GPU**, CPU-only inference):

| Flow | Model | Measured latency (local) | Measured latency (Groq) |
|------|-------|--------------------------|-------------------------|
| Manual-macro describe (max_tokens=1400) | qwen3:4b | **16.9 min cold** (1016.9 s) | **1.6 s** (llama-3.3-70b-versatile) |
| Daily overview (combined) | qwen3:4b | ≈ 3–4 min/call | **0.9 s** |
| Form-coaching note (max_tokens=200) | qwen3:4b | ≈ 1–1.5 min/call | **0.4 s** |
| Any flow | llama3.1:latest (default) | **cold start > 15 min, never completed** (8B model exceeds free RAM → swap) | — |

Two independent failures with the old default:
1. Latency is unusable for a synchronous request/response UX (16.9 min for the
   worst flow, even on the smallest viable model).
2. Node's `fetch` has a hard 300 s headers timeout; slow local generations exceed
   it, so the app **errors** before Ollama finishes.

### New default (2026-08-02)

- **All text flows (describe / overview / form coaching) → Groq**
  (`llama-3.3-70b-versatile`), the default when `LLM_PROVIDER=groq` (the default).
  Measured sub-2s per flow on the free tier.
- Any other OpenAI-compatible endpoint is configurable via
  `LLM_BASE_URL`/`LLM_API_KEY`/`LLM_MODEL`.
- **Ollama is an explicit opt-in** via `LLM_PROVIDER=ollama` (with
  `LLM_BASE_URL=http://127.0.0.1:11434/v1`), kept for future privacy-focused
  deployments on adequate hardware (GPU, ≥16 GB RAM). It is not installed or
  started by `run.sh` unless `--with-ollama` is passed.
- Groq free-tier limits on this account: ~12 000 TPM (text) — the describe prompt
  is ~4 200 input tokens (foods.json block), so budget ~2-3 describe calls/min.
  The eval harness and clients retry on 429.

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
