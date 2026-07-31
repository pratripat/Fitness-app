import 'dotenv/config';
import { getQueues } from '../src/jobs/queues.js';

const { photoQueue } = getQueues();

const job = await photoQueue.add('test', { message: process.argv[2] || 'hello from test job' }, { removeOnComplete: 100 });
console.log('Enqueued test job', job.id);

const deadline = Date.now() + 15000;
while (Date.now() < deadline) {
  const state = await job.getState();
  if (state === 'completed') {
    console.log('Job completed, result:', await job.returnvalue);
    process.exit(0);
  }
  if (state === 'failed') {
    console.log('Job FAILED:', await job.failedReason);
    process.exit(1);
  }
  await new Promise((r) => setTimeout(r, 250));
}
console.error('Timed out waiting for job');
process.exit(1);
