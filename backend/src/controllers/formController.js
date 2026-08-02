import { FormSession, SUPPORTED_EXERCISES } from '../models/FormSession.js';
import { createLlmClient } from '../services/llm/client.js';
import { FORM_SYSTEM } from '../services/prompts.js';
import { attachFormSession, startOfDay, endOfDay } from '../services/dailyLogService.js';

export async function createFormSession(req, res, next) {
  try {
    const {
      exerciseType,
      durationSec = 0,
      repCount = 0,
      repSummaries = [],
      date = new Date(),
      llmCoachingNotes = '',
    } = req.body || {};

    if (!SUPPORTED_EXERCISES.includes(exerciseType)) {
      return res.status(400).json({ error: `exerciseType must be one of ${SUPPORTED_EXERCISES.join(', ')}` });
    }

    const session = await FormSession.create({
      userId: req.userId,
      exerciseType,
      date: new Date(date),
      durationSec,
      repCount,
      repSummaries,
      llmCoachingNotes,
    });
    await attachFormSession(req.userId, session.date, session._id);
    return res.status(201).json({ session: session.toPublic() });
  } catch (err) {
    next(err);
  }
}

export async function listFormSessions(req, res, next) {
  try {
    const date = req.query.date ? new Date(req.query.date) : new Date();
    const sessions = await FormSession.find({
      userId: req.userId,
      date: { $gte: startOfDay(date), $lt: endOfDay(date) },
    }).sort({ date: -1 });
    return res.json({ sessions: sessions.map((s) => s.toPublic()) });
  } catch (err) {
    next(err);
  }
}

export async function getFormSession(req, res, next) {
  try {
    const session = await FormSession.findOne({ _id: req.params.id, userId: req.userId });
    if (!session) return res.status(404).json({ error: 'Form session not found' });
    return res.json({ session: session.toPublic() });
  } catch (err) {
    next(err);
  }
}

const COACH_PROMPT = `Write one or two short, direct coaching cues the user can apply on the very next rep.
Reference the specific deviation by name. Max 40 words. Reply as plain text (no JSON, no quotes).
Give actionable cues only; do not recommend seeing a professional unless the deviation is a
clear injury risk, and keep any such note to one brief line.`;

export async function coachingLine(req, res, next) {
  try {
    const session = await FormSession.findOne({ _id: req.params.id, userId: req.userId });
    if (!session) return res.status(404).json({ error: 'Form session not found' });

    const devs = {};
    for (const r of session.repSummaries || []) {
      for (const d of r.deviations || []) {
        devs[d.name] = (devs[d.name] || 0) + d.frames;
      }
    }
    const summary = (session.repSummaries || [])
      .map(
        (r) =>
          `rep ${r.repIndex}: rating=${r.rating}, deviations=${JSON.stringify(r.deviations)}`
      )
      .join('\n');
    const context = `exercise: ${session.exerciseType}\nreps logged: ${session.repCount}\n${summary}\nfrequent deviations: ${JSON.stringify(devs)}`;

    const llm = createLlmClient();
    const result = await llm.complete({
      system: FORM_SYSTEM,
      messages: [{ role: 'user', content: `${COACH_PROMPT}\n\n${context}` }],
      temperature: 0.5,
      maxTokens: 200,
    });

    session.llmCoachingNotes = result.text;
    await session.save();
    return res.json({ coachingLine: result.text, model: result.model });
  } catch (err) {
    next(err);
  }
}
