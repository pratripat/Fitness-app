import { Worker } from 'bullmq';
import { createRedisClient } from '../config/redis.js';
import { PHOTO_QUEUE, OVERVIEW_QUEUE } from '../jobs/queues.js';
import { processPhotoJob } from './photoWorker.js';
import { processOverviewJob } from './overviewWorker.js';
import { processTestJob } from './testWorker.js';

export function startWorkers() {
  const connection = createRedisClient();

  const photoWorker = new Worker(
    PHOTO_QUEUE,
    async (job) => {
      if (job.name === 'processMacroPhoto') return processPhotoJob(job);
      if (job.name === 'test') return processTestJob(job);
      throw new Error(`Unknown photo job: ${job.name}`);
    },
    { connection }
  );

  const overviewWorker = new Worker(
    OVERVIEW_QUEUE,
    async (job) => {
      if (job.name === 'generateOverview') return processOverviewJob(job);
      throw new Error(`Unknown overview job: ${job.name}`);
    },
    { connection }
  );

  return { photoWorker, overviewWorker };
}

export async function closeWorkers(workers) {
  for (const w of Object.values(workers)) {
    await w.close();
  }
}
