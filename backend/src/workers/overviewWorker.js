import { generateOverview } from '../services/overviewService.js';

export async function processOverviewJob(job) {
  const { userId, type, scope } = job.data;
  const overview = await generateOverview(userId, { type, scope, force: true });
  return { overviewId: overview._id.toString() };
}
