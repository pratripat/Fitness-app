import 'dotenv/config';
import { createApp } from './app.js';
import { connectDb } from './config/db.js';
import { startWorkers } from './workers/index.js';

const PORT = process.env.PORT || 4000;

async function main() {
  await connectDb();
  console.log('[db] connected');

  if (process.env.RUN_WORKERS !== 'false') {
    const workers = startWorkers();
    console.log('[workers] started');
    for (const signal of ['SIGINT', 'SIGTERM']) {
      process.on(signal, () => {
        console.log(`[server] ${signal}, shutting down`);
        workers.photoWorker.close();
        workers.overviewWorker.close();
        process.exit(0);
      });
    }
  }

  const app = createApp();
  app.listen(PORT, () => console.log(`[server] FitTrack AI backend on http://127.0.0.1:${PORT}`));
}

main().catch((err) => {
  console.error('Fatal startup error:', err);
  process.exit(1);
});
