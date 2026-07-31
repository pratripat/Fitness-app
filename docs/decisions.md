# FitTrack AI — Design Decisions

## Vision provider: Gemini Flash (default), Groq as an alternative

Meal-photo macro estimation needs a vision LLM that returns **structured JSON**.
Two hosted free-tier options were evaluated:

- **Gemini Flash** (`gemini-2.0-flash`) — the most generous free tier for vision
  among hosted providers, and it supports a native JSON response mode
  (`responseMimeType: "application/json"`), which makes parsing reliable.
- **Groq** — free tier, OpenAI-compatible chat API with vision-capable models
  (`llama-3.2-90b-vision-preview`), but vision is a newer/less generous part of
  the offering.

Chosen: **Gemini Flash as the default**. Groq is fully supported — swap
`VISION_PROVIDER=groq` (and set `GROQ_API_KEY`); no code changes. A `mock`
provider returns a canned meal so tests and demos run with no API key.

Accuracy is measured by the eval harness (`backend/scripts/evalVision.js`) against
a small ground-truth set (`backend/scripts/vision_ground_truth.json`). Add real
food photos + known macros and run with a real provider to gate on mean calorie error.

## Text LLM: local Ollama `llama3.1:latest` (default), any OpenAI-compatible endpoint

The AI overviews and form-coaching notes are free-text generation over user data.
Two concerns drove the choice:

- **Privacy**: meal logs and pose summaries are personal data; a local model keeps
  them on the machine.
- **Provider agnosticism**: the client speaks the OpenAI-compatible
  `/v1/chat/completions` protocol, which Ollama, LM Studio, vLLM, Groq chat, and
  others all expose. Switching is purely config (`LLM_BASE_URL`, `LLM_API_KEY`,
  `LLM_MODEL`), never code.

Trade-off accepted: a local model is slower (first call loads weights) and lower
quality than GPT-class hosted models. The schema records the producing model on
every `AIOverview` so quality is auditable as models change.

## Data model: one unified daily log

Instead of three disconnected collections, every macro/workout/form write upserts
a per-day `DailyLog` that references that day's entries. A daily or weekly AI
overview is therefore a single aggregation query over one document per day.
Rationale and schema: `docs/schema.md`.

## Queue names

BullMQ queue names must not contain `:` — they are `fittrack-photo` and
`fittrack-overview`.
