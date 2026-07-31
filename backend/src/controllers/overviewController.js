import { generateOverview } from '../services/overviewService.js';
import { getQueues } from '../jobs/queues.js';
import { AIOverview } from '../models/AIOverview.js';
import { startOfDay, startOfWeek } from '../services/dailyLogService.js';

export async function getOverview(req, res, next) {
  try {
    const { type = 'daily', scope = 'combined', force } = req.query;
    const anchor = type === 'weekly' ? startOfWeek(new Date()) : startOfDay(new Date());

    const cached = await AIOverview.findOne({ userId: req.userId, type, scope, date: anchor });
    if (cached && !force) return res.json({ overview: cached.toPublic(), cached: true });

    const overview = await generateOverview(req.userId, { type, scope, force: true });
    return res.json({ overview: overview.toPublic(), cached: false });
  } catch (err) {
    next(err);
  }
}

export async function enqueueOverview(req, res, next) {
  try {
    const { type = 'daily', scope = 'combined' } = req.body || {};
    const { overviewQueue } = getQueues();
    const job = await overviewQueue.add(
      'generateOverview',
      { userId: req.userId, type, scope },
      { attempts: 3, removeOnComplete: 100 }
    );
    return res.status(202).json({ jobId: job.id });
  } catch (err) {
    next(err);
  }
}
