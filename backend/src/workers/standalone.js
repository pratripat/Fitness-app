import 'dotenv/config';
import { connectDb } from '../config/db.js';
import { startWorkers } from './index.js';

async function main() {
  await connectDb();
  const workers = startWorkers();
  console.log('[worker] started, waiting for jobs...');
  for (const signal of ['SIGINT', 'SIGTERM']) {
    process.on(signal, async () => {
      for (const w of Object.values(workers)) await w.close();
      process.exit(0);
    });
  }
}

main().catch((err) => {
  console.error('Worker startup error:', err);
  process.exit(1);
});
