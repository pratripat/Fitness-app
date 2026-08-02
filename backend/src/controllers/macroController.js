import path from 'node:path';
import { MacroEntry } from '../models/MacroEntry.js';
import { getQueues } from '../jobs/queues.js';
import { attachMacro, startOfDay, endOfDay } from '../services/dailyLogService.js';
import { searchFoods as searchFoodDb, toPublic } from '../services/foodDb.js';
import { estimateFromText as estimateMealFromText } from '../services/mealEstimator.js';

export async function createMacro(req, res, next) {
  try {
    const { mealType = 'snack' } = req.body || {};
    if (!req.file) return res.status(400).json({ error: 'photo is required' });

    const photoRef = path.join('/uploads', req.file.filename);
    const entry = await MacroEntry.create({
      userId: req.userId,
      mealType,
      photoRef,
      timestamp: new Date(),
    });

    const { photoQueue } = getQueues();
    await photoQueue.add('processMacroPhoto', { entryId: entry._id.toString() }, { attempts: 3, removeOnComplete: 100 });

    return res.status(201).json({ entry: entry.toPublic(), status: 'pending' });
  } catch (err) {
    next(err);
  }
}

export async function listMacros(req, res, next) {
  try {
    const date = req.query.date ? new Date(req.query.date) : new Date();
    const entries = await MacroEntry.find({
      userId: req.userId,
      timestamp: { $gte: startOfDay(date), $lt: endOfDay(date) },
    }).sort({ timestamp: -1 });
    return res.json({ entries: entries.map((e) => e.toPublic()) });
  } catch (err) {
    next(err);
  }
}

export async function getMacro(req, res, next) {
  try {
    const entry = await MacroEntry.findOne({ _id: req.params.id, userId: req.userId });
    if (!entry) return res.status(404).json({ error: 'Macro entry not found' });
    return res.json({ entry: entry.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function updateMacro(req, res, next) {
  try {
    const entry = await MacroEntry.findOne({ _id: req.params.id, userId: req.userId });
    if (!entry) return res.status(404).json({ error: 'Macro entry not found' });

    const { items, correctedTotals, mealType, timestamp } = req.body || {};
    if (mealType != null) entry.mealType = mealType;
    if (timestamp != null) entry.timestamp = new Date(timestamp);
    if (items != null) entry.items = items;
    if (correctedTotals != null) entry.correctedTotals = correctedTotals;
    await entry.save();

    await attachMacro(entry.userId, entry.timestamp || new Date(), entry._id);
    return res.json({ entry: entry.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function deleteMacro(req, res, next) {
  try {
    const entry = await MacroEntry.findOneAndDelete({ _id: req.params.id, userId: req.userId });
    if (!entry) return res.status(404).json({ error: 'Macro entry not found' });
    return res.json({ ok: true });
  } catch (err) {
    next(err);
  }
}

export async function searchFoods(req, res, next) {
  try {
    const q = String(req.query.q || '');
    const foods = searchFoodDb(q, 10).map(toPublic);
    return res.json({ foods });
  } catch (err) {
    next(err);
  }
}

export async function estimateFromText(req, res, next) {
  try {
    const { description, previous, correction } = req.body || {};
    if (!description || !String(description).trim()) {
      return res.status(400).json({ error: 'description is required' });
    }
    const estimate = await estimateMealFromText({ description, previous, correction });
    return res.json({ estimate });
  } catch (err) {
    next(err);
  }
}

export async function createManualMacro(req, res, next) {
  try {
    const { items = [], totals, mealType = 'snack', timestamp } = req.body || {};
    if (!totals || typeof totals.calories !== 'number') {
      return res.status(400).json({ error: 'totals with calories is required' });
    }
    const entry = await MacroEntry.create({
      userId: req.userId,
      mealType,
      timestamp: timestamp ? new Date(timestamp) : new Date(),
      items,
      totals,
      rawLLMResponse: null,
    });
    await attachMacro(req.userId, entry.timestamp, entry._id);
    return res.status(201).json({ entry: entry.toPublic() });
  } catch (err) {
    next(err);
  }
}
