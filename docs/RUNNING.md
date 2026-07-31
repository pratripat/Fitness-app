# Running FitTrack AI

## Prerequisites

- Node.js >= 22
- MongoDB running locally (default `mongodb://127.0.0.1:27017/fittrack_ai`)
- Redis running locally (`redis-server --daemonize yes` for a background instance)
- Flutter 3.x + an Android emulator or device
- Ollama with a chat model, e.g. `ollama pull llama3.1:latest`

## 1. Backend

```bash
cd backend
cp .env.example .env     # then edit: set GEMINI_API_KEY if you want real vision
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
| `LLM_BASE_URL` | `http://127.0.0.1:11434/v1` | Ollama / OpenAI-compatible |
| `LLM_API_KEY` | `ollama` | |
| `LLM_MODEL` | `llama3.1:latest` | |
| `VISION_PROVIDER` | `gemini` | `gemini` \| `groq` \| `mock` |
| `GEMINI_API_KEY` | | required for `gemini` |
| `GEMINI_VISION_MODEL` | `gemini-2.0-flash` | |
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
- First AI overview / coaching call with a cold Ollama model can take a minute
  while the model loads; subsequent calls are fast.
- Vision with `VISION_PROVIDER=mock` returns a canned 500 kcal meal so the macro
  flow works with no API key.
