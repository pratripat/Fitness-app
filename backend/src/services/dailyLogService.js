import { DailyLog } from '../models/DailyLog.js';

export function startOfDay(date) {
  const d = new Date(date);
  d.setUTCHours(0, 0, 0, 0);
  return d;
}

export function startOfWeek(date) {
  const d = startOfDay(date);
  const day = d.getUTCDay();
  const diff = (day + 6) % 7;
  d.setUTCDate(d.getUTCDate() - diff);
  return d;
}

export function endOfDay(date) {
  const d = startOfDay(date);
  d.setUTCDate(d.getUTCDate() + 1);
  return d;
}

export function endOfWeek(date) {
  const d = startOfWeek(date);
  d.setUTCDate(d.getUTCDate() + 7);
  return d;
}

export async function ensureDailyLog(userId, date) {
  const day = startOfDay(date);
  const log = await DailyLog.findOneAndUpdate(
    { userId, date: day },
    { $setOnInsert: { userId, date: day, macroEntries: [], formSessions: [] } },
    { new: true, upsert: true }
  );
  return log;
}

export async function attachMacro(userId, date, macroId) {
  const log = await ensureDailyLog(userId, date);
  await DailyLog.updateOne({ _id: log._id }, { $addToSet: { macroEntries: macroId } });
  return log;
}

export async function attachWorkout(userId, date, workoutId) {
  const log = await ensureDailyLog(userId, date);
  await DailyLog.updateOne({ _id: log._id }, { workoutSession: workoutId });
  return log;
}

export async function attachFormSession(userId, date, formId) {
  const log = await ensureDailyLog(userId, date);
  await DailyLog.updateOne({ _id: log._id }, { $addToSet: { formSessions: formId } });
  return log;
}

export async function getDailyLogPopulated(userId, date) {
  const day = startOfDay(date);
  const log = await DailyLog.findOne({ userId, date: day })
    .populate('macroEntries')
    .populate('workoutSession')
    .populate('formSessions');
  return log;
}

export async function getWeekLogsPopulated(userId, date) {
  const start = startOfWeek(date);
  const end = endOfWeek(date);
  return DailyLog.find({ userId, date: { $gte: start, $lt: end } })
    .populate('macroEntries')
    .populate('workoutSession')
    .populate('formSessions');
}
