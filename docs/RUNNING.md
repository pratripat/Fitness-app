# Running FitTrack AI

## Prerequisites

- Node.js >= 22
- MongoDB running locally (default `mongodb://127.0.0.1:27017/fittrack_ai`)
- Redis running locally (`redis-server --daemonize yes` for a background instance)
- Flutter 3.x + an Android emulator or device
- **API keys** (LLMs are hosted by default): set `GROQ_API_KEY` (text) and/or
  `GEMINI_API_KEY` (vision) in `backend/.env`. See `.env.example`.
- Ollama is **optional** (opt-in `LLM_PROVIDER=ollama`); not needed for a fresh run.

## 1. Backend

```bash
cd backend
cp .env.example .env     # then edit: set GROQ_API_KEY + GEMINI_API_KEY
npm install
npm run dev              # starts API + BullMQ workers on :4000
```

Environment keys (see `.env.example`):

| key | default | notes |
|-----|---------|-------|
| `PORT` | 4000 | |
| `MONGODB_URI` | `mongodb://127.0.0.1:27017/fittrack_ai` | |
| `REDIS_URL` | `redis://127.0.0.1:6379` | |
| `JWT_SECRET` | (change in prod) | |
| `LLM_PROVIDER` | `groq` | `groq` (default) \| `ollama` (opt-in) \| `mock` |
| `LLM_BASE_URL` | `https://api.groq.com/openai/v1` | any OpenAI-compatible endpoint |
| `LLM_API_KEY` | (falls back to `GROQ_API_KEY`) | |
| `LLM_MODEL` | `llama-3.3-70b-versatile` | |
| `VISION_PROVIDER` | `gemini` | `gemini` \| `groq` \| `mock` |
| `GEMINI_API_KEY` | | required for `gemini` |
| `GEMINI_VISION_MODEL` | `gemini-3.1-flash-lite` | |
| `GROQ_API_KEY` | | required for `groq` |
| `PHOTO_DIR` | `./uploads` | where meal photos land |

Smoke-test the queues: `node scripts/testJob.js`.

## 2. Flutter app

```bash
cd frontend
flutter pub get
flutter run                 # on the emulator; the app talks to http://10.0.2.2:4000
```

Sign up from the login screen, then use the dashboard cards:

- **Macro tracking** — photo a meal → confirm/edit macros → goals.
- **Workout logging** — add a session with exercises/sets.
- **AI form coach** — pick a lift → the camera streams pose. Use the **Simulate**
  button on the emulator to run the synthetic-pose pipeline and watch reps/ratings
  accumulate; the on-device camera path requires a physical device with a rear camera.
- **AI overview** — daily/weekly, scope across combined/macro/workout/form.

## 3. Tests & eval

```bash
cd backend && npm test
cd frontend && flutter test
cd backend && VISION_PROVIDER=mock node scripts/evalVision.js
```

## Notes

- The emulator's backend address is `10.0.2.2` (host loopback). A physical device
  needs the machine's LAN IP in `frontend/lib/core/api_client.dart`.
- Text flows (describe / overview / form coaching) hit hosted Groq and answer in
  sub-2s. `LLM_PROVIDER=ollama` re-enables local inference for privacy-focused
  deployments on adequate hardware (16 GB RAM + GPU recommended; see
  `docs/REPORT_v2.txt` for why CPU-only is unusable).
- Vision with `VISION_PROVIDER=mock` returns a canned 500 kcal meal so the macro
  flow works with no API key.
- Vision accuracy is validated against 18 real photos in
  `docs/REPORT_v3.txt` and `docs/REPORT_v4.txt` — both Gemini and Groq
  overestimate portions. Since v4 the app flags uncertain estimates
  (`uncertain_portion` / `uncertain_dish`) and offers one-tap serving-size
  scaling (0.5x–2x) on the confirm screen; users should still confirm/correct
  AI estimates before saving.
