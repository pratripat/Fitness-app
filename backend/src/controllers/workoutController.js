import { WorkoutSession } from '../models/WorkoutSession.js';
import { attachWorkout, toUtcDay } from '../services/dailyLogService.js';

export async function createWorkout(req, res, next) {
  try {
    const { date, notes = '', exercises = [] } = req.body || {};
    const day = toUtcDay(date ?? new Date());
    const session = await WorkoutSession.create({ userId: req.userId, date: day, notes, exercises });
    await attachWorkout(req.userId, session.date, session._id);
    return res.status(201).json({ session: session.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function listWorkouts(req, res, next) {
  try {
    const day = toUtcDay(req.query.date ? new Date(req.query.date) : new Date());
    const sessions = await WorkoutSession.find({
      userId: req.userId,
      date: day,
    }).sort({ date: -1 });
    return res.json({ sessions: sessions.map((s) => s.toPublic()) });
  } catch (err) {
    next(err);
  }
}

export async function getWorkout(req, res, next) {
  try {
    const session = await WorkoutSession.findOne({ _id: req.params.id, userId: req.userId });
    if (!session) return res.status(404).json({ error: 'Workout session not found' });
    return res.json({ session: session.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function updateWorkout(req, res, next) {
  try {
    const session = await WorkoutSession.findOne({ _id: req.params.id, userId: req.userId });
    if (!session) return res.status(404).json({ error: 'Workout session not found' });

    const { notes, exercises, linkedFormSession } = req.body || {};
    if (notes != null) session.notes = notes;
    if (exercises != null) session.exercises = exercises;
    if (linkedFormSession != null) session.linkedFormSession = linkedFormSession;
    session.date = toUtcDay(session.date);
    await session.save();
    await attachWorkout(req.userId, session.date, session._id);
    return res.json({ session: session.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function deleteWorkout(req, res, next) {
  try {
    const session = await WorkoutSession.findOneAndDelete({ _id: req.params.id, userId: req.userId });
    if (!session) return res.status(404).json({ error: 'Workout session not found' });
    return res.json({ ok: true });
  } catch (err) {
    next(err);
  }
}
