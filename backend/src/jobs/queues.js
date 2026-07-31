import { Queue } from 'bullmq';
import { createRedisClient } from '../config/redis.js';

export const PHOTO_QUEUE = 'fittrack-photo';
export const OVERVIEW_QUEUE = 'fittrack-overview';

export function createQueues() {
  const connection = createRedisClient();
  return {
    connection,
    photoQueue: new Queue(PHOTO_QUEUE, { connection }),
    overviewQueue: new Queue(OVERVIEW_QUEUE, { connection }),
  };
}

let singleton = null;

export function getQueues() {
  if (!singleton) singleton = createQueues();
  return singleton;
}

export async function closeQueues() {
  if (singleton) {
    await singleton.photoQueue.close();
    await singleton.overviewQueue.close();
    await singleton.connection.quit();
    singleton = null;
  }
}
